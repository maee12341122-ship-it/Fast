import 'package:flutter/material.dart';
import '../content.dart';
import '../bonus_crossword_levels.dart';
import '../models.dart';
import 'cloud_service.dart';

/// Loads published CMS content as an online overlay. The bundled catalogue is
/// restored before every refresh and remains the offline fallback. Only rows
/// explicitly edited through the CMS replace bundled records.
class RemoteContentService {
  static bool _loading = false;
  static DateTime? _lastLoaded;
  static List<WorldInfo>? _worldsSnapshot;
  static List<PuzzleLevel>? _levelsSnapshot;

  /// Freezes the packaged (offline) catalogue.
  ///
  /// IMPORTANT: this must run BEFORE the shared `worlds` / `levels` lists are
  /// ever modified. The previous implementation used lazy `static final`
  /// snapshots that were first evaluated in the middle of a cascade
  /// (`worlds..clear()..addAll(_bundledWorlds)`), i.e. after the list had been
  /// cleared. The "backup" was therefore empty, which wiped every world and
  /// level once Supabase answered: empty map, no playable levels and a grey
  /// error screen (`worlds.first` / `levels.last` on an empty list).
  static void captureBundledCatalogue() {
    if (_worldsSnapshot == null && worlds.isNotEmpty) {
      _worldsSnapshot = List<WorldInfo>.unmodifiable(List<WorldInfo>.of(worlds));
    }
    if (_levelsSnapshot == null && levels.isNotEmpty) {
      final allBundled = <PuzzleLevel>[
        ...levels,
        ...bundledPictureCrosswordLevels.where(
          (bonus) => !levels.any((level) => level.id == bonus.id),
        ),
      ];
      _levelsSnapshot = List<PuzzleLevel>.unmodifiable(allBundled);
      final updatedWorlds = _worldsSnapshot!.map((world) {
        final count = allBundled.where((level) => level.world == world.id).length;
        return WorldInfo(
          id: world.id,
          name: world.name,
          subtitle: world.subtitle,
          emoji: world.emoji,
          color: world.color,
          levelCount: count,
          unlockAfter: world.unlockAfter,
          countryCode: world.countryCode,
          countryName: world.countryName,
          themeColorHex: world.themeColorHex,
          sortOrder: world.sortOrder,
          isRemote: world.isRemote,
        );
      }).toList();
      _worldsSnapshot = List<WorldInfo>.unmodifiable(updatedWorlds);
      worlds
        ..clear()
        ..addAll(updatedWorlds);
      levels
        ..clear()
        ..addAll(allBundled);
    }
  }

  static List<WorldInfo> get _bundledWorlds {
    captureBundledCatalogue();
    return _worldsSnapshot ?? const <WorldInfo>[];
  }

  static List<PuzzleLevel> get _bundledLevels {
    captureBundledCatalogue();
    return _levelsSnapshot ?? const <PuzzleLevel>[];
  }

  /// Puts the packaged catalogue back (never leaves the game without content).
  static void _restoreBundled() {
    final bundledWorlds = List<WorldInfo>.of(_bundledWorlds);
    final bundledLevels = List<PuzzleLevel>.of(_bundledLevels);
    if (bundledWorlds.isEmpty || bundledLevels.isEmpty) return;
    worlds
      ..clear()
      ..addAll(bundledWorlds);
    levels
      ..clear()
      ..addAll(bundledLevels);
  }

  static Future<int> refresh({bool force = false}) async {
    // Take the offline backup before anything can touch the shared lists.
    captureBundledCatalogue();
    final client = CloudService.client;
    if (client == null || _loading) return 0;
    if (!force && _lastLoaded != null &&
        DateTime.now().difference(_lastLoaded!) < const Duration(minutes: 3)) {
      return 0;
    }

    _loading = true;
    var added = 0;
    try {
      final manifestRaw = await client.rpc('lughz_public_content_manifest');
      final manifest = manifestRaw is Map
          ? Map<String, dynamic>.from(manifestRaw)
          : <String, dynamic>{};
      final hasCatalog = manifest['has_catalog'] == true;
      final visibleWorldIds = _intSet(manifest['world_ids']);
      final visibleLevelIds = _stringSet(manifest['level_ids']);
      final worldRows = await client
          .from('worlds')
          .select('id,title,subtitle,sort_order,is_published,is_live_managed,emoji,theme_color,unlock_after,country_code,country_name')
          .eq('is_published', true)
          .order('sort_order');

      // Build the new catalogue in private lists and swap it in only when it
      // is complete. A failure half-way therefore never leaves a partial or
      // empty catalogue behind. Local progress is stored by stable level ID.
      final nextWorlds = <WorldInfo>[
        ..._bundledWorlds.where(
            (world) => !hasCatalog || visibleWorldIds.contains(world.id)),
      ];
      final nextLevels = <PuzzleLevel>[
        ..._bundledLevels.where(
            (level) => !hasCatalog || visibleLevelIds.contains(level.id) ||
                bundledCrosswordStageIds.contains(level.id)),
      ];

      for (final raw in worldRows) {
        final row = Map<String, dynamic>.from(raw as Map);
        final id = (row['id'] as num).toInt();
        visibleWorldIds.add(id);
        final existingIndex = nextWorlds.indexWhere((w) => w.id == id);
        final managed = row['is_live_managed'] == true;
        // DB seed rows do not override the original offline catalogue. A world
        // becomes live-managed only after it is saved from the admin editor.
        if (existingIndex >= 0 && !managed) continue;
        final color = _parseColor(row['theme_color'] as String?);
        final old = existingIndex >= 0 ? nextWorlds[existingIndex] : null;
        final incoming = WorldInfo(
          id: id,
          name: row['title'] as String? ?? 'عالم $id',
          subtitle: row['subtitle'] as String? ?? '',
          emoji: row['emoji'] as String? ?? '🌍',
          color: color,
          levelCount: old?.levelCount ?? 0,
          unlockAfter: (row['unlock_after'] as num?)?.toInt() ?? old?.unlockAfter,
          countryCode: row['country_code'] as String?,
          countryName: row['country_name'] as String?,
          themeColorHex: row['theme_color'] as String?,
          sortOrder: (row['sort_order'] as num?)?.toInt(),
          isRemote: true,
        );
        if (existingIndex >= 0) {
          nextWorlds[existingIndex] = incoming;
        } else {
          nextWorlds.add(incoming);
          added++;
        }
      }

      // PostgREST may cap a response at the configured row limit. Read
      // every published level in bounded, deterministically ordered pages.
      const pageSize = 500;
      final levelRows = <dynamic>[];
      var offset = 0;
      while (true) {
        final page = await client
            .from('levels')
            .select('id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,hint_first,hint_second,is_live_managed')
            .eq('is_published', true)
            .order('world_id')
            .order('level_number')
            .order('id')
            .range(offset, offset + pageSize - 1);
        levelRows.addAll(page);
        if (page.length < pageSize) break;
        offset += pageSize;
      }

      for (final raw in levelRows) {
        final row = Map<String, dynamic>.from(raw as Map);
        final worldId = (row['world_id'] as num).toInt();
        if (!visibleWorldIds.contains(worldId)) continue;
        final id = row['id'] as String;
        final existingIndex = nextLevels.indexWhere((level) => level.id == id);
        final managed = row['is_live_managed'] == true;
        // Existing packaged levels are intentionally untouched until an admin
        // explicitly saves them. Newly created DB-only stages are additive.
        if (existingIndex >= 0 && !managed) continue;
        final payloadRaw = row['public_payload'];
        final payload = payloadRaw is Map
            ? Map<String, dynamic>.from(payloadRaw)
            : <String, dynamic>{};
        final typeName = row['game_type'] as String? ?? 'quick_choice';
        final type = PuzzleType.values.firstWhere(
          (value) => value.dbName == typeName,
          orElse: () => PuzzleType.quickChoice,
        );
        final options = _strings(payload['options'] ?? payload['rightItems']);
        final letters = _strings(payload['letters']);
        final cards = _strings(payload['memoryCards']);
        final groupItems = _strings(payload['items'] ?? payload['groupItems'] ?? payload['leftItems']);
        final pairs = <PairItem>[];
        final rawPairs = payload['pairs'];
        if (rawPairs is List) {
          for (final item in rawPairs.whereType<Map>()) {
            final pair = Map<String, dynamic>.from(item);
            final left = pair['left']?.toString() ?? '';
            final right = pair['right']?.toString() ?? '';
            if (left.isNotEmpty && right.isNotEmpty) pairs.add(PairItem(left, right));
          }
        }
        final remote = PuzzleLevel(
          id: id,
          world: worldId,
          number: (row['level_number'] as num).toInt(),
          type: type,
          difficulty: (row['difficulty'] as num).toInt(),
          title: row['title'] as String? ?? 'مرحلة جديدة',
          clue: row['clue'] as String? ?? '',
          emoji: payload['emoji']?.toString() ?? '🧩',
          imageUrl: payload['imageUrl']?.toString() ?? payload['image_url']?.toString() ?? '',
          answerLength: (payload['answerLength'] as num?)?.toInt() ?? 0,
          letters: letters,
          answer: '', // The accepted answer is only kept in private.level_answers.
          hint: row['hint_first'] as String? ?? '',
          options: options,
          memoryCards: cards,
          mazeRows: (payload['mazeRows'] as num?)?.toInt() ?? 3,
          mazeCols: (payload['mazeCols'] as num?)?.toInt() ?? 3,
          mazeBlocked: _ints(payload['mazeBlocked']),
          mazeStart: (payload['mazeStart'] as num?)?.toInt() ?? 0,
          mazeEnd: (payload['mazeEnd'] as num?)?.toInt() ?? 8,
          pairs: pairs,
          groupItems: groupItems,
          correctIndexes: const [],
          isRemote: true,
          secondHintText: row['hint_second'] as String? ?? '',
        );
        if (existingIndex >= 0) {
          nextLevels[existingIndex] = remote;
        } else {
          nextLevels.add(remote);
          added++;
        }
      }

      // Refresh counts after adding/editing live levels and preserve the map's
      // handcrafted route ordering unless the admin explicitly changes order.
      for (var i = 0; i < nextWorlds.length; i++) {
        final world = nextWorlds[i];
        final count = nextLevels.where((level) => level.world == world.id).length;
        nextWorlds[i] = WorldInfo(
          id: world.id,
          name: world.name,
          subtitle: world.subtitle,
          emoji: world.emoji,
          color: world.color,
          levelCount: count,
          unlockAfter: world.unlockAfter,
          countryCode: world.countryCode,
          countryName: world.countryName,
          themeColorHex: world.themeColorHex,
          sortOrder: world.sortOrder,
          isRemote: world.isRemote,
        );
      }
      nextWorlds.sort((a, b) {
        final aOrder = a.sortOrder ?? _bundledDisplayOrder(a.id);
        final bOrder = b.sortOrder ?? _bundledDisplayOrder(b.id);
        return aOrder.compareTo(bOrder);
      });
      nextLevels.sort((a, b) {
        final world = a.world.compareTo(b.world);
        return world != 0 ? world : a.number.compareTo(b.number);
      });
      // Never publish an empty catalogue: fall back to the packaged game.
      if (nextWorlds.isEmpty || nextLevels.isEmpty) {
        _restoreBundled();
        return added;
      }
      worlds
        ..clear()
        ..addAll(nextWorlds);
      levels
        ..clear()
        ..addAll(nextLevels);
      _lastLoaded = DateTime.now();
    } catch (_) {
      // Failed refresh restores the downloadable offline game, never a partial
      // cloud catalogue or a blank screen.
      _restoreBundled();
    } finally {
      _loading = false;
    }
    return added;
  }

  static int _bundledDisplayOrder(int id) {
    final index = _bundledWorlds.indexWhere((world) => world.id == id);
    return index < 0 ? 100000 + id : index;
  }

  static Set<int> _intSet(dynamic value) => value is List
      ? value.whereType<num>().map((item) => item.toInt()).toSet()
      : <int>{};

  static Set<String> _stringSet(dynamic value) => value is List
      ? value.map((item) => item.toString()).where((item) => item.isNotEmpty).toSet()
      : <String>{};

  static List<String> _strings(dynamic value) => value is List
      ? value.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
      : <String>[];

  static List<int> _ints(dynamic value) => value is List
      ? value.whereType<num>().map((e) => e.toInt()).toList()
      : <int>[];

  static Color _parseColor(String? value) {
    final raw = value?.replaceFirst('#', '') ?? '';
    if (raw.length != 6) return const Color(0xFF20D6C2);
    final parsed = int.tryParse('FF$raw', radix: 16);
    return parsed == null ? const Color(0xFF20D6C2) : Color(parsed);
  }
}

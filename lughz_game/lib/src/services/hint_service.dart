import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_service.dart';

/// Single source of truth for the two hints available in every puzzle.
///
/// The first hint consumes a regenerating heart only once per level. The
/// second hint is granted only by callers that receive a successful rewarded
/// ad callback. Entitlements and the heart wallet are scoped to the signed-in
/// account, or to this device while playing as a guest.
class HintService {
  HintService._();

  static final HintService instance = HintService._();

  static const int maxHearts = 5;
  static const Duration heartInterval = Duration(minutes: 30);
  static const String _prefix = 'lughz_hint_v2';

  DateTime Function() clock = DateTime.now;
  String? _testingScope;
  static Future<void> _operationTail = Future<void>.value();

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final previous = _operationTail;
    final release = Completer<void>();
    _operationTail = release.future;
    return _runSerialized(previous, release, operation);
  }

  Future<T> _runSerialized<T>(
    Future<void> previous,
    Completer<void> release,
    Future<T> Function() operation,
  ) async {
    try {
      // A failed earlier operation must not poison the wallet queue forever.
      // The operation that follows it still gets a chance to read and validate
      // the persisted balance before changing it.
      try {
        await previous;
      } catch (_) {
        // Continue with the current transaction; release is handled below.
      }
      return await operation();
    } finally {
      if (!release.isCompleted) release.complete();
    }
  }

  // Widget/unit tests must not depend on an authenticated Supabase session.
  // A test may pin the service to a deterministic local scope; production
  // never sets this override.
  String get _scope =>
      _testingScope ?? CloudService.currentUser?.id ?? 'guest_device';
  String _key(String name, [String? scope]) =>
      '${_prefix}_${name}_${scope ?? _scope}';

  DateTime? _parseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toLocal();
  }

  Future<void> _migrateLegacyEntitlements(
    SharedPreferences prefs, {
    String? scope,
  }) async {
    final activeScope = scope ?? _scope;
    final marker = _key('legacy_migrated', activeScope);
    if (prefs.getBool(marker) == true) return;

    final legacyFirstKey = activeScope == 'guest_device'
        ? 'lughz_hint1_unlocked_levels_v1'
        : 'lughz_hint1_unlocked_levels_v1_$activeScope';
    final first =
        (prefs.getStringList(_key('first', activeScope)) ?? <String>[]).toSet();
    first.addAll(prefs.getStringList(legacyFirstKey) ?? const <String>[]);
    final second =
        (prefs.getStringList(_key('second', activeScope)) ?? <String>[]).toSet();
    // The previous rewarded-hint implementation stored guest entitlements
    // only on-device. Import those only into the guest scope; do not leak them
    // into a different signed-in account on a shared device.
    if (activeScope == 'guest_device') {
      second.addAll(prefs.getStringList('lughz_hint2_unlocked_levels_v1') ?? const <String>[]);
    }
    await prefs.setStringList(
        _key('first', activeScope), first.toList()..sort());
    await prefs.setStringList(
        _key('second', activeScope), second.toList()..sort());
    await prefs.setBool(marker, true);
  }

  Future<Map<String, dynamic>> _readHeartState(
    SharedPreferences prefs, {
    String? scope,
  }) async {
    final activeScope = scope ?? _scope;
    await _migrateLegacyEntitlements(prefs, scope: activeScope);
    final raw = prefs.getString(_key('wallet', activeScope));
    final now = clock();
    var hearts = maxHearts;
    DateTime? nextHeartAt;
    if (raw != null) {
      try {
        final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        hearts = ((data['hearts'] as num?)?.toInt() ?? maxHearts)
            .clamp(0, maxHearts)
            .toInt();
        nextHeartAt = _parseDate(data['nextHeartAt']);
      } catch (_) {
        hearts = maxHearts;
      }
    }

    if (hearts < maxHearts && nextHeartAt != null && !now.isBefore(nextHeartAt)) {
      final elapsed = now.difference(nextHeartAt).inSeconds;
      final gained = 1 + (elapsed ~/ heartInterval.inSeconds);
      hearts = (hearts + gained).clamp(0, maxHearts).toInt();
      if (hearts == maxHearts) {
        nextHeartAt = null;
      } else {
        nextHeartAt = nextHeartAt.add(heartInterval * gained);
      }
    }
    if (hearts == maxHearts) nextHeartAt = null;

    final normalized = <String, dynamic>{
      'hearts': hearts,
      'nextHeartAt': nextHeartAt?.toUtc().toIso8601String(),
    };
    await prefs.setString(
        _key('wallet', activeScope), jsonEncode(normalized));
    return normalized;
  }

  Future<int> hearts({String? scope}) async {
    final activeScope = scope ?? _scope;
    final prefs = await SharedPreferences.getInstance();
    final state = await _readHeartState(prefs, scope: activeScope);
    return state['hearts'] as int;
  }

  Future<DateTime?> nextHeartAt({String? scope}) async {
    final activeScope = scope ?? _scope;
    final prefs = await SharedPreferences.getInstance();
    final state = await _readHeartState(prefs, scope: activeScope);
    return _parseDate(state['nextHeartAt']);
  }

  Future<Set<String>> _unlocked(String name, {String? scope}) async {
    final activeScope = scope ?? _scope;
    final prefs = await SharedPreferences.getInstance();
    await _migrateLegacyEntitlements(prefs, scope: activeScope);
    return (prefs.getStringList(_key(name, activeScope)) ?? <String>[]).toSet();
  }

  Future<bool> hasFirstHint(String levelId, {String? scope}) async {
    final normalizedId = levelId.trim();
    if (normalizedId.isEmpty) return false;
    return (await _unlocked('first', scope: scope)).contains(normalizedId);
  }

  Future<bool> hasSecondHint(String levelId, {String? scope}) async {
    final normalizedId = levelId.trim();
    if (normalizedId.isEmpty) return false;
    return (await _unlocked('second', scope: scope)).contains(normalizedId);
  }

  Future<void> _queue(
    String type,
    String levelId, {
    String? scope,
  }) async {
    final activeScope = scope ?? _scope;
    final prefs = await SharedPreferences.getInstance();
    final key = _key('pending', activeScope);
    List<Map<String, dynamic>> queue = [];
    final raw = prefs.getString(key);
    if (raw != null) {
      try {
        queue = (jsonDecode(raw) as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } catch (_) {
        queue = [];
      }
    }
    final eventKey = '$type:$levelId';
    if (queue.any((e) => e['eventKey'] == eventKey)) return;
    queue.add({
      'type': type,
      'levelId': levelId,
      'eventKey': eventKey,
      'createdAt': clock().toUtc().toIso8601String(),
    });
    await prefs.setString(key, jsonEncode(queue));
  }

  Future<List<Map<String, dynamic>>> pendingEntitlements(
      {String? scope}) async {
    final activeScope = scope ?? _scope;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key('pending', activeScope));
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> removePending(String eventKey, {String? scope}) async {
    final activeScope = scope ?? _scope;
    final prefs = await SharedPreferences.getInstance();
    final queue = await pendingEntitlements(scope: activeScope);
    queue.removeWhere((e) => e['eventKey'] == eventKey);
    await prefs.setString(
        _key('pending', activeScope), jsonEncode(queue));
  }

  /// Unlocks first hint exactly once per player and level.
  /// Local persistence is immediate, so an offline player never loses a hint
  /// after restarting. A server entitlement is queued when connected.
  Future<bool> unlockFirstHint(String levelId, {String? scope}) {
    final activeScope = scope ?? _scope;
    return _serialize(() async {
      final normalizedId = levelId.trim();
      if (normalizedId.isEmpty) return false;
      if (await hasFirstHint(normalizedId, scope: activeScope)) return true;

      // Reserve the heart securely when the account service responds. The
      // short timeout prevents a disconnected phone from waiting on Supabase.
      final cloud = CloudService.client;
      var queueForSync = true;
      if (cloud != null &&
          activeScope != 'guest_device' &&
          CloudService.currentUser?.id == activeScope) {
        try {
          final result = await cloud.rpc(
            'unlock_first_hint_heart_secure',
            params: {'p_level_id': normalizedId},
          ).timeout(const Duration(seconds: 2));
          final data = result is Map
              ? Map<String, dynamic>.from(result)
              : <String, dynamic>{};
          if (data['ok'] == true && CloudService.currentUser?.id == activeScope) {
            final prefs = await SharedPreferences.getInstance();
            final unlocked =
                (prefs.getStringList(_key('first', activeScope)) ?? <String>[])
                    .toSet()
                  ..add(normalizedId);
            await prefs.setStringList(
              _key('first', activeScope),
              unlocked.toList()..sort(),
            );
            if (data['hearts'] is num) {
              await prefs.setString(
                _key('wallet', activeScope),
                jsonEncode({
                  'hearts': (data['hearts'] as num).toInt().clamp(0, maxHearts),
                  'nextHeartAt': data['next_heart_at'] as String?,
                }),
              );
            }
            await removePending('first_hint:$normalizedId', scope: activeScope);
            return true;
          }

          // Bundled/offline catalogue stages may not have a cloud row. They
          // can still use the local heart wallet, but should not create a
          // permanently failing cloud-sync event. Other server denials (most
          // importantly no_hearts) remain authoritative and are not bypassed.
          if (data['code'] == 'level_not_found') {
            queueForSync = false;
          } else {
            return false;
          }
        } catch (_) {
          // A network timeout/error uses the cached wallet and queues the
          // entitlement for reconciliation when the account reconnects.
        }
      }

      // Local persistence is immediate for guest play, unsupported bundled
      // stages, and network failures.
      final prefs = await SharedPreferences.getInstance();
      final wallet = await _readHeartState(prefs, scope: activeScope);
      final available = wallet['hearts'] as int;
      if (available <= 0) return false;

      final unlocked =
          (prefs.getStringList(_key('first', activeScope)) ?? <String>[])
              .toSet();
      if (unlocked.contains(normalizedId)) return true;

      final remaining = available - 1;
      final now = clock();
      var next = _parseDate(wallet['nextHeartAt']);
      if (available == maxHearts) next = now.add(heartInterval);
      if (remaining == maxHearts) next = null;
      await prefs.setString(
        _key('wallet', activeScope),
        jsonEncode({
          'hearts': remaining,
          'nextHeartAt': next?.toUtc().toIso8601String(),
        }),
      );
      unlocked.add(normalizedId);
      await prefs.setStringList(
        _key('first', activeScope),
        unlocked.toList()..sort(),
      );
      if (queueForSync) {
        await _queue('first_hint', normalizedId, scope: activeScope);
      }
      return true;
    });
  }

  /// Must be called only after RewardedHintAds reports onUserEarnedReward.
  /// Repeated calls for the same level are idempotent.
  Future<bool> grantRewardedSecondHint(String levelId, {String? scope}) {
    final activeScope = scope ?? _scope;
    return _serialize(() async {
      final normalizedId = levelId.trim();
      if (normalizedId.isEmpty) return false;
      final prefs = await SharedPreferences.getInstance();
      await _migrateLegacyEntitlements(prefs, scope: activeScope);
      final unlocked =
          (prefs.getStringList(_key('second', activeScope)) ?? <String>[])
              .toSet();
      if (unlocked.contains(normalizedId)) return true;
      unlocked.add(normalizedId);
      await prefs.setStringList(
        _key('second', activeScope),
        unlocked.toList()..sort(),
      );
      await _queue('second_hint', normalizedId, scope: activeScope);
      return true;
    });
  }

  /// Pulls account entitlements and heart balance after login/sync.
  /// Copies only the guest entitlements associated with recovered stages
  /// into the signed-in device namespace. The account heart balance is not
  /// overwritten, and this local import does not charge a second heart.
  Future<void> mergeGuestEntitlementsIntoAccount({
    required Iterable<String> levelIds,
    required String accountId,
  }) async {
    final ownerId = accountId.trim();
    if (ownerId.isEmpty || ownerId == 'guest_device') return;
    final ids = levelIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return;

    final first = <String>[];
    for (final id in ids) {
      if (await hasFirstHint(id, scope: 'guest_device')) first.add(id);
    }
    if (first.isEmpty) return;
    // Only the heart-backed first hint is imported as an account entitlement.
    // Rewarded second hints remain represented by the saved board draft; they
    // are not promoted to a verified account ad reward by a local guest copy.
    await mergeCloudState(
      firstHints: first,
      secondHints: const <String>[],
      hearts: null,
      nextHeartAt: null,
      scope: ownerId,
    );
  }

  Future<void> mergeCloudState({
    required List<String> firstHints,
    required List<String> secondHints,
    int? hearts,
    DateTime? nextHeartAt,
    String? scope,
  }) {
    final activeScope = scope ?? _scope;
    return _serialize(() async {
      final prefs = await SharedPreferences.getInstance();
      final first =
          (prefs.getStringList(_key('first', activeScope)) ?? <String>[])
              .toSet()
            ..addAll(firstHints);
      final second =
          (prefs.getStringList(_key('second', activeScope)) ?? <String>[])
              .toSet()
            ..addAll(secondHints);
      await prefs.setStringList(
        _key('first', activeScope),
        first.toList()..sort(),
      );
      await prefs.setStringList(
        _key('second', activeScope),
        second.toList()..sort(),
      );

      final pending = await pendingEntitlements(scope: activeScope);
      final awaitingFirstHintAck =
          pending.any((event) => event['type'] == 'first_hint');
      if (hearts != null && !awaitingFirstHintAck) {
        await prefs.setString(
          _key('wallet', activeScope),
          jsonEncode({
            'hearts': hearts.clamp(0, maxHearts),
            'nextHeartAt': nextHeartAt?.toUtc().toIso8601String(),
          }),
        );
      }
    });
  }

  @visibleForTesting
  void setClockForTesting(DateTime Function() value) => clock = value;

  @visibleForTesting
  Future<void> resetForTesting({String scope = 'guest_device'}) async {
    // The hint service tests exercise local persistence and heart accounting,
    // not the live RPC path. Pin the test instance to a guest scope so CI
    // environment/auth state can never turn a widget test into a network call.
    _testingScope = scope;
    final activeScope = _scope;
    final prefs = await SharedPreferences.getInstance();
    for (final name in [
      'wallet',
      'first',
      'second',
      'pending',
      'legacy_migrated',
    ]) {
      await prefs.remove(_key(name, activeScope));
    }
    clock = DateTime.now;
    _operationTail = Future<void>.value();
  }
}

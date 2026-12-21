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
  static Future<void> _operationTail = Future<void>.value();

  Future<T> _serialize<T>(Future<T> Function() operation) async {
    final previous = _operationTail;
    final release = Completer<void>();
    _operationTail = release.future;
    await previous;
    try {
      return await operation();
    } finally {
      release.complete();
    }
  }

  String get _scope => CloudService.currentUser?.id ?? 'guest_device';
  String _key(String name) => '${_prefix}_${name}_$_scope';

  DateTime? _parseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toLocal();
  }

  Future<void> _migrateLegacyEntitlements(SharedPreferences prefs) async {
    final marker = _key('legacy_migrated');
    if (prefs.getBool(marker) == true) return;

    final legacyFirstKey = _scope == 'guest_device'
        ? 'lughz_hint1_unlocked_levels_v1'
        : 'lughz_hint1_unlocked_levels_v1_$_scope';
    final first = (prefs.getStringList(_key('first')) ?? <String>[]).toSet();
    first.addAll(prefs.getStringList(legacyFirstKey) ?? const <String>[]);
    final second = (prefs.getStringList(_key('second')) ?? <String>[]).toSet();
    // The previous rewarded-hint implementation stored guest entitlements
    // only on-device. Import those only into the guest scope; do not leak them
    // into a different signed-in account on a shared device.
    if (_scope == 'guest_device') {
      second.addAll(prefs.getStringList('lughz_hint2_unlocked_levels_v1') ?? const <String>[]);
    }
    await prefs.setStringList(_key('first'), first.toList()..sort());
    await prefs.setStringList(_key('second'), second.toList()..sort());
    await prefs.setBool(marker, true);
  }

  Future<Map<String, dynamic>> _readHeartState(SharedPreferences prefs) async {
    await _migrateLegacyEntitlements(prefs);
    final raw = prefs.getString(_key('wallet'));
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
    await prefs.setString(_key('wallet'), jsonEncode(normalized));
    return normalized;
  }

  Future<int> hearts() async {
    final prefs = await SharedPreferences.getInstance();
    final state = await _readHeartState(prefs);
    return state['hearts'] as int;
  }

  Future<DateTime?> nextHeartAt() async {
    final prefs = await SharedPreferences.getInstance();
    final state = await _readHeartState(prefs);
    return _parseDate(state['nextHeartAt']);
  }

  Future<Set<String>> _unlocked(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await _migrateLegacyEntitlements(prefs);
    return (prefs.getStringList(_key(name)) ?? <String>[]).toSet();
  }

  Future<bool> hasFirstHint(String levelId) async =>
      (await _unlocked('first')).contains(levelId);

  Future<bool> hasSecondHint(String levelId) async =>
      (await _unlocked('second')).contains(levelId);

  Future<void> _queue(String type, String levelId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _key('pending');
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

  Future<List<Map<String, dynamic>>> pendingEntitlements() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key('pending'));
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

  Future<void> removePending(String eventKey) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = await pendingEntitlements();
    queue.removeWhere((e) => e['eventKey'] == eventKey);
    await prefs.setString(_key('pending'), jsonEncode(queue));
  }

  /// Unlocks first hint exactly once per player and level.
  /// Local persistence is immediate, so an offline player never loses a hint
  /// after restarting. A server entitlement is queued when connected.
  Future<bool> unlockFirstHint(String levelId) => _serialize(() async {
    final normalizedId = levelId.trim();
    if (normalizedId.isEmpty) return false;
    if (await hasFirstHint(normalizedId)) return true;

    // When signed in and online, let the server atomically reserve the heart
    // before revealing the hint. Network failures fall back to the cached
    // local wallet so offline play remains possible.
    final cloud = CloudService.client;
    if (cloud != null && CloudService.currentUser != null) {
      try {
        final result = await cloud.rpc(
          'unlock_first_hint_heart_secure',
          params: {'p_level_id': normalizedId},
        );
        final data = result is Map
            ? Map<String, dynamic>.from(result)
            : <String, dynamic>{};
        if (data['ok'] != true) return false;

        final prefs = await SharedPreferences.getInstance();
        final unlocked = (prefs.getStringList(_key('first')) ?? <String>[]).toSet()
          ..add(normalizedId);
        await prefs.setStringList(_key('first'), unlocked.toList()..sort());
        if (data['hearts'] is num) {
          await prefs.setString(_key('wallet'), jsonEncode({
            'hearts': (data['hearts'] as num).toInt().clamp(0, maxHearts),
            'nextHeartAt': data['next_heart_at'] as String?,
          }));
        }
        await removePending('first_hint:$normalizedId');
        return true;
      } catch (_) {
        // Fall through to the local queue while the network is unavailable.
      }
    }

    final prefs = await SharedPreferences.getInstance();
    final wallet = await _readHeartState(prefs);
    final available = wallet['hearts'] as int;
    if (available <= 0) return false;

    final unlocked = (prefs.getStringList(_key('first')) ?? <String>[]).toSet();
    if (unlocked.contains(normalizedId)) return true;

    final remaining = available - 1;
    final now = clock();
    var next = _parseDate(wallet['nextHeartAt']);
    if (available == maxHearts) next = now.add(heartInterval);
    if (remaining == maxHearts) next = null;
    await prefs.setString(_key('wallet'), jsonEncode({
      'hearts': remaining,
      'nextHeartAt': next?.toUtc().toIso8601String(),
    }));
    unlocked.add(normalizedId);
    await prefs.setStringList(_key('first'), unlocked.toList()..sort());
    await _queue('first_hint', normalizedId);
    return true;
  });

  /// Must be called only after RewardedHintAds reports onUserEarnedReward.
  /// Repeated calls for the same level are idempotent.
  Future<bool> grantRewardedSecondHint(String levelId) => _serialize(() async {
    final normalizedId = levelId.trim();
    if (normalizedId.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    await _migrateLegacyEntitlements(prefs);
    final unlocked = (prefs.getStringList(_key('second')) ?? <String>[]).toSet();
    if (unlocked.contains(normalizedId)) return true;
    unlocked.add(normalizedId);
    await prefs.setStringList(_key('second'), unlocked.toList()..sort());
    await _queue('second_hint', normalizedId);
    return true;
  });

  /// Pulls account entitlements and heart balance after login/sync.
  Future<void> mergeCloudState({
    required List<String> firstHints,
    required List<String> secondHints,
    int? hearts,
    DateTime? nextHeartAt,
  }) => _serialize(() async {
    final prefs = await SharedPreferences.getInstance();
    final first = (prefs.getStringList(_key('first')) ?? <String>[]).toSet()
      ..addAll(firstHints);
    final second = (prefs.getStringList(_key('second')) ?? <String>[]).toSet()
      ..addAll(secondHints);
    await prefs.setStringList(_key('first'), first.toList()..sort());
    await prefs.setStringList(_key('second'), second.toList()..sort());

    final pending = await pendingEntitlements();
    final awaitingFirstHintAck = pending.any((event) => event['type'] == 'first_hint');
    if (hearts != null && !awaitingFirstHintAck) {
      await prefs.setString(_key('wallet'), jsonEncode({
        'hearts': hearts.clamp(0, maxHearts),
        'nextHeartAt': nextHeartAt?.toUtc().toIso8601String(),
      }));
    }
  });

  @visibleForTesting
  void setClockForTesting(DateTime Function() value) => clock = value;

  @visibleForTesting
  Future<void> resetForTesting() async {
    final prefs = await SharedPreferences.getInstance();
    for (final name in ['wallet', 'first', 'second', 'pending', 'legacy_migrated']) {
      await prefs.remove(_key(name));
    }
    clock = DateTime.now;
    _operationTail = Future<void>.value();
  }
}

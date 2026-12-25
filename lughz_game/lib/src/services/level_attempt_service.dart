import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_service.dart';

/// Device-side attempt persistence for bundled/offline and guest play.
/// Signed-in online attempts are enforced by Supabase migration 013 instead.
/// A device clock can be changed while offline; only the server lock is authoritative.
class LevelAttemptService {
  LevelAttemptService({String Function()? scopeResolver})
      : _scopeResolver = scopeResolver;

  final String Function()? _scopeResolver;
  static Future<void> _tail = Future<void>.value();
  static String? _testingScope;

  static const int maxAttemptsBeforeCooldown = 2;
  static const int cooldownSeconds = 30;
  static const String _prefix = 'lughz_level_attempts_v1';

  String get _activeScope =>
      _scopeResolver?.call() ?? _testingScope ??
      CloudService.currentUser?.id ?? 'guest_device';

  @visibleForTesting
  static void resetForTesting({String scope = 'guest_device'}) {
    // Keep widget tests completely offline and clear any stale serialized tail
    // left by a previous test. Production never sets this override.
    _testingScope = scope;
    _tail = Future<void>.value();
  }

  String _key(String scope, String levelId) {
    final safeScope = scope.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final safeLevel = levelId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return '${_prefix}_${safeScope}_$safeLevel';
  }

  Future<T> _serialized<T>(Future<T> Function() operation) async {
    final previous = _tail;
    final release = Completer<void>();
    _tail = release.future;
    // A failed state/write operation must not leave the shared attempt queue
    // unresolved. That used to block startup restoration and all later hints.
    try {
      await previous;
    } catch (_) {
      // Continue after the failed predecessor; each caller handles its own error.
    }
    try {
      return await operation();
    } finally {
      if (!release.isCompleted) release.complete();
    }
  }

  Future<Map<String, dynamic>> state(String levelId, {String? scope}) async {
    final owner = scope ?? _activeScope;
    final remote = await _readServerState(levelId, owner);
    if (remote != null) return remote;
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(owner, levelId);
      final raw = prefs.getString(key);
      if (raw == null) return _emptyState();

      Map<String, dynamic> stored;
      try {
        stored = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {
        await prefs.remove(key);
        return _emptyState();
      }

      var wrong = (stored['wrongAttempts'] as num?)?.toInt() ?? 0;
      final total = (stored['totalWrongAttempts'] as num?)?.toInt() ?? wrong;
      final lockedUntilMs = (stored['lockedUntilMs'] as num?)?.toInt();
      final lockedUntil = lockedUntilMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lockedUntilMs);
      final now = DateTime.now();
      if (lockedUntil != null && !lockedUntil.isAfter(now)) {
        wrong = 0;
        await _write(prefs, key, wrong, total, null);
      }
      final currentLock = lockedUntil != null && lockedUntil.isAfter(now)
          ? lockedUntil
          : null;
      return {
        'wrongAttempts': wrong,
        'totalWrongAttempts': total,
        'attemptsRemaining': (maxAttemptsBeforeCooldown - wrong)
            .clamp(0, maxAttemptsBeforeCooldown),
        'lockedUntil': currentLock,
        'remainingSeconds': currentLock == null
            ? 0
            : currentLock.difference(now).inSeconds.clamp(1, cooldownSeconds),
        'locked': currentLock != null,
      };
    });
  }

  Future<Map<String, dynamic>> recordWrong(String levelId,
      {String? scope}) async {
    final owner = scope ?? _activeScope;
    final remote = await _recordServerWrong(levelId, owner);
    if (remote != null) return remote;
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(owner, levelId);
      final raw = prefs.getString(key);
      var wrong = 0;
      var total = 0;
      int? lockedUntilMs;
      if (raw != null) {
        try {
          final stored = Map<String, dynamic>.from(jsonDecode(raw) as Map);
          wrong = (stored['wrongAttempts'] as num?)?.toInt() ?? 0;
          total = (stored['totalWrongAttempts'] as num?)?.toInt() ?? wrong;
          lockedUntilMs = (stored['lockedUntilMs'] as num?)?.toInt();
        } catch (_) {
          wrong = 0;
          total = 0;
          lockedUntilMs = null;
        }
      }
      final now = DateTime.now();
      if (lockedUntilMs != null &&
          DateTime.fromMillisecondsSinceEpoch(lockedUntilMs).isAfter(now)) {
        final lockedUntil = DateTime.fromMillisecondsSinceEpoch(lockedUntilMs);
        return _status(wrong, total, lockedUntil, now);
      }
      if (lockedUntilMs != null) wrong = 0;

      wrong++;
      total++;
      final lockedUntil = wrong >= maxAttemptsBeforeCooldown
          ? now.add(const Duration(seconds: cooldownSeconds))
          : null;
      await _write(prefs, key, wrong, total, lockedUntil);
      return _status(wrong, total, lockedUntil, now);
    });
  }

  Future<Map<String, dynamic>?> _readServerState(
      String levelId, String owner) async {
    final client = CloudService.client;
    if (client == null || CloudService.currentUser?.id != owner) return null;
    try {
      final raw = await client.rpc('get_level_attempt_state_secure', params: {
        'p_level_id': levelId,
      }).timeout(const Duration(seconds: 2));
      if (CloudService.currentUser?.id != owner ||
          raw is! Map ||
          raw['ok'] != true) {
        return null;
      }
      return _normalizeServer(raw);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _recordServerWrong(
      String levelId, String owner) async {
    final client = CloudService.client;
    if (client == null || CloudService.currentUser?.id != owner) return null;
    try {
      final raw = await client.rpc('record_level_wrong_attempt_secure', params: {
        'p_level_id': levelId,
      }).timeout(const Duration(seconds: 2));
      if (CloudService.currentUser?.id != owner || raw is! Map) return null;
      final data = Map<String, dynamic>.from(raw);
      if (data['code'] != 'wrong_answer' && data['code'] != 'attempts_locked') {
        return null;
      }
      return _normalizeServer(data);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _normalizeServer(Map<dynamic, dynamic> data) => {
        'wrongAttempts': (data['wrong_attempts'] as num?)?.toInt() ?? 0,
        'totalWrongAttempts':
            (data['total_wrong_attempts'] as num?)?.toInt() ?? 0,
        'attemptsRemaining': (data['attempts_remaining'] as num?)?.toInt() ?? 2,
        'remainingSeconds': (data['remaining_seconds'] as num?)?.toInt() ?? 0,
        'locked': data['locked'] == true,
      };

  Future<void> clear(String levelId, {String? scope}) async {
    final owner = scope ?? _activeScope;
    await _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(owner, levelId));
    });
  }

  Future<void> _write(SharedPreferences prefs, String key, int wrong,
      int total, DateTime? lockedUntil) async {
    await prefs.setString(key, jsonEncode({
      'wrongAttempts': wrong,
      'totalWrongAttempts': total,
      'lockedUntilMs': lockedUntil?.millisecondsSinceEpoch,
    }));
  }

  Map<String, dynamic> _status(
          int wrong, int total, DateTime? lockedUntil, DateTime now) =>
      {
        'wrongAttempts': wrong,
        'totalWrongAttempts': total,
        'attemptsRemaining': (maxAttemptsBeforeCooldown - wrong)
            .clamp(0, maxAttemptsBeforeCooldown),
        'remainingSeconds': lockedUntil == null
            ? 0
            : lockedUntil.difference(now).inSeconds.clamp(1, cooldownSeconds),
        'locked': lockedUntil != null && lockedUntil.isAfter(now),
      };

  Map<String, dynamic> _emptyState() => {
        'wrongAttempts': 0,
        'totalWrongAttempts': 0,
        'attemptsRemaining': maxAttemptsBeforeCooldown,
        'lockedUntil': null,
        'remainingSeconds': 0,
        'locked': false,
      };
}

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_service.dart';

/// Stores the exact stage the player was working on and lightweight puzzle
/// drafts. Local writes always happen first; cloud snapshots are best-effort.
/// Data is namespaced by account and never cleared on sign-out.
class LevelSessionService {
  LevelSessionService._();
  static final LevelSessionService instance = LevelSessionService._();

  static Future<void> _writeTail = Future<void>.value();
  static Future<void> _cloudWriteTail = Future<void>.value();
  static Timer? _cloudSyncDebounce;
  static String? _scheduledLevelId;
  static Map<String, dynamic>? _scheduledDraft;

  String get _scope => CloudService.currentUser?.id ?? 'guest_device';
  String _activeKey(String scope) => 'lughz_active_level_v1_$scope';
  String _activeUpdatedAtKey(String scope) => 'lughz_active_level_updated_v1_$scope';
  String _pendingCloudClearKey(String scope) => 'lughz_session_cloud_clear_pending_v1_$scope';
  String _draftKey(String scope, String levelId) =>
      'lughz_level_draft_v1_${scope}_$levelId';

  Future<void> _serializeWrite(Future<void> Function() action) async {
    final previous = _writeTail;
    final release = Completer<void>();
    _writeTail = release.future;
    try {
      await previous;
    } catch (_) {
      // A failed earlier write must not poison the queue forever.
    }
    try {
      await action();
    } finally {
      if (!release.isCompleted) release.complete();
    }
  }

  Future<void> activate(String levelId) async {
    final id = levelId.trim();
    if (id.isEmpty) return;
    final scope = _scope;
    final timestamp = DateTime.now().toUtc().toIso8601String();
    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activeKey(scope), id);
      await prefs.setString(_activeUpdatedAtKey(scope), timestamp);
      await prefs.setBool(_pendingCloudClearKey(scope), false);
    });
    _scheduleCloudSync(levelId: id);
  }

  Future<String?> activeLevelId({String? scope}) async {
    final ownerScope = scope ?? _scope;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeKey(ownerScope));
  }

  Future<void> saveDraft(String levelId, Map<String, dynamic> draft) async {
    final scope = _scope;
    final key = _draftKey(scope, levelId);
    final timestamp = DateTime.now().toUtc().toIso8601String();
    final snapshot = <String, dynamic>{...draft, '_lughzUpdatedAt': timestamp};
    final encoded = jsonEncode(snapshot);
    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, encoded);
      await prefs.setString(_activeKey(scope), levelId);
      await prefs.setString(_activeUpdatedAtKey(scope), timestamp);
      await prefs.setBool(_pendingCloudClearKey(scope), false);
    });
    _scheduleCloudSync(levelId: levelId, draft: snapshot);
  }

  Future<Map<String, dynamic>> loadDraft(String levelId) async {
    final scope = _scope;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftKey(scope, levelId));
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> clearDraft(String levelId) async {
    final scope = _scope;
    final key = _draftKey(scope, levelId);
    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    });
  }

  /// Copies a guest's active stage/draft into the account namespace only when
  /// the account has no more recent local session. The guest copy is retained.
  Future<void> mergeGuestSessionToAccount() async {
    final user = CloudService.currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    final guestActive = prefs.getString(_activeKey('guest_device'));
    if (guestActive == null || guestActive.trim().isEmpty) return;

    final accountActive = prefs.getString(_activeKey(user.id));
    if (accountActive == null || accountActive.trim().isEmpty) {
      final guestUpdated = prefs.getString(_activeUpdatedAtKey('guest_device')) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true).toIso8601String();
      await prefs.setString(_activeKey(user.id), guestActive);
      await prefs.setString(_activeUpdatedAtKey(user.id), guestUpdated);
      final guestDraftRaw = prefs.getString(_draftKey('guest_device', guestActive));
      if (guestDraftRaw != null && guestDraftRaw.isNotEmpty) {
        await prefs.setString(_draftKey(user.id, guestActive), guestDraftRaw);
      }
    }
    // The caller restores a possibly newer cloud snapshot before uploading.
  }

  /// Debounces remote snapshots only for an authenticated, configured account.
  ///
  /// Guest/offline play is fully local. Scheduling a cloud timer for a guest
  /// cannot ever succeed (syncToCloud returns false without a user/client), and
  /// leaves a pending Timer in widget tests after the screen has been disposed.
  /// Avoid creating that no-op timer while preserving every local write.
  void _scheduleCloudSync({String? levelId, Map<String, dynamic>? draft}) {
    if (CloudService.currentUser == null || CloudService.client == null) {
      _cloudSyncDebounce?.cancel();
      _cloudSyncDebounce = null;
      _scheduledLevelId = null;
      _scheduledDraft = null;
      return;
    }

    _scheduledLevelId = levelId;
    _scheduledDraft = draft == null ? null : Map<String, dynamic>.from(draft);
    _cloudSyncDebounce?.cancel();
    _cloudSyncDebounce = Timer(const Duration(milliseconds: 600), () {
      final pendingLevel = _scheduledLevelId;
      final pendingDraft = _scheduledDraft;
      _scheduledLevelId = null;
      _scheduledDraft = null;
      _cloudSyncDebounce = null;
      unawaited(syncToCloud(levelId: pendingLevel, draft: pendingDraft).then<void>((_) {}));
    });
  }

  /// Pushes the current account's local snapshot. Local progress is never
  /// blocked by network errors; the next normal sync retries the snapshot.
  /// Rapid per-letter draft writes are coalesced into one network save.
  Future<bool> syncToCloud({String? levelId, Map<String, dynamic>? draft}) async {
    _cloudSyncDebounce?.cancel();
    _cloudSyncDebounce = null;
    _scheduledLevelId = null;
    _scheduledDraft = null;
    final previous = _cloudWriteTail;
    final release = Completer<void>();
    _cloudWriteTail = release.future;
    try {
      try {
        await previous;
      } catch (_) {
        // A failed snapshot must not block later, newer snapshots.
      }
      return await _syncToCloud(levelId: levelId, draft: draft);
    } finally {
      if (!release.isCompleted) release.complete();
    }
  }

  Future<bool> _syncToCloud({String? levelId, Map<String, dynamic>? draft}) async {
    final user = CloudService.currentUser;
    final client = CloudService.client;
    if (user == null || client == null) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_pendingCloudClearKey(user.id)) == true) {
        if (CloudService.currentUser?.id != user.id) return false;
        final clearResult = await client.rpc('clear_player_game_session_secure')
            .timeout(const Duration(seconds: 6));
        final clearData = clearResult is Map
            ? Map<String, dynamic>.from(clearResult)
            : <String, dynamic>{};
        if (clearData['ok'] == true && CloudService.currentUser?.id == user.id) {
          await prefs.setBool(_pendingCloudClearKey(user.id), false);
          return true;
        }
        return false;
      }
      final active = (levelId ?? prefs.getString(_activeKey(user.id)))?.trim();
      if (active == null || active.isEmpty) return false;
      Map<String, dynamic> snapshot;
      if (draft != null) {
        snapshot = Map<String, dynamic>.from(draft);
      } else {
        final raw = prefs.getString(_draftKey(user.id, active));
        if (raw == null || raw.isEmpty) {
          snapshot = <String, dynamic>{
            '_lughzUpdatedAt': prefs.getString(_activeUpdatedAtKey(user.id)) ??
                DateTime.now().toUtc().toIso8601String(),
          };
        } else {
          snapshot = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        }
      }
      if (CloudService.currentUser?.id != user.id) return false;
      final result = await client.rpc('save_player_game_session_secure', params: {
        'p_level_id': active,
        'p_draft': snapshot,
      }).timeout(const Duration(seconds: 6));
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      return data['ok'] == true && CloudService.currentUser?.id == user.id;
    } catch (_) {
      // The local draft remains the source of truth until the cloud accepts it.
      // A later sync retries; never clear or replace the local copy here.
      return false;
    }
  }

  /// Restores a newer cloud session onto this device. Cloud state only wins
  /// when its timestamp is newer than the local draft, avoiding stale overwrite.
  Future<bool> restoreCloudSession() async {
    final user = CloudService.currentUser;
    final client = CloudService.client;
    if (user == null || client == null) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_pendingCloudClearKey(user.id)) == true) return false;
      final raw = await client.rpc('get_player_game_session_secure')
          .timeout(const Duration(seconds: 7));
      final row = raw is List
          ? (raw.isEmpty ? null : Map<String, dynamic>.from(raw.first as Map))
          : raw is Map
              ? Map<String, dynamic>.from(raw)
              : null;
      if (row == null || CloudService.currentUser?.id != user.id) return false;
      final levelId = row['level_id']?.toString().trim() ?? '';
      if (levelId.isEmpty) return false;
      final cloudUpdated = DateTime.tryParse(row['updated_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final localRaw = prefs.getString(_draftKey(user.id, levelId));
      DateTime localUpdated = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      if (localRaw != null && localRaw.isNotEmpty) {
        try {
          final local = Map<String, dynamic>.from(jsonDecode(localRaw) as Map);
          localUpdated = DateTime.tryParse(local['_lughzUpdatedAt']?.toString() ?? '') ?? localUpdated;
        } catch (_) {}
      } else {
        final activeUpdated = DateTime.tryParse(
          prefs.getString(_activeUpdatedAtKey(user.id)) ?? '',
        );
        if (activeUpdated != null) localUpdated = activeUpdated;
      }
      if (cloudUpdated.isBefore(localUpdated)) return false;

      final cloudDraftRaw = row['draft'];
      final cloudDraft = cloudDraftRaw is Map
          ? Map<String, dynamic>.from(cloudDraftRaw)
          : <String, dynamic>{};
      cloudDraft['_lughzUpdatedAt'] = cloudUpdated.toUtc().toIso8601String();
      await _serializeWrite(() async {
        await prefs.setString(_activeKey(user.id), levelId);
        await prefs.setString(_activeUpdatedAtKey(user.id), cloudUpdated.toUtc().toIso8601String());
        await prefs.setString(_draftKey(user.id, levelId), jsonEncode(cloudDraft));
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Copies guest drafts into the signed-in account namespace without
  /// overwriting an account draft or deleting the guest recovery copy.
  Future<void> mergeGuestSessionIntoAccount({String? accountId}) async {
    final ownerId = (accountId ?? CloudService.currentUser?.id ?? '').trim();
    if (ownerId.isEmpty || ownerId == 'guest_device') return;

    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      final guestActiveKey = _activeKey('guest_device');
      final accountActiveKey = _activeKey(ownerId);
      final guestActive = prefs.getString(guestActiveKey);
      if (guestActive != null &&
          guestActive.trim().isNotEmpty &&
          !prefs.containsKey(accountActiveKey)) {
        await prefs.setString(accountActiveKey, guestActive);
      }

      final guestPrefix = 'lughz_level_draft_v1_guest_device_';
      final accountPrefix = 'lughz_level_draft_v1_${ownerId}_';
      final keys = prefs.getKeys()
          .where((key) => key.startsWith(guestPrefix))
          .toList(growable: false);
      for (final key in keys) {
        final suffix = key.substring(guestPrefix.length);
        final targetKey = '$accountPrefix$suffix';
        if (prefs.containsKey(targetKey)) continue;
        final draft = prefs.getString(key);
        if (draft != null && draft.isNotEmpty) {
          await prefs.setString(targetKey, draft);
        }
      }
    });
  }

  Future<void> clearActive({String? expectedLevelId}) async {
    final scope = _scope;
    var removed = false;
    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      final key = _activeKey(scope);
      if (expectedLevelId != null && prefs.getString(key) != expectedLevelId) {
        return;
      }
      await prefs.remove(key);
      await prefs.remove(_activeUpdatedAtKey(scope));
      await prefs.setBool(_pendingCloudClearKey(scope), true);
      removed = true;
    });
    if (removed && CloudService.currentUser?.id == scope && CloudService.client != null) {
      try {
        final raw = await CloudService.client!.rpc('clear_player_game_session_secure')
            .timeout(const Duration(seconds: 5));
        final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
        if (data['ok'] == true && CloudService.currentUser?.id == scope) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_pendingCloudClearKey(scope), false);
        }
      } catch (_) {
        // Pending clear is retained so resume sync cannot resurrect the old stage.
      }
    }
  }
}

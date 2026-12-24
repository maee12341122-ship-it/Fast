import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_service.dart';

/// Stores the exact stage the player was working on and lightweight puzzle
/// drafts. Data is namespaced by account and is never cleared on sign-out.
class LevelSessionService {
  LevelSessionService._();
  static final LevelSessionService instance = LevelSessionService._();

  static Future<void> _writeTail = Future<void>.value();

  String get _scope => CloudService.currentUser?.id ?? 'guest_device';
  String _activeKey(String scope) => 'lughz_active_level_v1_$scope';
  String _draftKey(String scope, String levelId) =>
      'lughz_level_draft_v1_${scope}_$levelId';

  Future<void> _serializeWrite(Future<void> Function() action) async {
    final previous = _writeTail;
    final release = Completer<void>();
    _writeTail = release.future;
    try {
      // A failed earlier write must not permanently block every later draft
      // save. Continue in order, then always release the next queued writer.
      try {
        await previous;
      } catch (_) {
        // The next write still validates and writes its own complete snapshot.
      }
      await action();
    } finally {
      if (!release.isCompleted) release.complete();
    }
  }

  Future<void> activate(String levelId) async {
    final id = levelId.trim();
    if (id.isEmpty) return;
    final scope = _scope;
    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activeKey(scope), id);
    });
  }

  Future<String?> activeLevelId() async {
    final scope = _scope;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeKey(scope));
  }

  Future<void> saveDraft(String levelId, Map<String, dynamic> draft) async {
    final scope = _scope;
    final key = _draftKey(scope, levelId);
    final encoded = jsonEncode(draft);
    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, encoded);
    });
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

  Future<void> clearActive({String? expectedLevelId}) async {
    final scope = _scope;
    await _serializeWrite(() async {
      final prefs = await SharedPreferences.getInstance();
      final key = _activeKey(scope);
      if (expectedLevelId != null && prefs.getString(key) != expectedLevelId) {
        return;
      }
      await prefs.remove(key);
    });
  }
}

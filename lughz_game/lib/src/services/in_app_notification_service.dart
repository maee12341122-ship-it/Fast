import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_settings_service.dart';

/// Local, in-app notification inbox. It works for guest players and does not
/// introduce a new Supabase table or change the existing cloud schema.
class InAppNotificationService {
  static const _storageKey = 'lughz_in_app_notifications_v1';
  static const maxItems = 50;
  static final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  static Future<List<Map<String, dynamic>>> all() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList()
        ..sort((a, b) => (b['createdAt'] ?? '').toString().compareTo(
              (a['createdAt'] ?? '').toString(),
            ));
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<int> unreadCount() async {
    final items = await all();
    final count = items.where((item) => item['read'] != true).length;
    unreadCountNotifier.value = count;
    return count;
  }

  static Future<void> add({
    required String id,
    required String title,
    required String body,
    String icon = '✨',
    String action = 'journey',
    String actionLabel = 'افتح الرحلة',
  }) async {
    if (id.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final items = await all();
    if (items.any((item) => item['id'] == id)) return;
    items.insert(0, {
      'id': id,
      'title': title,
      'body': body,
      'icon': icon,
      'action': action,
      'actionLabel': actionLabel,
      'read': false,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
    if (items.length > maxItems) {
      items.removeRange(maxItems, items.length);
    }
    await prefs.setString(_storageKey, jsonEncode(items));
    unreadCountNotifier.value = items.where((item) => item['read'] != true).length;
    await GameSettingsService.notificationFeedback();
  }

  static Future<void> markRead(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final items = await all();
    for (final item in items) {
      if (item['id'] == id) item['read'] = true;
    }
    await prefs.setString(_storageKey, jsonEncode(items));
    unreadCountNotifier.value = items.where((item) => item['read'] != true).length;
  }

  static Future<void> markAllRead() async {
    final prefs = await SharedPreferences.getInstance();
    final items = await all();
    for (final item in items) {
      item['read'] = true;
    }
    await prefs.setString(_storageKey, jsonEncode(items));
    unreadCountNotifier.value = 0;
  }
}

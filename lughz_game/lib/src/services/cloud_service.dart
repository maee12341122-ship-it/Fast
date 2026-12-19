import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CloudService {
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get configured => _url.startsWith('https://') && _key.isNotEmpty;
  static bool get initialized => configured && _initialized;
  static bool _initialized = false;
  static SupabaseClient? get client =>
      initialized ? Supabase.instance.client : null;
  static User? get currentUser => client?.auth.currentUser;

  /// True when the signed-in account is recognised as an admin by the server
  /// (its confirmed email is on the admin allow-list, or it is in admin_users).
  /// The server is the only authority; this value just drives the interface.
  static final ValueNotifier<bool> adminNotifier = ValueNotifier<bool>(false);
  static bool get isAdmin => adminNotifier.value;

  static Future<void> initialize() async {
    if (!configured || _initialized) return;
    await Supabase.initialize(url: _url, publishableKey: _key);
    _initialized = true;
    client!.auth.onAuthStateChange.listen((state) {
      if (state.session == null) {
        adminNotifier.value = false;
      } else if (state.event == AuthChangeEvent.signedIn ||
          state.event == AuthChangeEvent.initialSession ||
          state.event == AuthChangeEvent.tokenRefreshed) {
        refreshAdminStatus();
      }
    });
  }

  /// Asks the server whether the current account is an admin.
  /// Never throws: any failure simply means "not an admin".
  static Future<bool> refreshAdminStatus() async {
    final c = client;
    if (c == null || c.auth.currentUser == null) {
      adminNotifier.value = false;
      return false;
    }
    try {
      final result = await c.rpc('claim_admin_access');
      final data = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      adminNotifier.value = data['is_admin'] == true;
    } catch (_) {
      adminNotifier.value = false;
    }
    return adminNotifier.value;
  }

  static Future<void> sendEmailCode(String email) async {
    final c = client;
    if (c == null)
      throw StateError('الاتصال السحابي غير مُعد. يمكنك اللعب أوفلاين.');
    await c.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true);
  }

  static Future<void> verifyEmailCode(String email, String token) async {
    final c = client;
    if (c == null) throw StateError('الاتصال السحابي غير مُعد.');
    await c.auth.verifyOTP(
        email: email.trim(), token: token.trim(), type: OtpType.email);
  }

  static Future<void> signOut() async {
    final c = client;
    if (c != null) await c.auth.signOut();
    adminNotifier.value = false;
  }
}

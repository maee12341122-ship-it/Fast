import 'package:supabase_flutter/supabase_flutter.dart';

class CloudService {
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get configured => _url.startsWith('https://') && _key.isNotEmpty;
  static bool get initialized => configured && _initialized;
  static bool _initialized = false;
  static SupabaseClient? get client => initialized ? Supabase.instance.client : null;
  static User? get currentUser => client?.auth.currentUser;

  static Future<void> initialize() async {
    if (!configured || _initialized) return;
    await Supabase.initialize(url: _url, publishableKey: _key);
    _initialized = true;
  }

  static Future<void> sendEmailCode(String email) async {
    final c = client;
    if (c == null) throw StateError('الاتصال السحابي غير مُعد. يمكنك اللعب أوفلاين.');
    await c.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true);
  }

  static Future<void> verifyEmailCode(String email, String token) async {
    final c = client;
    if (c == null) throw StateError('الاتصال السحابي غير مُعد.');
    await c.auth.verifyOTP(email: email.trim(), token: token.trim(), type: OtpType.email);
  }

  static Future<void> signOut() async {
    final c = client;
    if (c != null) await c.auth.signOut();
  }
}

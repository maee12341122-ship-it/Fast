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

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static bool isValidEmail(String email) => RegExp(
        r"^[A-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?(?:\.[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?)+$",
        caseSensitive: false,
      ).hasMatch(normalizeEmail(email));

  /// Sends the passwordless email. Supabase decides whether this is a
  /// confirmation email or a passwordless sign-in according to account state.
  static Future<void> sendEmailCode(String email) async {
    final c = client;
    if (c == null) {
      throw StateError('الاتصال السحابي غير مُعد. يمكنك اللعب أوفلاين.');
    }
    final normalizedEmail = normalizeEmail(email);
    if (!isValidEmail(normalizedEmail)) {
      throw const FormatException('أدخل عنوان بريد إلكتروني صحيحاً.');
    }
    await c.auth.signInWithOtp(
      email: normalizedEmail,
      shouldCreateUser: true,
    );
  }

  static Future<void> verifyEmailCode(String email, String token) async {
    final c = client;
    if (c == null) throw StateError('الاتصال السحابي غير مُعد.');
    final normalizedEmail = normalizeEmail(email);
    final normalizedToken = token.trim();
    if (!isValidEmail(normalizedEmail)) {
      throw const FormatException('عنوان البريد الإلكتروني غير صحيح.');
    }
    if (!RegExp(r'^\d{6,8}$').hasMatch(normalizedToken)) {
      throw const FormatException('رمز التحقق يجب أن يتكون من 6 إلى 8 أرقام.');
    }
    await c.auth.verifyOTP(
      email: normalizedEmail,
      token: normalizedToken,
      type: OtpType.email,
    );
  }

  /// Converts Auth and network errors into a useful message without hiding the
  /// original Supabase response needed to diagnose delivery problems.
  static String authErrorForUi(Object error) {
    final raw = error is AuthException ? error.message : error.toString();
    final message = raw.trim();
    final lower = message.toLowerCase();

    if (error is FormatException) return error.message;
    if (lower.contains('rate limit') || lower.contains('too many')) {
      return 'تم تجاوز عدد محاولات الإرسال. انتظر قليلاً ثم أعد المحاولة. ($message)';
    }
    if (lower.contains('smtp') ||
        lower.contains('error sending') ||
        lower.contains('email provider') ||
        lower.contains('sending confirmation')) {
      return 'خدمة البريد في Supabase رفضت الإرسال. افحص إعداد SMTP وقالب البريد في لوحة Supabase. التفاصيل: $message';
    }
    if (lower.contains('signup') && lower.contains('disabled')) {
      return 'إنشاء الحسابات بالبريد معطّل في إعدادات Supabase. التفاصيل: $message';
    }
    if (lower.contains('socket') ||
        lower.contains('network') ||
        lower.contains('timeout') ||
        lower.contains('connection')) {
      return 'تعذر الاتصال بخدمة Supabase. افحص الإنترنت وحاول مجدداً. التفاصيل: $message';
    }
    return 'رفضت خدمة Supabase العملية. التفاصيل: $message';
  }

  static Future<void> signOut() async {
    final c = client;
    if (c != null) await c.auth.signOut();
    adminNotifier.value = false;
  }
}

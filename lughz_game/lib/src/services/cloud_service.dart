import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CloudService {
  static const String _rawUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _rawKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static String get _url => _rawUrl.trim();
  static String get _key => _rawKey.trim();

  /// Only a public client key may be embedded in a Flutter application.
  /// New keys start with `sb_publishable_`; legacy anon keys are JWTs whose
  /// payload contains role=anon. Secret/service_role keys are rejected.
  static bool isSupportedPublicKey(String value) {
    final key = value.trim();
    if (key.isEmpty ||
        key.startsWith('sb_secret_') ||
        key.startsWith('service_role_')) {
      return false;
    }

    if (key.startsWith('sb_publishable_')) {
      return key.length > 'sb_publishable_'.length + 8;
    }

    final parts = key.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) {
      return false;
    }

    try {
      final payloadBytes = base64Url.decode(base64Url.normalize(parts[1]));
      final payload = jsonDecode(utf8.decode(payloadBytes));
      return payload is Map && payload['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }

  static bool isValidProjectUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.scheme.toLowerCase() == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  static bool get configured =>
      isValidProjectUrl(_url) && isSupportedPublicKey(_key);
  static bool get initialized => configured && _initialized;
  static bool _initialized = false;

  static String get configurationError {
    if (_url.isEmpty) {
      return 'رابط Supabase غير موجود في إعدادات البناء. راجع SUPABASE_URL داخل مجموعة LUGHZ في Codemagic.';
    }
    if (!isValidProjectUrl(_url)) {
      return 'رابط Supabase غير صحيح. استخدم Project URL الذي يبدأ بـ https من المشروع نفسه.';
    }
    if (_key.isEmpty) {
      return 'مفتاح Supabase غير موجود. أضف SUPABASE_PUBLISHABLE_KEY إلى مجموعة LUGHZ في Codemagic.';
    }
    if (_key.startsWith('sb_secret_') || _key.startsWith('service_role_')) {
      return 'هذا مفتاح سري غير مسموح داخل تطبيق الهاتف. استخدم Publishable key أو anon key العام فقط.';
    }
    if (!isSupportedPublicKey(_key)) {
      return 'صيغة مفتاح Supabase غير معروفة. استخدم sb_publishable_ أو مفتاح anon القديم من المشروع نفسه.';
    }
    return '';
  }

  static SupabaseClient? get client =>
      initialized ? Supabase.instance.client : null;
  static User? get currentUser => client?.auth.currentUser;

  /// Server-recognised administrator status; the server remains authoritative.
  static final ValueNotifier<bool> adminNotifier = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> adminRoleNotifier = ValueNotifier<String?>(null);
  static String adminStatusMessage = 'لم يتم التحقق من صلاحية الإدارة بعد.';
  static final ValueNotifier<int> authRevisionNotifier = ValueNotifier<int>(0);
  static final ValueNotifier<int> progressRevisionNotifier = ValueNotifier<int>(0);
  static bool get isAdmin => adminNotifier.value;
  static bool get isOwner => adminRoleNotifier.value == 'owner';

  static Future<void> initialize() async {
    if (_initialized) return;
    if (!configured) throw StateError(configurationError);

    await Supabase.initialize(url: _url, publishableKey: _key);
    _initialized = true;
    client!.auth.onAuthStateChange.listen((state) {
      authRevisionNotifier.value++;
      if (state.session == null) {
        adminNotifier.value = false;
        adminRoleNotifier.value = null;
        adminStatusMessage = 'سجّل الدخول بالبريد الإلكتروني المعتمد للمشرف.';
      } else if (state.event == AuthChangeEvent.signedIn ||
          state.event == AuthChangeEvent.initialSession ||
          state.event == AuthChangeEvent.tokenRefreshed) {
        refreshAdminStatus();
      }
    });
  }

  /// Asks the server whether the current account is an administrator.
  /// Any failure simply means that the interface must not show admin tools.
  static Future<bool> refreshAdminStatus() async {
    final c = client;
    if (c == null) {
      adminNotifier.value = false;
      adminRoleNotifier.value = null;
      adminStatusMessage = configured
          ? 'تعذر تهيئة الاتصال بـ Supabase. تحقق من إعدادات الاتصال.'
          : configurationError;
      return false;
    }
    if (c.auth.currentUser == null) {
      adminNotifier.value = false;
      adminRoleNotifier.value = null;
      adminStatusMessage = 'سجّل الدخول أولاً بالبريد الإلكتروني الذي اعتمدته للمشرف.';
      return false;
    }
    try {
      final result = await c.rpc('claim_admin_access');
      final data = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      adminNotifier.value = data['is_admin'] == true;
      adminRoleNotifier.value = adminNotifier.value
          ? (data['role'] as String? ?? 'moderator')
          : null;
      if (adminNotifier.value) {
        adminStatusMessage = '';
      } else {
        final code = data['code']?.toString();
        adminStatusMessage = switch (code) {
          'not_signed_in' => 'انتهت جلسة الدخول. سجّل الدخول مجدداً.',
          _ => 'هذا البريد غير معتمد كمشرف أو لم يتم تأكيده بعد. '
              'تحقق من وجوده في private.admin_emails ومن تأكيد البريد في Supabase Auth.',
        };
      }
    } catch (error) {
      adminNotifier.value = false;
      adminRoleNotifier.value = null;
      final details = error.toString().toLowerCase();
      if (details.contains('claim_admin_access') || details.contains('pgrst202')) {
        adminStatusMessage = 'دالة التحقق من المشرف غير موجودة في قاعدة البيانات. '
            'راجع تطبيق ترحيلات 004 و012 ثم حدّث مخطط Supabase.';
      } else {
        adminStatusMessage = 'تعذر التحقق من صلاحية المشرف بسبب خطأ في اتصال قاعدة البيانات. '
            'تحقق من الاتصال وترحيلات الإدارة وسياسات قاعدة البيانات.';
      }
    }
    return adminNotifier.value;
  }

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static bool isValidEmail(String email) => RegExp(
        r"^[A-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?(?:\.[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?)+$",
        caseSensitive: false,
      ).hasMatch(normalizeEmail(email));

  static Future<void> sendEmailCode(String email, {bool shouldCreateUser = true}) async {
    final c = client;
    if (c == null) {
      throw StateError(
        configured
            ? 'تعذر تهيئة الاتصال السحابي.'
            : configurationError,
      );
    }
    final normalizedEmail = normalizeEmail(email);
    if (!isValidEmail(normalizedEmail)) {
      throw const FormatException('أدخل عنوان بريد إلكتروني صحيحاً.');
    }

    await c.auth.signInWithOtp(
      email: normalizedEmail,
      shouldCreateUser: shouldCreateUser,
    );
  }

  static Future<void> verifyEmailCode(String email, String token) async {
    final c = client;
    if (c == null) {
      throw StateError(configured ? 'تعذر تهيئة الاتصال السحابي.' : configurationError);
    }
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

  /// Converts errors into actionable Arabic messages while retaining the
  /// server detail. This distinguishes an invalid API key from SMTP failures.
  static String authErrorForUi(Object error) {
    final raw = error is AuthException ? error.message : error.toString();
    final message = raw.trim();
    final lower = message.toLowerCase();

    if (error is FormatException) return error.message;
    if (lower.contains('invalid api key') ||
        lower.contains('invalid apikey') ||
        lower.contains('bad api key')) {
      return 'مفتاح Supabase غير صالح أو لا يخص رابط المشروع الحالي. راجع SUPABASE_URL وSUPABASE_PUBLISHABLE_KEY في مجموعة LUGHZ، وتأكد أنهما من مشروع Supabase نفسه وأن المفتاح عام وليس secret أو service_role. أعد بناء التطبيق بعد التصحيح. التفاصيل: $message';
    }
    if (lower.contains('rate limit') || lower.contains('too many')) {
      return 'تم تجاوز عدد محاولات الإرسال. انتظر قليلاً ثم أعد المحاولة. ($message)';
    }
    if (lower.contains('smtp') ||
        lower.contains('error sending') ||
        lower.contains('email provider') ||
        lower.contains('sending confirmation')) {
      return 'خدمة البريد في Supabase رفضت الإرسال. بعد إصلاح المفتاح افحص إعداد SMTP وقالب البريد. التفاصيل: $message';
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
    adminRoleNotifier.value = null;
    authRevisionNotifier.value++;
  }
}

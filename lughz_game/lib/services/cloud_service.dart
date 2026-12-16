import 'package:supabase_flutter/supabase_flutter.dart';

class CloudService {
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get configured => _url.isNotEmpty && _key.isNotEmpty;
  static SupabaseClient? get client =>
      configured ? Supabase.instance.client : null;

  static Future<void> initialize() async {
    if (!configured) return;
    await Supabase.initialize(
      url: _url,
      anonKey: _key,
    );
  }
}

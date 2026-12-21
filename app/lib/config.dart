// Sozlamalar `flutter run --dart-define=...` orqali beriladi (qarang: app/run.ps1).
class AppConfig {
  static const String supabaseUrl = String.fromEnvironment("SUPABASE_URL");
  static const String supabaseAnonKey = String.fromEnvironment("SUPABASE_ANON_KEY");
  static const String appName = "meta_7_";

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}

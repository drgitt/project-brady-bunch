import 'runtime_config_stub.dart' if (dart.library.js_interop) 'runtime_config_web.dart' as runtime;

/// Where the app finds Supabase.
///
/// Build flags win:
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// On the web, a build without them reads `window.AGENTOS_CONFIG` from
/// web/config.js instead, which the Docker image writes from its environment
/// when the container starts. With neither, the app runs on simulated data.
class BackendConfig {
  const BackendConfig(this.url, this.anonKey);

  final String url;
  final String anonKey;

  bool get isLive => url.isNotEmpty && anonKey.isNotEmpty;

  static const _builtUrl = String.fromEnvironment('SUPABASE_URL');
  static const _builtKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static BackendConfig resolve() {
    if (_builtUrl.isNotEmpty && _builtKey.isNotEmpty) return const BackendConfig(_builtUrl, _builtKey);
    final r = runtime.readRuntimeConfig();
    return BackendConfig(r.url.trim(), r.anonKey.trim());
  }
}

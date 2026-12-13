import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Reads `window.AGENTOS_CONFIG = {supabaseUrl, supabaseAnonKey}` (web/config.js).
({String url, String anonKey}) readRuntimeConfig() {
  final cfg = globalContext['AGENTOS_CONFIG'];
  if (cfg == null || !cfg.isA<JSObject>()) return (url: '', anonKey: '');
  final obj = cfg as JSObject;
  String read(String key) {
    final v = obj[key];
    return v != null && v.isA<JSString>() ? (v as JSString).toDart : '';
  }

  return (url: read('supabaseUrl'), anonKey: read('supabaseAnonKey'));
}

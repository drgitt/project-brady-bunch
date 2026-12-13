/// Windows and Android have no config.js: only build flags apply.
({String url, String anonKey}) readRuntimeConfig() => (url: '', anonKey: '');

// A tiny, flexible i18n layer for Flutter apps.
// - Dev: read/write JSON via path_provider
// - Prod: read JSON from bundled assets
// - Auto key generation from raw text (e.g., "Welcome home" -> welcome_home)
// - Multi-locale with fallback (current -> base -> raw)
// - Notifies listeners when locale changes (use AnimatedBuilder/Provider/etc)

import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart'; // ChangeNotifier, kReleaseMode
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

enum I18nSource {
  files, // read/write from app docs (dev)
  assets, // read-only from assets (prod)
  auto, // try files first; if missing, fall back to assets
}

class I18nCollector with ChangeNotifier {
  // ------------ config ------------
  late final String baseLocale; // e.g., 'en'
  late final Set<String> supportedLocales; // e.g., {'en', 'ar'}
  late final I18nSource source;
  late final String assetsPrefix; // e.g., 'assets/i18n'
  String _currentLocale = '';

  // ------------ storage ------------
  final Map<String, String> _base = {}; // key -> base text
  final Map<String, Map<String, String>> _byLocale =
      {}; // locale -> (key -> text)
  final Map<String, String> _reverseBase = {}; // base text -> key

  bool _loaded = false;

  I18nCollector._internal();
  static final I18nCollector instance = I18nCollector._internal();

  // ------------ lifecycle ------------
  Future<void> init({
    required String baseLocale,
    required Set<String> locales,
    I18nSource? source,
    String assetsPrefix = 'assets/i18n',
  }) async {
    this.baseLocale = baseLocale;
    supportedLocales = locales;
    _currentLocale = baseLocale;
    this.assetsPrefix = assetsPrefix;

    // Default: favor files in debug/dev, assets in release
    this.source =
        source ?? (kReleaseMode ? I18nSource.assets : I18nSource.auto);

    for (final loc in supportedLocales) {
      _byLocale.putIfAbsent(loc, () => {});
    }
    await _loadAll();
    _loaded = true;
  }

  Future<void> _loadAll() async {
    await _loadLocale(baseLocale, intoBase: true);
    for (final loc in supportedLocales) {
      if (loc == baseLocale) continue;
      await _loadLocale(loc);
    }
  }

  Future<void> _loadLocale(String locale, {bool intoBase = false}) async {
    Map<String, String>? data;
    switch (source) {
      case I18nSource.files:
        data = await _readFromFiles(locale);
        break;
      case I18nSource.assets:
        data = await _readFromAssets(locale);
        break;
      case I18nSource.auto:
        data = await _readFromFiles(locale) ?? await _readFromAssets(locale);
        break;
    }
    if (data == null) return;

    if (intoBase) {
      _base
        ..clear()
        ..addAll(data);
      _reverseBase
        ..clear()
        ..addAll({for (final e in _base.entries) e.value: e.key});
    } else {
      final map = _byLocale[locale] ?? {};
      map
        ..clear()
        ..addAll(data);
      _byLocale[locale] = map;
    }
  }

  // ------------ runtime API ------------
  void setLocale(String locale) {
    _assertLoaded();
    if (!supportedLocales.contains(locale)) {
      throw ArgumentError(
          'Locale $locale not supported. Supported: $supportedLocales');
    }
    if (_currentLocale == locale) return;
    _currentLocale = locale;
    notifyListeners();
  }

  String get locale => _currentLocale;

  /// Use like: Text(t18n('Welcome home'))
  String call(String rawText) {
    _assertLoaded();
    final key = _addBaseSync(rawText);
    final translated = _byLocale[_currentLocale]?[key];
    return translated ?? _base[key] ?? rawText;
  }

  /// When you know the key already.
  String byKey(String key) {
    _assertLoaded();
    final translated = _byLocale[_currentLocale]?[key];
    return translated ?? _base[key] ?? key;
  }

  /// Add/update translation at runtime (files/auto modes persist to disk).
  Future<void> setTranslation(String locale, String key, String text) async {
    _assertLoaded();
    if (!supportedLocales.contains(locale)) {
      throw ArgumentError('Locale $locale not supported');
    }
    _base.putIfAbsent(key, () => key);
    final map = _byLocale[locale] ?? {};
    map[key] = text;
    _byLocale[locale] = map;

    if (_canWrite) {
      await _persistLocale(locale);
    }
    if (locale == _currentLocale) {
      notifyListeners();
    }
  }

  /// Where JSONs live in files mode.
  Future<File> exportFile(String locale) => _fileFor(locale);

  Map<String, String> baseMap() => Map.unmodifiable(_base);
  Map<String, String> localeMap(String locale) =>
      Map.unmodifiable(_byLocale[locale] ?? const {});

  // ------------ internals ------------
  bool get _canWrite => source == I18nSource.files || source == I18nSource.auto;

  String _addBaseSync(String rawText) {
    final text = rawText.trim();
    if (text.isEmpty) return '';

    final existingKey = _reverseBase[text];
    if (existingKey != null) return existingKey;

    String baseKey = _slugifyToAscii(text);
    if (baseKey.isEmpty) {
      baseKey = 'k_${_fnv1a32(text).toRadixString(16)}'; // non-ASCII fallback
    }

    String key = baseKey;
    var i = 2;
    while (_base.containsKey(key) && _base[key] != text) {
      key = '${baseKey}_$i';
      i++;
    }

    _base[key] = text;
    _reverseBase[text] = key;

    if (_canWrite) {
      _persistBase(); // fire-and-forget
    }
    return key;
  }

  Future<void> _persistBase() async {
    final file = await _fileFor(baseLocale);
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(_base));
  }

  Future<void> _persistLocale(String locale) async {
    final file = await _fileFor(locale);
    final map = _byLocale[locale] ?? {};
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(map));
  }

  // ----- IO helpers -----
  Future<Map<String, String>?> _readFromFiles(String locale) async {
    try {
      final file = await _fileFor(locale);
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      return (json.decode(raw) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>?> _readFromAssets(String locale) async {
    try {
      final path = '$assetsPrefix/i18n_$locale.json';
      final raw = await rootBundle.loadString(path);
      return (json.decode(raw) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return null;
    }
  }

  static Future<File> _fileFor(String locale) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/i18n_$locale.json');
  }

  // ----- key generator -----
  static String _slugifyToAscii(String s) {
    final lower = s.toLowerCase();
    final buf = StringBuffer();
    for (final r in lower.runes) {
      final ch = String.fromCharCode(r);
      if ((r >= 97 && r <= 122) || (r >= 48 && r <= 57)) {
        buf.write(ch); // a-z0-9
      } else if (RegExp(r'[\s\-\./\\]').hasMatch(ch)) {
        buf.write('_'); // common separators -> _
      } else {
        buf.write('_'); // other unicode -> _
      }
    }
    var out = buf.toString();
    out = out.replaceAll(RegExp(r'_+'), '_');
    out = out.replaceAll(RegExp(r'^_+|_+$'), '');
    return out;
  }

  static int _fnv1a32(String s) {
    const p = 0x01000193;
    var h = 0x811C9DC5;
    for (final cu in s.codeUnits) {
      h ^= cu;
      h = (h * p) & 0xFFFFFFFF;
    }
    return h;
  }

  void _assertLoaded() {
    if (!_loaded) {
      throw StateError(
          'I18nCollector not initialized. Call await t18n.init(...) first.');
    }
  }
}

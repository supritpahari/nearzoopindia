import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';

/// Product analytics — mirrors the web's setup (Firebase Analytics
/// initialised guarded, like `firebase.ts`'s `isSupported()` check:
/// environments without it, e.g. widget tests, simply never log).
///
/// Event names are verbs in snake_case (<= 40 chars, GA rules);
/// parameters carry ids and buckets only — never PII (no phone
/// numbers, names, or free text).
class Analytics {
  Analytics._();
  static final Analytics instance = Analytics._();

  bool _ready = false;
  FirebaseAnalytics? _analytics;

  /// Initialises Firebase Analytics when the platform supports it.
  /// Safe to call once from main(); failures are swallowed.
  Future<void> init() async {
    if (_ready) return;
    try {
      _analytics = FirebaseAnalytics.instance;
      await _analytics!.setAnalyticsCollectionEnabled(true);
      _ready = true;
    } catch (_) {
      _analytics = null;
      _ready = false;
    }
  }

  bool get enabled => _ready && _analytics != null;

  static String _sanitize(String value) {
    final String cleaned = value
        .replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.length > 40 ? cleaned.substring(0, 40) : cleaned;
  }

  /// Logs [name] with string/number params (GA limits: 25 params,
  /// keys <= 40 chars). Numbers are passed through as-is.
  Future<void> log(
    String name, [
    Map<String, Object?> params = const {},
  ]) async {
    final FirebaseAnalytics? analytics = _analytics;
    if (!_ready || analytics == null) return;
    try {
      final Map<String, Object> clean = <String, Object>{};
      params.forEach((String key, Object? value) {
        final String k = _sanitize(key);
        if (k.isEmpty) return;
        if (value is num) {
          clean[k] = value;
        } else if (value != null) {
          clean[k] = _sanitize('$value');
        }
      });
      await analytics.logEvent(name: _sanitize(name), parameters: clean);
    } catch (_) {
      // Analytics must never break the app.
    }
  }

  Future<void> screen(String screenName) =>
      log('screen_view', <String, Object?>{'screen_name': screenName});

  Future<void> setUserId(String uid) async {
    try {
      await _analytics?.setUserId(id: uid);
    } catch (_) {}
  }

  Future<void> setUserProperty(String name, String value) async {
    try {
      await _analytics?.setUserProperty(
        name: _sanitize(name),
        value: _sanitize(value),
      );
    } catch (_) {}
  }

  /// Distance bucket for params ("<1km", "1-2km", ...).
  static String distanceBucket(double km) {
    if (km < 0.5) return 'lt_500m';
    if (km < 1) return '500m_1km';
    if (km < 2) return '1_2km';
    if (km < 5) return '2_5km';
    return 'over_5km';
  }
}

/// Fire-and-forget wrapper so call sites never await analytics.
void track(String name, [Map<String, Object?> params = const {}]) {
  unawaited(Analytics.instance.log(name, params));
}

/// Fire-and-forget screen view.
void trackScreen(String screenName) {
  unawaited(Analytics.instance.screen(screenName));
}

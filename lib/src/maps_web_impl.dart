import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<bool>? _pending;
bool _available = false;

/// Loads the Google Maps JavaScript API before the first map is built.
/// The key comes from `--dart-define=GOOGLE_MAPS_API_KEY=...` (CI and
/// local runs pass `--dart-define-from-file=.env`), never hardcoded.
///
/// Returns true only once the script has actually loaded. Returns false
/// (without building any map) when the key is missing, the script fails,
/// or loading times out — callers must show a fallback in that case,
/// because `google_maps_flutter` web accesses `google.maps` eagerly and
/// crashes with “dart.global.google is undefined” otherwise.
/// Concurrent callers share the single in-flight load.
Future<bool> ensureMapsApiLoaded() {
  if (_available) return Future<bool>.value(true);
  final Future<bool>? pending = _pending;
  if (pending != null) return pending;
  final Future<bool> future = _load();
  _pending = future;
  return future;
}

Future<bool> _load() async {
  try {
    const String apiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');
    if (apiKey.isEmpty) return false;

    final Completer<bool> completer = Completer<bool>();
    final web.HTMLScriptElement script =
        web.document.createElement('script') as web.HTMLScriptElement;
    script.src = 'https://maps.googleapis.com/maps/api/js?key=$apiKey&v=weekly';
    script.async = true;
    script.onload = ((web.Event _) {
      if (!completer.isCompleted) completer.complete(true);
    }).toJS;
    script.onerror = ((web.Event _) {
      if (!completer.isCompleted) completer.complete(false);
    }).toJS;
    web.document.head!.appendChild(script);

    _available = await completer.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => false,
    );
    return _available;
  } catch (_) {
    return false;
  } finally {
    // Allow a later mount to retry after a failure.
    if (!_available) _pending = null;
  }
}

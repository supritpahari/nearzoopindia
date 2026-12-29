import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool _loaded = false;

/// Loads the Google Maps JavaScript API before the first map is built.
/// The key comes from `--dart-define=GOOGLE_MAPS_API_KEY=...` (CI and
/// local runs pass `--dart-define-from-file=.env`), never hardcoded.
Future<void> ensureMapsApiLoaded() async {
  if (_loaded) return;
  const String apiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');
  if (apiKey.isEmpty) return;
  _loaded = true;

  final Completer<void> completer = Completer<void>();
  final web.HTMLScriptElement script = web.document.createElement('script') as web.HTMLScriptElement;
  script.src =
      'https://maps.googleapis.com/maps/api/js?key=$apiKey&v=weekly';
  script.async = true;
  script.onload = ((web.Event _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  script.onerror = ((web.Event _) {
    if (!completer.isCompleted) completer.completeError(StateError('maps script failed'));
  }).toJS;
  web.document.head!.appendChild(script);
  await completer.future;
}

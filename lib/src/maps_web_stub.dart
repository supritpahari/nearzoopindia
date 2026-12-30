/// Native builds never call this; the web implementation is selected via
/// conditional import when `dart.library.js_interop` is available.
/// Native maps do not need a JS API load, so this always succeeds.
Future<bool> ensureMapsApiLoaded() async => true;

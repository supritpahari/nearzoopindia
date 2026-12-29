/// Native builds never call this; the web implementation is selected via
/// conditional import when `dart.library.js_interop` is available.
Future<void> ensureMapsApiLoaded() async {}

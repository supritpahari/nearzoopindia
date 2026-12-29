import Flutter
import UIKit
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Google Maps API key (Maps SDK for iOS), never hardcoded: read
    // from the GOOGLE_MAPS_API_KEY environment variable (set from /.env
    // when launching), else the Info.plist value of the same name.
    let mapsKey =
        ProcessInfo.processInfo.environment["GOOGLE_MAPS_API_KEY"]
        ?? Bundle.main.object(forInfoDictionaryKey: "GOOGLE_MAPS_API_KEY") as? String
        ?? ""
    if (!mapsKey.isEmpty) {
        GMSServices.provideAPIKey(mapsKey)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}

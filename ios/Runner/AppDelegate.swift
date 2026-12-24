import Flutter
import UIKit
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
      _ application: UIApplication,
      didFinishLaunchingWithOptions launchOptions:
          [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    GMSServices.provideAPIKey("AIzaSyC6wGtbcnS_-sNl5jtnJTJV-b3Mu5pbXj0")

    GeneratedPluginRegistrant.register(with: self)

    return super.application(
        application,
        didFinishLaunchingWithOptions: launchOptions
    )
  }
}
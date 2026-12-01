import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Push (APNs): the device token goes to Flutter, which registers it with the backend
    let c = FlutterMethodChannel(name: "synetheon/push", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    c.setMethodCallHandler { call, result in
      if call.method == "register" {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
          DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
        }
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    pushChannel = c
  }

  var pushChannel: FlutterMethodChannel?

  override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
    #if DEBUG
    let env = "development"
    #else
    let env = "production"
    #endif
    pushChannel?.invokeMethod("token", arguments: ["token": hex, "env": env, "platform": "ios", "name": UIDevice.current.name])
  }

  override func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    pushChannel?.invokeMethod("error", arguments: error.localizedDescription)
  }
}

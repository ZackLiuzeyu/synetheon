import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // ⌘W closes the window but the app (and the backend with its agents) keeps running;
  // only ⌘Q quits. Clicking the Dock icon brings the window back.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { showMainWindow(nil) }
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    mainFlutterWindow?.isReleasedWhenClosed = false
    addWindowMenuItems()
    super.applicationDidFinishLaunching(notification)
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  // Push (APNs): the device token goes to Flutter, which registers it with the backend.
  // Without the aps-environment entitlement (no push-enabled provisioning profile yet) macOS
  // reports a failure instead, and Settings says what is missing.
  override func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    PushBridge.shared.token(deviceToken)
  }

  override func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    PushBridge.shared.failed(error)
  }

  @objc func showMainWindow(_ sender: Any?) {
    guard let window = mainFlutterWindow else { return }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  /// The Flutter template's menu has no Close item; add ⌘W and a way back to the window.
  private func addWindowMenuItems() {
    guard let windowMenu = NSApp.mainMenu?.items.first(where: { $0.submenu?.title == "Window" })?.submenu else { return }
    let close = NSMenuItem(title: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowMenu.insertItem(close, at: 0)
    let show = NSMenuItem(title: "显示主窗口", action: #selector(showMainWindow(_:)), keyEquivalent: "0")
    show.target = self
    windowMenu.insertItem(show, at: 1)
    windowMenu.insertItem(NSMenuItem.separator(), at: 2)
  }
}

/// The bridge between APNs registration and Flutter (channel "synetheon/push").
final class PushBridge {
  static let shared = PushBridge()
  var channel: FlutterMethodChannel?

  func attach(_ messenger: FlutterBinaryMessenger) {
    let c = FlutterMethodChannel(name: "synetheon/push", binaryMessenger: messenger)
    c.setMethodCallHandler { call, result in
      if call.method == "register" {
        NSApplication.shared.registerForRemoteNotifications()
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    channel = c
  }

  func token(_ data: Data) {
    let hex = data.map { String(format: "%02x", $0) }.joined()
    #if DEBUG
    let env = "development"
    #else
    let env = "production"
    #endif
    channel?.invokeMethod("token", arguments: ["token": hex, "env": env, "platform": "macos", "name": Host.current().localizedName ?? "Mac"])
  }

  func failed(_ error: Error) {
    channel?.invokeMethod("error", arguments: error.localizedDescription)
  }
}

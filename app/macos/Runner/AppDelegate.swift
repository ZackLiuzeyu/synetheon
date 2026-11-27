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

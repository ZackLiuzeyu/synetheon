import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // A three-pane control center needs room: open at 1440×900 (or the screen), never below 760×520
    let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let size = NSSize(width: min(1440, visible.width), height: min(900, visible.height))
    let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
    self.setFrame(NSRect(origin: origin, size: size), display: true)
    self.minSize = NSSize(width: 760, height: 520)
    self.title = Locale.preferredLanguages.first?.hasPrefix("zh") == true ? "智谕" : "Synetheon"
    // The title bar takes the app's paper colour (ink at night) instead of the system white
    self.titlebarAppearsTransparent = true
    self.backgroundColor = NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        ? NSColor(srgbRed: 0x11 / 255.0, green: 0x13 / 255.0, blue: 0x19 / 255.0, alpha: 1)
        : NSColor(srgbRed: 0xF6 / 255.0, green: 0xF1 / 255.0, blue: 0xE7 / 255.0, alpha: 1)
    }
    self.setFrameAutosaveName("synetheon.main")

    RegisterGeneratedPlugins(registry: flutterViewController)

    PushBridge.shared.attach(flutterViewController.engine.binaryMessenger)

    // Typeface choices: only families this Mac can actually draw (downloadable fonts that were
    // never downloaded are not offered)
    let fonts = FlutterMethodChannel(name: "synetheon/fonts", binaryMessenger: flutterViewController.engine.binaryMessenger)
    fonts.setMethodCallHandler { call, result in
      if call.method == "families" {
        result(NSFontManager.shared.availableFontFamilies)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}

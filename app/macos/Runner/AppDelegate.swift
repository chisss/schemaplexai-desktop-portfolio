import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate, NSMenuItemValidation {
  private let defaultWindowSize = NSSize(width: 1440, height: 900)
  private var fallbackWindow: NSWindow?
  private weak var configuredWindow: NSWindow?
  private var settingsChannel: FlutterMethodChannel?
  private var workspaceAvailable = false

  @IBAction func openWorkspaceSettings(_ sender: Any?) {
    settingsChannel?.invokeMethod("openSettings", arguments: nil)
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem.action == #selector(openWorkspaceSettings(_:)) {
      return workspaceAvailable
    }
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.regular)
    showMainWindow()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
      self?.showMainWindow()
    }
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication,
    hasVisibleWindows flag: Bool
  ) -> Bool {
    showMainWindow()
    return true
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  func application(
    _ app: NSApplication,
    shouldRestoreApplicationState coder: NSCoder
  ) -> Bool {
    return false
  }

  func application(
    _ app: NSApplication,
    shouldSaveApplicationState coder: NSCoder
  ) -> Bool {
    return false
  }

  private func showMainWindow() {
    DispatchQueue.main.async { [weak self] in
      let window = self?.mainFlutterWindow ?? NSApp.windows.first ?? self?.createFallbackWindow()
      self?.configureWindow(window)
      NSRunningApplication.current.activate(options: [.activateAllWindows])
    }
  }

  private func configureWindow(_ window: NSWindow?) {
    guard let window else {
      return
    }

    window.title = "SchemaPlexAI Desktop"
    window.isRestorable = false
    window.minSize = NSSize(width: 640, height: 600)
    window.collectionBehavior.insert(.moveToActiveSpace)

    if configuredWindow === window {
      window.makeKeyAndOrderFront(nil)
      return
    }
    configuredWindow = window
    if let flutter = window.contentViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "schemaplex/workspace-menu", binaryMessenger: flutter.engine.binaryMessenger)
      settingsChannel = channel
      channel.setMethodCallHandler { [weak self] call, result in
        guard call.method == "workspaceAvailable", let available = call.arguments as? Bool else {
          result(FlutterMethodNotImplemented)
          return
        }
        self?.workspaceAvailable = available
        result(nil)
      }
      channel.invokeMethod("menuReady", arguments: nil)
    }
    let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame
    if let visibleFrame {
      let width = min(defaultWindowSize.width, visibleFrame.width)
      let height = min(defaultWindowSize.height, visibleFrame.height)
      let frame = NSRect(
        x: visibleFrame.midX - width / 2,
        y: visibleFrame.midY - height / 2,
        width: width,
        height: height)
      window.setFrame(frame, display: true)
    } else {
      window.setContentSize(defaultWindowSize)
      window.center()
    }

    window.makeKeyAndOrderFront(nil)
    window.makeMain()
    window.orderFrontRegardless()
  }

  private func createFallbackWindow() -> NSWindow {
    let flutterViewController = FlutterViewController()
    let window = NSWindow(
      contentRect: NSRect(
        x: 0,
        y: 0,
        width: defaultWindowSize.width,
        height: defaultWindowSize.height),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false)
    window.title = "SchemaPlexAI Desktop"
    window.contentViewController = flutterViewController
    RegisterGeneratedPlugins(registry: flutterViewController)
    fallbackWindow = window
    return window
  }
}

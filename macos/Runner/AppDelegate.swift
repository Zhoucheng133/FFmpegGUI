import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  @IBAction func showFlutterAbout(_ sender: Any?) {
    sendMenuAction("about")
  }

  @IBAction func showFlutterSettings(_ sender: Any?) {
    sendMenuAction("settings")
  }

  private func sendMenuAction(_ method: String) {
    guard let window = mainFlutterWindow,
          let controller = window.contentViewController as? FlutterViewController else {
      NSLog("Cannot handle menu action: Flutter window unavailable")
      return
    }
    window.makeKeyAndOrderFront(nil)
    FlutterMethodChannel(
      name: "ffmpeg_gui/menu",
      binaryMessenger: controller.engine.binaryMessenger
    ).invokeMethod(method, arguments: nil)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

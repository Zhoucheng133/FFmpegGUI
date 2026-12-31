import Cocoa
import FlutterMacOS
import window_manager
import UserNotifications

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.backgroundColor = NSColor.clear
    flutterViewController.backgroundColor = NSColor.clear
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    let notifications = FlutterMethodChannel(
      name: "ffmpeg_gui/notifications", binaryMessenger: flutterViewController.engine.binaryMessenger)
    notifications.setMethodCallHandler { call, result in
      guard call.method == "finished", let summary = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      let center = UNUserNotificationCenter.current()
      center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
        guard granted else { return }
        let content = UNMutableNotificationContent()
        content.title = "FFmpeg GUI"
        content.body = summary
        content.sound = .default
        center.add(UNNotificationRequest(identifier: "queue", content: content, trigger: nil))
      }
      result(nil)
    }

    super.awakeFromNib()
  }

  override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
    super.order(place, relativeTo: otherWin)
    hiddenWindowAtLaunch()
  }
}

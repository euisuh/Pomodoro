import Flutter
import UIKit
import UserNotifications

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "pomodoro/completion", binaryMessenger: controller.binaryMessenger)
      let center = UNUserNotificationCenter.current()
      var scheduleVersion = 0
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "clock":
          var timebase = mach_timebase_info_data_t()
          mach_timebase_info(&timebase)
          let nanos = Double(mach_continuous_time()) * Double(timebase.numer)
            / Double(timebase.denom)
          result(Int64(nanos / 1_000_000))
        case "schedule":
          guard let args = call.arguments as? [String: Any],
                let delay = args["delayMs"] as? NSNumber,
                let body = args["body"] as? String else {
            result(FlutterError(code: "invalid-alert", message: nil, details: nil))
            return
          }
          scheduleVersion += 1
          let version = scheduleVersion
          let started = ProcessInfo.processInfo.systemUptime
          center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
              guard granted, version == scheduleVersion else { return }
              let remaining = delay.doubleValue / 1000
                - (ProcessInfo.processInfo.systemUptime - started)
              guard remaining > 0 else { return }
              let content = UNMutableNotificationContent()
              content.title = "Pomodoro interval complete"
              content.body = body
              content.sound = .default
              let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, remaining), repeats: false)
              center.add(UNNotificationRequest(
                identifier: "pomodoro", content: content, trigger: trigger))
            }
          }
          result(nil)
        case "cancel":
          scheduleVersion += 1
          center.removePendingNotificationRequests(withIdentifiers: ["pomodoro"])
          center.removeDeliveredNotifications(withIdentifiers: ["pomodoro"])
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

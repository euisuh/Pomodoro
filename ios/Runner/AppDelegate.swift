import AudioToolbox
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "pomodoro/completion",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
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
      case "play":
        AudioServicesPlayAlertSound(1005)
        result(true)
      case "cancel":
        scheduleVersion += 1
        center.removePendingNotificationRequests(withIdentifiers: ["pomodoro"])
        if (call.arguments as? Bool) != true {
          center.removeDeliveredNotifications(withIdentifiers: ["pomodoro"])
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

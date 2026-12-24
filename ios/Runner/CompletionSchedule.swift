import Foundation

/// Pure scheduling policy for the completion channel, kept free of
/// UserNotifications so `swift test` can cover it (see ios/CompletionSchedule).
struct CompletionSchedule {
  private(set) var version = 0

  /// Starts a schedule request and returns its token.
  mutating func begin() -> Int {
    version += 1
    return version
  }

  /// Invalidates any in-flight request, e.g. a `cancel` call.
  mutating func invalidate() { version += 1 }

  func isCurrent(_ token: Int) -> Bool { token == version }

  /// Seconds left after time spent waiting on authorization; nil if elapsed.
  static func remaining(delayMs: Double, started: TimeInterval, now: TimeInterval)
    -> TimeInterval?
  {
    let left = delayMs / 1000 - (now - started)
    return left > 0 ? left : nil
  }

  /// `cancel` arguments: true keeps already-delivered notifications.
  static func removesDelivered(_ arguments: Any?) -> Bool {
    (arguments as? Bool) != true
  }
}

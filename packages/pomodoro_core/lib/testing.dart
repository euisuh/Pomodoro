/// Deterministic clocks for [PomodoroController] tests.
///
/// Wire [now] and [elapsed] into the controller with automatic ticks disabled.
/// Pass [uptime] to the controller when simulating native sleep correction.
library;

import 'pomodoro_core.dart';

class FakePomodoroClock {
  FakePomodoroClock({DateTime? initialTime})
      : _wallTime = initialTime ?? DateTime.utc(2000);

  DateTime _wallTime;
  Duration _elapsed = Duration.zero;
  Duration _uptime = Duration.zero;

  DateTime now() => _wallTime;
  Duration elapsed() => _elapsed;
  Duration get uptime => _uptime;

  /// Advances wall time, monotonic elapsed time and boot uptime.
  void advance(Duration duration) {
    sleep(duration);
    _elapsed += duration;
  }

  /// Advances wall time and boot uptime while monotonic time is suspended.
  void sleep(Duration duration) {
    if (duration.isNegative) {
      throw ArgumentError.value(duration, 'duration', 'Must be nonnegative');
    }
    _uptime += duration;
    jumpWallClock(duration);
  }

  /// Adjusts wall time independently of the monotonic and boot clocks.
  void jumpWallClock(Duration offset) {
    _wallTime = _wallTime.add(offset);
  }
}

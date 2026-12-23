import 'package:pomodoro_core/pomodoro_core.dart';
import 'package:pomodoro_core/testing.dart';

const interval = Duration(minutes: 1);
const halfway = Duration(seconds: 30);

PomodoroController timerFor(FakePomodoroClock clock) => PomodoroController(
      now: clock.now,
      elapsed: clock.elapsed,
      automaticTicks: false,
    )..configure([1, 5, 15]);

void measure(
  String scenario,
  PomodoroController timer,
  Duration expected, {
  PomodoroPhase phase = PomodoroPhase.focus,
}) {
  final error = timer.remaining - expected;
  print('$scenario: ${error.inMicroseconds} µs remaining-time error, '
      '${timer.phase.name}');
  if (error != Duration.zero || timer.phase != phase) {
    throw StateError(
        '$scenario: expected $expected remaining in ${phase.name}');
  }
  timer.dispose();
}

void main() {
  final clock = FakePomodoroClock();

  final drift = timerFor(clock)..start();
  clock.advance(halfway);
  clock.jumpWallClock(const Duration(hours: 1));
  drift.tick();
  measure('Independent wall-clock jump', drift, halfway);

  final native = timerFor(clock)
    ..syncPlatformClock(clock.uptime)
    ..start();
  clock.sleep(halfway);
  native
    ..syncPlatformClock(clock.uptime)
    ..tick();
  measure('Native deep sleep', native, halfway);

  final web = timerFor(clock)
    ..start()
    ..markBackground();
  clock.sleep(halfway);
  web
    ..reconcileBackground()
    ..tick();
  measure('Hidden browser tab', web, halfway);

  final original = timerFor(clock)..start();
  final saved = original.toJson();
  original.dispose();
  clock.sleep(interval);
  final restartedClock = FakePomodoroClock(initialTime: clock.now());
  final restarted = timerFor(restartedClock)..restore(saved);
  measure('Process restart after expiry', restarted, const Duration(minutes: 5),
      phase: PomodoroPhase.shortBreak);
}

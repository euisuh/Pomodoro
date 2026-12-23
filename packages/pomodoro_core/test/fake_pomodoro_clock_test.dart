import 'package:pomodoro_core/pomodoro_core.dart';
import 'package:pomodoro_core/testing.dart';
import 'package:test/test.dart';

void main() {
  test('wall jumps and native sleep affect different clocks', () {
    final initialTime = DateTime.utc(2026);
    final clock = FakePomodoroClock(initialTime: initialTime);
    var completions = 0;
    final timer = PomodoroController(
      now: clock.now,
      elapsed: clock.elapsed,
      automaticTicks: false,
      onComplete: () => completions++,
    )..configure([1, 1, 1]);
    addTearDown(timer.dispose);
    timer.syncPlatformClock(clock.uptime);
    timer.start();

    clock.jumpWallClock(const Duration(hours: -1));
    clock.advance(const Duration(seconds: 15));
    clock.sleep(const Duration(seconds: 45));
    expect(clock.now(), initialTime.subtract(const Duration(minutes: 59)));
    expect(clock.elapsed(), const Duration(seconds: 15));
    expect(clock.uptime, const Duration(minutes: 1));
    timer.tick();
    expect(timer.remaining, const Duration(seconds: 45));
    timer.syncPlatformClock(clock.uptime);
    timer.tick();
    timer.tick();
    expect(completions, 1);
    expect(timer.phase, PomodoroPhase.shortBreak);
  });
}

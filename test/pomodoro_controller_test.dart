import 'package:flutter_test/flutter_test.dart';
import 'package:pomodoro/domain/pomodoro_controller.dart';

void main() {
  late DateTime now;
  late int signals;
  late PomodoroController controller;

  setUp(() {
    now = DateTime.utc(2026);
    signals = 0;
    controller = PomodoroController(
      now: () => now,
      onComplete: () => signals++,
    );
  });

  tearDown(() => controller.dispose());

  void finishInterval() {
    controller.start();
    now = now.add(controller.duration);
    controller.tick();
  }

  test('stop before start leaves the initial focus interval ready', () {
    controller.stop();
    expect(controller.isRunning, isFalse);
    expect(controller.remaining, const Duration(minutes: 25));
    expect(controller.completed, 0);
  });

  test('elapsed time completes an interval at the deadline exactly once', () {
    controller.start();
    now = now.add(const Duration(minutes: 25, milliseconds: -1));
    controller.tick();
    expect(controller.remaining, const Duration(milliseconds: 1));
    expect(controller.completed, 0);

    now = now.add(const Duration(milliseconds: 1));
    controller.tick();
    controller.tick();
    expect(controller.completed, 1);
    expect(controller.phase, PomodoroPhase.shortBreak);
    expect(controller.remaining, const Duration(minutes: 5));
    expect(controller.isRunning, isFalse);
    expect(signals, 1);
  });

  test('pause samples the clock and resume retains fractional time', () {
    controller.start();
    now = now.add(const Duration(milliseconds: 4500));
    controller.pause();
    expect(controller.remaining, const Duration(milliseconds: 1495500));

    now = now.add(const Duration(hours: 1));
    controller.start();
    now = now.add(const Duration(milliseconds: 500));
    controller.tick();
    expect(controller.remaining, const Duration(minutes: 24, seconds: 55));
  });

  test('custom durations alternate and round resets after the long break', () {
    controller.configure([2, 1, 3]);
    for (var round = 1; round <= 3; round++) {
      expect(controller.remaining, const Duration(minutes: 2));
      finishInterval();
      expect(controller.round, round);
      expect(controller.phase, PomodoroPhase.shortBreak);
      expect(controller.remaining, const Duration(minutes: 1));
      finishInterval();
    }
    finishInterval();
    expect(controller.round, 4);
    expect(controller.phase, PomodoroPhase.longBreak);
    expect(controller.remaining, const Duration(minutes: 3));
    finishInterval();
    expect(controller.round, 0);
    expect(controller.completed, 4);
    expect(controller.phase, PomodoroPhase.focus);
  });
}

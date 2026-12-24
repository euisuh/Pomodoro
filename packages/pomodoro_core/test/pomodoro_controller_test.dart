import 'dart:math';

import 'package:test/test.dart';
import 'package:pomodoro_core/pomodoro_core.dart';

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

  test('invalid intervals leave the running timer and snapshot intact', () {
    controller.start();
    final original = controller.toJson();
    for (final invalid in <List<int>>[
      [],
      [0, 5, 15],
      [25, -1, 15],
      [25, 5, 100]
    ]) {
      expect(() => controller.configure(invalid), throwsArgumentError);
      expect(controller.toJson(), original);
    }

    (original['minutes'] as List<int>)[0] = 1;
    expect(controller.minutes, [25, 5, 15]);
    expect(controller.isRunning, isTrue);
  });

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
      expect(controller.round, round);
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
    expect(controller.round, 1);
    expect(controller.completed, 4);
    expect(controller.phase, PomodoroPhase.focus);
  });

  test('restore advances an expired running interval exactly once', () {
    controller.start();
    final snapshot = controller.toJson();
    now = now.add(const Duration(minutes: 26));
    final restored = PomodoroController(now: () => now);
    addTearDown(restored.dispose);

    restored.restore(snapshot);
    restored.tick();
    expect(restored.phase, PomodoroPhase.shortBreak);
    expect(restored.completed, 1);
    expect(restored.isRunning, isFalse);
  });

  test('restores paused time including fractional seconds', () {
    controller.start();
    now = now.add(const Duration(milliseconds: 1500));
    controller.pause();
    final snapshot = controller.toJson();
    final restored = PomodoroController(now: () => now);
    addTearDown(restored.dispose);
    now = now.add(const Duration(days: 1));

    restored.restore(snapshot);
    expect(restored.remaining, const Duration(milliseconds: 1498500));
    expect(restored.isRunning, isFalse);
  });

  test('wall clock jumps do not affect a live interval', () {
    var elapsed = Duration.zero;
    final monotonic =
        PomodoroController(now: () => now, elapsed: () => elapsed);
    addTearDown(monotonic.dispose);
    monotonic.start();

    now = now.add(const Duration(hours: 8));
    elapsed = const Duration(minutes: 3);
    monotonic.tick();
    expect(monotonic.remaining, const Duration(minutes: 22));

    now = now.subtract(const Duration(days: 1));
    elapsed = const Duration(minutes: 25);
    monotonic.pause();
    expect(monotonic.phase, PomodoroPhase.shortBreak);
    expect(monotonic.completed, 1);
    expect(monotonic.isRunning, isFalse);
  });

  test('platform clock establishes a baseline and only adds missed time', () {
    var elapsed = Duration.zero;
    final timer = PomodoroController(elapsed: () => elapsed);
    addTearDown(timer.dispose);
    timer.start();

    timer.syncPlatformClock(const Duration(hours: 1));
    expect(timer.timeUntilEnd, const Duration(minutes: 25));

    elapsed = const Duration(minutes: 2);
    timer.syncPlatformClock(const Duration(hours: 1, minutes: 12));
    expect(timer.timeUntilEnd, const Duration(minutes: 13));

    timer.syncPlatformClock(const Duration(hours: 1, minutes: 11));
    expect(timer.timeUntilEnd, const Duration(minutes: 13));
  });

  test('visibility restoration accounts for time missed by the clock once', () {
    var elapsed = Duration.zero;
    final timer = PomodoroController(now: () => now, elapsed: () => elapsed);
    addTearDown(timer.dispose);
    timer.start();
    timer.markBackground();

    now = now.add(const Duration(minutes: 20));
    elapsed = const Duration(minutes: 2);
    timer.reconcileBackground();
    timer.reconcileBackground();
    expect(timer.timeUntilEnd, const Duration(minutes: 5));

    timer.markBackground();
    now = now.subtract(const Duration(hours: 1));
    timer.reconcileBackground();
    expect(timer.timeUntilEnd, const Duration(minutes: 5));
  });

  test('minimum native integer deadline leaves the running session intact', () {
    controller.start();
    final snapshot = controller.toJson();
    controller.restore({
      ...snapshot,
      'endAt': int.parse('-9223372036854775808'),
    });
    expect(controller.toJson(), snapshot);
  }, testOn: 'vm');

  test('restore reports whether the snapshot was accepted', () {
    controller.start();
    final snapshot = controller.toJson();
    expect(controller.restore({...snapshot, 'remainingUs': 0}), isFalse);
    expect(controller.restore(snapshot), isTrue);
  });

  test('invalid break snapshots leave the current session intact', () {
    controller.start();
    final original = controller.toJson();
    for (final (phase, completed) in [
      ('shortBreak', 0),
      ('shortBreak', 4),
      ('longBreak', 0),
      ('longBreak', 3),
    ]) {
      controller.restore({
        ...original,
        'phase': phase,
        'completed': completed,
        'remainingUs': const Duration(minutes: 1).inMicroseconds,
      });
      expect(controller.toJson(), original);
    }
  });

  test('seeded hidden intervals follow elapsed time and positive wall jumps',
      () {
    final random = Random(491);
    var elapsed = Duration.zero;
    final timer = PomodoroController(
      now: () => now,
      elapsed: () => elapsed,
      automaticTicks: false,
      onComplete: () => signals++,
    )..configure([1, 1, 1]);
    addTearDown(timer.dispose);

    var remaining = 60;
    var completed = 0;
    var phase = PomodoroPhase.focus;
    var completions = 0;
    timer.start();
    for (var index = 0; index < 300; index++) {
      timer.markBackground();
      final seconds = random.nextInt(71);
      final wallJump = random.nextInt(61) - 30;
      elapsed += Duration(seconds: seconds);
      now = now.add(Duration(seconds: seconds + wallJump));
      timer.reconcileBackground();
      timer.reconcileBackground();
      timer.tick();
      timer.tick();

      remaining -= seconds + max(0, wallJump);
      if (remaining <= 0) {
        if (phase == PomodoroPhase.focus) {
          completed++;
          phase = completed % 4 == 0
              ? PomodoroPhase.longBreak
              : PomodoroPhase.shortBreak;
        } else {
          phase = PomodoroPhase.focus;
        }
        completions++;
        remaining = 60;
        expect(timer.isRunning, isFalse, reason: 'Step $index');
        timer.start();
      } else {
        expect(timer.isRunning, isTrue, reason: 'Step $index');
      }
      expect(timer.remaining, Duration(seconds: remaining),
          reason: 'Step $index');
      expect(timer.phase, phase, reason: 'Step $index');
      expect(timer.completed, completed, reason: 'Step $index');
      expect(signals, completions, reason: 'Step $index');
    }
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomodoro/domain/pomodoro_controller.dart';
import 'package:pomodoro/domain/timer_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final initialTime = DateTime.utc(2026);
  const minutes = [12, 5, 15];

  String snapshot(DateTime end) => jsonEncode({
        'phase': 'focus',
        'completed': 0,
        'remainingUs': const Duration(minutes: 8).inMicroseconds,
        'endAt': end.millisecondsSinceEpoch,
        'minutes': minutes,
      });

  test('storage failure disables controls until retry restores persistence',
      () async {
    SharedPreferences.setMockInitialValues({});
    var attempts = 0;
    final session = TimerSession(
      now: () => initialTime,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
      preferences: () async {
        if (attempts++ == 0) throw StateError('Storage unavailable');
        return SharedPreferences.getInstance();
      },
    );
    addTearDown(session.dispose);
    await session.load();
    expect(session.storageUnavailable, isTrue);
    expect(session.canControl, isFalse);

    await session.retryStorage();
    expect(session.storageUnavailable, isFalse);
    expect(session.canControl, isTrue);
    session.timer.start();
    await session.flushed;
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('timerSession'), isNotNull);
  });

  test('corrupt settings do not prevent restoring a custom session', () async {
    SharedPreferences.setMockInitialValues({
      'timerMinutes': 123,
      'timerSession': snapshot(initialTime.add(const Duration(minutes: 8))),
    });
    final session = TimerSession(
      now: () => initialTime,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
    );
    addTearDown(session.dispose);
    await session.load();
    expect(session.canControl, isTrue);
    expect(session.timer.minutes, minutes);
    expect(session.timer.remaining, const Duration(minutes: 8));
    expect(session.timer.isRunning, isTrue);
  });

  test('restored, resumed and live completions signal once each', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var now = initialTime;
    SharedPreferences.setMockInitialValues({'timerSession': snapshot(now)});
    final signals = <(String, bool)>[];
    final session = TimerSession(
      now: () => now,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
      alert: (_, __) {},
      signal: (phase, {required restored}) => signals.add((phase, restored)),
    );
    addTearDown(session.dispose);
    await session.load();
    expect(session.timer.phase, PomodoroPhase.shortBreak);
    expect(signals, [('Focus', true)]);

    session.timer.start();
    session.onLifecycle(AppLifecycleState.hidden);
    now = now.add(const Duration(minutes: 5));
    session.onLifecycle(AppLifecycleState.resumed);
    expect(signals, [('Focus', true), ('Break', true)]);

    session.timer.start();
    now = now.add(const Duration(minutes: 12));
    session.timer.tick();
    session.timer.tick();
    expect(signals, [('Focus', true), ('Break', true), ('Focus', false)]);
    await session.flushed;
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('timerSession')!)['phase'], 'shortBreak');
  });

  test('live completion alerts while preset confirmation is pending', () async {
    var now = initialTime;
    SharedPreferences.setMockInitialValues({
      'timerSession': snapshot(now.add(const Duration(minutes: 8))),
    });
    final confirmation = Completer<bool>();
    final prompting = Completer<void>();
    final signals = <(String, bool)>[];
    final alerts = <Duration?>[];
    final session = TimerSession(
      now: () => now,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
      alert: (delay, _) => alerts.add(delay),
      signal: (phase, {required restored}) => signals.add((phase, restored)),
    );
    addTearDown(session.dispose);
    final load = session.load(
      preset: [50, 10, 20],
      confirmPreset: () {
        prompting.complete();
        return confirmation.future;
      },
    );
    await prompting.future;
    expect(session.canControl, isFalse);
    now = now.add(const Duration(minutes: 8));
    session.timer.tick();
    session.timer.tick();
    expect(signals, [('Focus', false)]);
    expect(alerts, [const Duration(minutes: 8), null]);
    confirmation.complete(false);
    await load;
    await session.flushed;
  });

  test('rejected snapshot is removed from storage', () async {
    SharedPreferences.setMockInitialValues({
      'timerSession': jsonEncode({
        ...jsonDecode(snapshot(initialTime)) as Map<String, dynamic>,
        'remainingUs': 0,
        'completionId': 'stale',
      }),
    });
    final session = TimerSession(
      now: () => initialTime,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
      alert: (_, __) {},
      signal: (_, {required restored}) {},
    );
    addTearDown(session.dispose);
    await session.load();
    expect(session.hasSession, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('timerSession'), isFalse);
  });

  test('retry restores an expired snapshot exactly once', () async {
    var now = initialTime;
    SharedPreferences.setMockInitialValues({
      'timerSession': snapshot(now.add(const Duration(minutes: 8))),
    });
    var attempts = 0;
    final signals = <(String, bool)>[];
    final session = TimerSession(
      now: () => now,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
      preferences: () async {
        if (attempts++ == 0) throw StateError('Storage unavailable');
        return SharedPreferences.getInstance();
      },
      alert: (_, __) {},
      signal: (phase, {required restored}) => signals.add((phase, restored)),
    );
    addTearDown(session.dispose);
    await session.load();
    expect(session.storageUnavailable, isTrue);
    now = now.add(const Duration(minutes: 8));
    await session.retryStorage();
    session.timer.tick();
    await session.flushed;
    expect(session.canControl, isTrue);
    expect(session.timer.phase, PomodoroPhase.shortBreak);
    expect(signals, [('Focus', true)]);
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('timerSession')!)['phase'], 'shortBreak');
  });

  test('Android cold expiry hands the original ID to the native fallback',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('pomodoro/completion');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'play' ? false : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    SharedPreferences.setMockInitialValues({
      'timerSession': jsonEncode({
        ...jsonDecode(snapshot(initialTime)) as Map<String, dynamic>,
        'completionId': 'expired-session',
      }),
    });
    final session = TimerSession(
      now: () => initialTime,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
    );
    addTearDown(session.dispose);
    await session.load();
    await session.flushed;
    session.timer.tick();

    expect(session.timer.phase, PomodoroPhase.shortBreak);
    expect(calls.map((call) => call.method), ['cancel', 'play']);
    expect(calls.first.arguments, true);
    expect(calls.last.arguments, 'expired-session');

    session.start();
    await session.flushed;
    final prefs = await SharedPreferences.getInstance();
    final running = jsonDecode(prefs.getString('timerSession')!);
    final scheduled = calls.last;
    expect(scheduled.method, 'schedule');
    expect(running['completionId'], isA<String>());
    expect(running['completionId'], isNot('expired-session'));
    expect(scheduled.arguments['sessionId'], running['completionId']);
  });

  test('iOS live completion calls the native sound channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('pomodoro/completion');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return call.method == 'play' ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var now = initialTime;
    SharedPreferences.setMockInitialValues({});
    final session = TimerSession(
      now: () => now,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Could not persist session'),
    );
    addTearDown(session.dispose);
    await session.load();
    session.start();
    now = now.add(const Duration(minutes: 25));
    session.timer.tick();
    await session.flushed;

    expect(calls, ['schedule', 'cancel', 'play']);
  });
}

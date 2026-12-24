import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomodoro/ui/page/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('stop is safe and focus completes while quotes are pending', (
    tester,
  ) async {
    final quotes = Completer<ByteData?>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (_) => quotes.future);
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(now: () => tester.binding.clock.now())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Stop'));
    await tester.pump();
    expect(find.text('25:00'), findsOneWidget);

    await tester.tap(find.byTooltip('Start'));
    await tester.pump();
    expect(find.byIcon(Icons.pause_circle_outlined), findsOneWidget);
    expect(find.text('FOCUS'), findsOneWidget);

    await tester.pump(const Duration(minutes: 25));
    expect(find.text('05:00'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);

    await tester.tap(find.byTooltip('Start'));
    await tester.pumpWidget(const SizedBox.shrink());
    quotes.complete(ByteData(0));
    await tester.pump(const Duration(minutes: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('restores running and completed sessions across launches', (
    tester,
  ) async {
    const channel = MethodChannel('pomodoro/completion');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var now = DateTime.utc(2026);
    Future<void> launch() async {
      await tester.pumpWidget(MaterialApp(home: HomeScreen(now: () => now)));
      await tester.pumpAndSettle();
    }

    await launch();
    await tester.tap(find.byTooltip('Start'));
    await tester.pump();
    final sessionId = calls.single.arguments['sessionId'];
    expect(sessionId, isA<String>());
    await tester.pumpWidget(const SizedBox.shrink());

    calls.clear();
    now = now.add(const Duration(minutes: 10));
    await launch();
    expect(find.text('15:00'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(calls.single.method, 'schedule');
    expect(calls.single.arguments, {
      'delayMs': 900000,
      'body': 'Break',
      'sessionId': sessionId,
    });

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(minutes: 16));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('05:00'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await launch();
    expect(find.text('05:00'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('preset durations and keyboard controls reach the timer', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(
        now: () => tester.binding.clock.now(),
        preset: Uri.parse('https://example.com/?focus=50&short=10&long=30'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('50:00'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.text('49:59'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('50:00'), findsOneWidget);
  });

  testWidgets('space activates a focused Stop button instead of the timer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(now: () => tester.binding.clock.now())),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('24:59'), findsOneWidget);

    // The icon sits inside the button's own Focus, so this focuses Stop.
    Focus.of(tester.element(find.byIcon(Icons.stop_circle_outlined)))
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('25:00'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);
  });

  testWidgets('space works again after the drawer closes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(now: () => tester.binding.clock.now())),
    );
    await tester.pumpAndSettle();
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    tester.state<ScaffoldState>(find.byType(Scaffold)).closeDrawer();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('24:59'), findsOneWidget);
  });

  testWidgets('status text is a live region for screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(now: () => tester.binding.clock.now())),
    );
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.text('START'));
    expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    handle.dispose();
  });

  for (final session in ['[]', '{']) {
    testWidgets('recovers from corrupt session $session', (tester) async {
      SharedPreferences.setMockInitialValues({'timerSession': session});
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.containsKey('timerSession'), isFalse);
      expect(find.text('25:00'), findsOneWidget);
      await tester.tap(find.byTooltip('Start'));
      await tester.pump();
      expect(find.byTooltip('Pause'), findsOneWidget);
    });
  }

  testWidgets('a preset needs confirmation to replace a running session', (
    tester,
  ) async {
    final now = DateTime.utc(2026);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(now: () => now)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Start'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    final preset = Uri.parse('https://example.com/?focus=50&short=10&long=30');

    Future<void> openPreset() async {
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(now: () => now, preset: preset)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Replace current session?'), findsOneWidget);
    }

    await openPreset();
    await tester.tap(find.text('Keep session'));
    await tester.pumpAndSettle();
    expect(find.text('25:00'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await openPreset();
    await tester.tap(find.text('Apply preset'));
    await tester.pumpAndSettle();
    expect(find.text('50:00'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);
  });

  testWidgets('start schedules a mobile alert and pause and stop cancel it', (
    tester,
  ) async {
    const channel = MethodChannel('pomodoro/completion');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'clock') return 0;
      calls.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(now: () => DateTime.utc(2026))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Start'));
    await tester.pump();
    expect(calls.single.method, 'schedule');
    expect(calls.single.arguments, {
      'delayMs': 1500000,
      'body': 'Break',
      'sessionId': isA<String>(),
    });

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(calls.last.method, 'cancel');
    await tester.tap(find.byTooltip('Start'));
    await tester.pump();
    await tester.tap(find.byTooltip('Stop'));
    await tester.pump();
    expect(calls.map((call) => call.method), [
      'schedule',
      'cancel',
      'schedule',
      'cancel',
    ]);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('settings validate and save durations across launches', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SETTINGS'));
    await tester.pumpAndSettle();
    final focus = find.byType(TextFormField).first;
    await tester.enterText(focus, '0');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter 1 to 99 minutes'), findsOneWidget);

    await tester.enterText(focus, '12');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('12:00'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('12:00'), findsOneWidget);
  });

  testWidgets('settings preserve a running round unless changes are confirmed',
      (tester) async {
    var now = DateTime.utc(2026);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(now: () => now)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Start'));
    now = now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 1));

    Future<void> saveSettings({String? focus}) async {
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SETTINGS'));
      await tester.pumpAndSettle();
      if (focus != null) {
        await tester.enterText(find.byType(TextFormField).first, focus);
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await saveSettings();
    expect(find.text('Replace current session?'), findsNothing);
    expect(find.text('23:00'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsOneWidget);

    await saveSettings(focus: '12');
    await tester.tap(find.text('Keep session'));
    await tester.pumpAndSettle();
    expect(find.text('23:00'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsOneWidget);

    await saveSettings(focus: '12');
    await tester.tap(find.text('Apply preset'));
    await tester.pumpAndSettle();
    expect(find.text('12:00'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);
  });

  testWidgets('foreground Android completion cancels the alarm and plays once',
      (tester) async {
    const channel = MethodChannel('pomodoro/completion');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var now = DateTime.utc(2026);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(now: () => now)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Start'));
    now = now.add(const Duration(minutes: 25));
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['schedule', 'cancel', 'play']);
    expect(find.text('05:00'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  for (final when in ['in the background', 'on resume']) {
    testWidgets('Android requests one fallback when expiry is detected $when', (
      tester,
    ) async {
      const channel = MethodChannel('pomodoro/completion');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var now = DateTime.utc(2026);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(now: () => now)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Start'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      now = now.add(const Duration(minutes: 25));
      if (when == 'in the background') {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(calls, ['schedule']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 2));
      expect(calls, ['schedule', 'cancel', 'play']);
      expect(find.text('05:00'), findsOneWidget);
    }, variant: const TargetPlatformVariant({TargetPlatform.android}));
  }
}

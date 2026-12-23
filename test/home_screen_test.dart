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
    expect(find.text('START'), findsOneWidget);

    await tester.pump(const Duration(minutes: 25));
    expect(find.text('05:00'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);

    await tester.tap(find.byTooltip('Start'));
    await tester.pumpWidget(const SizedBox.shrink());
    quotes.complete(ByteData(0));
    await tester.pump(const Duration(minutes: 5));
    expect(tester.takeException(), isNull);
  });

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
}

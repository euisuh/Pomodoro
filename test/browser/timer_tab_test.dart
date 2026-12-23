@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomodoro/data/timer_tab.dart';
import 'package:pomodoro/ui/page/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

@JS('Object.defineProperty')
external void _defineProperty(
  JSObject object,
  JSString property,
  JSObject descriptor,
);

@JS('Reflect.deleteProperty')
external JSBoolean _deleteProperty(JSObject object, JSString property);

void main() {
  for (final rejected in [false, true]) {
    testWidgets(
      'isolates the timer when locks are ${rejected ? 'rejected' : 'missing'}',
      (tester) async {
        final navigator = web.window.navigator;
        final locks = rejected
            ? {
                'request': ((JSString _, JSObject __, JSFunction ___) =>
                    Future<JSAny?>.error('Web Locks unavailable').toJS).toJS,
              }.jsify()
            : null;
        _defineProperty(
          navigator,
          'locks'.toJS,
          {'configurable': true, 'value': locks}.jsify()! as JSObject,
        );
        addTearDown(() => _deleteProperty(navigator, 'locks'.toJS));

        SharedPreferences.setMockInitialValues({
          'timerMinutes': ['12', '5', '15'],
        });
        await tester.pumpWidget(
          MaterialApp(home: HomeScreen(now: () => tester.binding.clock.now())),
        );
        // Let the rejected Web Locks promise settle outside the fake clock.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(find.text('25:00'), findsOneWidget);
        await tester.tap(find.byTooltip('Start'));
        await tester.pump();
        expect(find.byTooltip('Pause'), findsOneWidget);
        await tester.tap(find.byTooltip('Stop'));
        await tester.pump();
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getStringList('timerMinutes'), ['12', '5', '15']);
        expect(prefs.get('timerSession'), isNull);
      },
    );
  }

  test('second tab observes changes and waits for the owner to flush',
      () async {
    const storageKey = 'flutter.timerSession';
    final iframe = web.HTMLIFrameElement()..src = 'about:blank';
    web.document.body!.append(iframe);
    addTearDown(() => iframe.remove());
    final otherWindow = iframe.contentWindow!;
    final oldSession = otherWindow.localStorage.getItem(storageKey);
    addTearDown(() {
      if (oldSession == null) {
        web.window.localStorage.removeItem(storageKey);
      } else {
        web.window.localStorage.setItem(storageKey, oldSession);
      }
    });

    final firstAcquired = Completer<void>();
    final secondAcquired = Completer<void>();
    final storageChanged = Completer<String?>();
    final flushed = Completer<void>();
    final closeFirst = observeTimerTab(
      onStorageChanged: () {},
      onAcquired: firstAcquired.complete,
      flush: () => flushed.future,
    );
    var firstClosed = false;
    addTearDown(() {
      if (!firstClosed) closeFirst();
      if (!flushed.isCompleted) flushed.complete();
    });
    await firstAcquired.future;
    final closeSecond = observeTimerTab(
      onStorageChanged: () {
        storageChanged.complete(web.window.localStorage.getItem(storageKey));
      },
      onAcquired: secondAcquired.complete,
      flush: () async {},
    );
    addTearDown(closeSecond);

    otherWindow.localStorage.setItem(storageKey, '{"endAt":null}');
    expect(await storageChanged.future, '{"endAt":null}');
    expect(secondAcquired.isCompleted, isFalse);
    closeFirst();
    firstClosed = true;
    final probe = (web.window.navigator.locks.query().toDart);
    await probe;
    expect(secondAcquired.isCompleted, isFalse);
    flushed.complete();
    await secondAcquired.future;
  });

  testWidgets('waiting tab discards its preset and restores on takeover', (
    tester,
  ) async {
    final now = DateTime.utc(2026);
    SharedPreferences.setMockInitialValues({
      'timerMinutes': ['12', '5', '15'],
      'timerSession': jsonEncode({
        'phase': 'focus',
        'completed': 0,
        'remainingUs': const Duration(minutes: 8).inMicroseconds,
        'endAt': now.add(const Duration(minutes: 8)).millisecondsSinceEpoch,
        'minutes': [12, 5, 15],
      }),
    });

    final acquired = Completer<void>();
    final closeOwner = observeTimerTab(
      onStorageChanged: () {},
      onAcquired: acquired.complete,
      flush: () async {},
    );
    var ownerClosed = false;
    addTearDown(() {
      if (!ownerClosed) closeOwner();
    });
    for (var i = 0; i < 300 && !acquired.isCompleted; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    expect(acquired.isCompleted, isTrue);

    final originalUrl = Uri.base;
    addTearDown(() =>
        web.window.history.replaceState(null, '', originalUrl.toString()));
    final preset = originalUrl.replace(queryParameters: {
      ...originalUrl.queryParameters,
      'focus': '50',
      'short': '10',
      'long': '30',
    });
    web.window.history.replaceState(null, '', preset.toString());
    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(now: () => now, preset: preset),
    ));

    Future<void> waitFor(Finder finder) async {
      for (var attempt = 0; attempt < 50; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
        if (finder.evaluate().isNotEmpty) return;
      }
    }

    final waiting = find.text('Timer controls are available in the other tab.');
    await waitFor(waiting);
    expect(waiting, findsOneWidget);
    expect(Uri.base, originalUrl);
    expect(find.text('08:00'), findsOneWidget);
    closeOwner();
    ownerClosed = true;

    final activePause = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton &&
          widget.tooltip == 'Pause' &&
          widget.onPressed != null,
    );
    await waitFor(activePause);
    expect(activePause, findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    expect(find.text('Replace current session?'), findsNothing);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getStringList('timerMinutes'), ['12', '5', '15']);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

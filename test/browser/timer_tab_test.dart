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

void main() {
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
    try {
      await body(tester);
    } catch (e, st) {
      // ignore: avoid_print
      print('DIAG $e\n$st');
      rethrow;
    }
  }, timeout: const Timeout(Duration(seconds: 90)));
}

// ignore_for_file: avoid_print
Future<void> body(WidgetTester tester) async {
  {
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
    await tester.runAsync(() => acquired.future.timeout(
          const Duration(seconds: 20),
          onTimeout: () => throw StateError('owner never acquired lock'),
        ));

    print('STEP owner acquired');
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

    print('STEP pumped');
    final waiting = find.text('Timer controls are available in the other tab.');
    await waitFor(waiting);
    expect(waiting, findsOneWidget);
    expect(Uri.base, originalUrl);
    expect(find.text('08:00'), findsOneWidget);
    print('STEP before close');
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
    print('STEP before prefs');
    final preferences = (await tester.runAsync(SharedPreferences.getInstance))!;
    expect(preferences.getStringList('timerMinutes'), ['12', '5', '15']);
    print('STEP before dispose');
    await tester.pumpWidget(const SizedBox.shrink());
    print('STEP end ${tester.takeException()}');
  }
}

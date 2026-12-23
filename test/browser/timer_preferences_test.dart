@TestOn('browser')
library;

import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomodoro/domain/timer_session.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_web/shared_preferences_web.dart';
import 'package:web/web.dart' as web;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('malformed browser settings recover durations from the session',
      () async {
    SharedPreferencesPlugin.registerWith(null);
    final storage = web.window.localStorage;
    final now = DateTime.utc(2026);
    final values = {
      'flutter.timerMinutes': '[25,5,15]',
      'flutter.timerSession': jsonEncode(jsonEncode({
        'phase': 'focus',
        'completed': 0,
        'remainingUs': const Duration(minutes: 8).inMicroseconds,
        'endAt': now.add(const Duration(minutes: 8)).millisecondsSinceEpoch,
        'minutes': [12, 5, 15],
      })),
    };
    for (final entry in values.entries) {
      final old = storage.getItem(entry.key);
      addTearDown(() {
        if (old == null) {
          storage.removeItem(entry.key);
        } else {
          storage.setItem(entry.key, old);
        }
      });
      storage.setItem(entry.key, entry.value);
    }

    final session = TimerSession(
      now: () => now,
      lifecycle: AppLifecycleState.resumed,
      onChanged: () {},
      onSaveError: () => fail('Unexpected write error'),
      preferences: SharedPreferences.getInstance,
    );
    addTearDown(session.dispose);
    await session.load();
    expect(session.storageUnavailable, isFalse);
    expect(session.timer.minutes, [12, 5, 15]);
    expect(session.timer.isRunning, isTrue);
  });
}

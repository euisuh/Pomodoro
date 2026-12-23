import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

@JS('Notification')
external JSFunction? get _notification;

Future<Duration?> completionClock() async => null;

Future<void> updateCompletionAlert(Duration? delay, String message) async {
  web.document.title = 'Pomodoro';
}

Future<void> requestCompletionPermission() async {
  if (_notification == null) return;
  try {
    if (web.Notification.permission == 'default') {
      await web.Notification.requestPermission().toDart;
    }
  } catch (error) {
    debugPrint('Could not request browser notifications: $error');
  }
}

void signalCompletion(String message, {required bool restored}) {
  web.document.title = 'Done — $message';
  if (restored || _notification == null) return;
  try {
    if (web.Notification.permission == 'granted') {
      web.Notification('Pomodoro', web.NotificationOptions(body: message));
    }
  } catch (error) {
    debugPrint('Could not display browser notification: $error');
  }
}

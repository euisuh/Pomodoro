import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

@JS('navigator.locks')
external web.LockManager? get _locks;

void Function() observeTimerTab({
  required void Function() onStorageChanged,
  required void Function() onAcquired,
  required Future<void> Function() flush,
}) {
  final released = Completer<void>();
  final abort = web.AbortController();
  final storageListener = ((web.StorageEvent event) {
    if (event.key == null ||
        event.key == 'flutter.timerSession' ||
        event.key == 'flutter.timerMinutes') {
      onStorageChanged();
    }
  }).toJS;
  web.window.addEventListener('storage', storageListener);

  final locks = _locks;
  if (locks != null) {
    Future<JSAny?> hold() async {
      if (!released.isCompleted) onAcquired();
      await released.future;
      await flush();
      return null;
    }

    unawaited(locks
        .request('pomodoro-session', web.LockOptions(signal: abort.signal),
            ((web.Lock lock) => hold().toJS).toJS)
        .toDart
        .then<void>((_) {}, onError: (Object error) {
      if (!released.isCompleted) debugPrint('Timer tab lock failed: $error');
    }));
  }

  return () {
    web.window.removeEventListener('storage', storageListener);
    released.complete();
    abort.abort();
  };
}

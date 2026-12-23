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
  void Function()? onWaiting,
  void Function()? onIsolated,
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

  Future<void> acquire() async {
    try {
      final locks = _locks;
      if (locks != null) {
        Future<JSAny?> hold() async {
          if (!released.isCompleted) onAcquired();
          await released.future;
          await flush();
          return null;
        }

        // The Web Locks API rejects `signal` together with `ifAvailable`.
        web.LockOptions options(bool ifAvailable) => ifAvailable
            ? web.LockOptions(ifAvailable: true)
            : web.LockOptions(signal: abort.signal);

        JSPromise<JSAny?> request({required bool ifAvailable}) => locks.request(
              'pomodoro-session',
              options(ifAvailable),
              ((web.Lock? lock) {
                if (lock != null) return hold().toJS;
                if (released.isCompleted) return Future<JSAny?>.value().toJS;
                onWaiting?.call();
                return request(ifAvailable: false);
              }).toJS,
            );

        await request(ifAvailable: onWaiting != null).toDart;
        return;
      }
    } catch (error) {
      if (released.isCompleted) return;
      debugPrint('Timer tab lock failed: $error');
    }
    web.window.removeEventListener('storage', storageListener);
    (onIsolated ?? onAcquired)();
  }

  unawaited(acquire());

  return () {
    web.window.removeEventListener('storage', storageListener);
    released.complete();
    abort.abort();
  };
}

void clearTimerPreset(List<String> keys) {
  final uri = Uri.base;
  final query = Map.of(uri.queryParametersAll);
  if (!keys.any(query.containsKey)) return;
  for (final key in keys) {
    query.remove(key);
  }
  final clean = query.isEmpty
      ? uri.toString().replaceFirst(RegExp(r'\?[^#]*'), '')
      : uri.replace(queryParameters: query).toString();
  web.window.history.replaceState(null, '', clean);
}

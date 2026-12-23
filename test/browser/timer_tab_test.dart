@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomodoro/data/timer_tab.dart';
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
}

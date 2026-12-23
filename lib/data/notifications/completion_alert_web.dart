import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

@JS('Notification')
external JSFunction? get _notification;

@JS('AudioContext')
external JSFunction? get _audioContextConstructor;

web.AudioContext? _audio;

Future<Duration?> completionClock() async => null;

Future<void> updateCompletionAlert(Duration? delay, String message,
    {String? sessionId, bool preserveDelivered = false}) async {
  web.document.title = 'Pomodoro';
}

Future<void> requestCompletionPermission() async {
  // Both APIs need the Start gesture, so do not await audio before permission.
  _unlockAudio();
  if (_notification == null) return;
  try {
    if (web.Notification.permission == 'default') {
      await web.Notification.requestPermission().toDart;
    }
  } catch (error) {
    debugPrint('Could not request browser notifications: $error');
  }
}

Future<void> _unlockAudio() async {
  if (_audioContextConstructor == null) return;
  try {
    final audio = _audio ??= web.AudioContext();
    if (audio.state != 'running') await audio.resume().toDart;
  } catch (error) {
    debugPrint('Could not enable browser audio: $error');
  }
}

void _beep() {
  final audio = _audio;
  if (audio == null || audio.state != 'running') return;
  try {
    final start = audio.currentTime;
    final gain = audio.createGain();
    final tone = audio.createOscillator();
    tone.frequency.value = 660;
    gain.gain.value = 0.15;
    gain.gain.linearRampToValueAtTime(0, start + 0.25);
    tone.connect(gain);
    gain.connect(audio.destination);
    tone.onended = ((web.Event _) {
      tone.disconnect();
      gain.disconnect();
    }).toJS;
    tone.start(start);
    tone.stop(start + 0.25);
  } catch (error) {
    debugPrint('Could not play browser completion sound: $error');
  }
}

void signalCompletion(String message,
    {required bool restored, String? sessionId}) {
  web.document.title = 'Done — $message';
  if (restored) return;
  _beep();
  if (_notification == null) return;
  try {
    if (web.Notification.permission == 'granted') {
      web.Notification('Pomodoro', web.NotificationOptions(body: message));
    }
  } catch (error) {
    debugPrint('Could not display browser notification: $error');
  }
}

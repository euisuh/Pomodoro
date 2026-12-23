import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('pomodoro/completion');

bool get _supported =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

Future<Duration?> completionClock() async {
  if (!_supported) return null;
  try {
    final milliseconds = await _channel.invokeMethod<int>('clock');
    return milliseconds == null ? null : Duration(milliseconds: milliseconds);
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<void> updateCompletionAlert(Duration? delay, String message,
    {String? sessionId, bool preserveDelivered = false}) async {
  if (!_supported) return;
  try {
    await _channel.invokeMethod<void>(
      delay == null ? 'cancel' : 'schedule',
      delay == null
          ? (preserveDelivered ? true : null)
          : {
              'delayMs': delay.inMilliseconds,
              'body': message,
              'sessionId': sessionId
            },
    );
  } on PlatformException catch (error) {
    debugPrint('Could not schedule completion alert: $error');
  } on MissingPluginException {
    // Preview and widget-test environments have no native runner.
  }
}

Future<void> requestCompletionPermission() async {}

Future<void> signalCompletion(String message,
    {required bool restored, String? sessionId}) async {
  if (restored) return;
  if (!_supported) {
    HapticFeedback.vibrate();
    await SystemSound.play(SystemSoundType.alert);
    return;
  }
  try {
    final played = await _channel.invokeMethod<bool>('play', sessionId);
    if (played == true && defaultTargetPlatform == TargetPlatform.android) {
      await HapticFeedback.vibrate();
    }
  } on PlatformException catch (error) {
    debugPrint('Could not play completion sound: $error');
  } on MissingPluginException {
    // Preview and widget-test environments have no native runner.
  }
}

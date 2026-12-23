#!/usr/bin/env bash
set -euo pipefail

# Run on a fresh, disposable emulator.
app=io.github.euisuh.pomodoro
flutter build apk --debug --target integration_test/completion_test.dart
adb install -g build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -W -n "$app/.MainActivity"
pid=$(adb shell pidof "$app" | tr -d '\r')
started=false
for ((i = 0; i < 20; i++)); do
  if adb logcat -d --pid="$pid" -s flutter:I | grep 'Pomodoro emulator interval started'; then
    started=true
    break
  fi
  sleep 1
done
if [[ "$started" != true ]]; then
  echo 'Emulator interval did not start' >&2
  exit 1
fi
adb shell input keyevent KEYCODE_HOME
for ((i = 0; i < 45; i++)); do
  if adb shell cmd notification list | grep -F "|$app|1|"; then
    exit 0
  fi
  sleep 2
done
echo 'Android did not post the background completion notification' >&2
exit 1

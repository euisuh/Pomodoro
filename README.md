# Pomodoro

[![CI](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml)

[Open the web demo](https://euisuh.github.io/Pomodoro/) once GitHub Pages is enabled and the first deployment succeeds.

A Flutter focus timer based on the [POMO UIKIT](https://www.behance.net/gallery/98918603/POMO-UIKIT) design.

![Pomodoro app screenshot](cover.jpg)

## Use the timer

- Start a 25-minute focus interval. Pause preserves the time left. Stop resets the cycle and the session counters.
- After each focus interval, start the suggested 5-minute break. Every fourth focus interval is followed by a 15-minute break. The next interval always waits for Start.
- Open **Settings** in the drawer to save custom intervals of 1–99 minutes on the current device or browser. Saving resets the current cycle and counters.
- The countdown catches up when the app resumes. Completion advances the display and signals through system sound or vibration where supported. Keep the app open for completion feedback, since it does not schedule OS notifications.

## Run and verify

Use Flutter 3.44.7. Android builds also require a JDK (17+) and the Android SDK.

```bash
flutter pub get --enforce-lockfile
flutter run
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build web --base-href /Pomodoro/
flutter build apk --debug
```

## Deploy and release

- In GitHub repository settings, select **Pages → Source → GitHub Actions**. Successful CI runs on `master` deploy the web build. Forks with a different repository name must also update the web base path in the workflow.
- CI uploads a debug APK as a workflow artifact. For a signed Android release, supply `POMODORO_KEYSTORE` (absolute keystore path), `POMODORO_STORE_PASSWORD`, `POMODORO_KEY_ALIAS`, and `POMODORO_KEY_PASSWORD` through your local environment. Run `flutter build apk --release` and attach `build/app/outputs/flutter-apk/app-release.apk` to a tagged release. Release signing uses a dedicated keystore. See the [Flutter Android signing guide](https://docs.flutter.dev/deployment/android#sign-the-app).

## License

[MIT](LICENSE)

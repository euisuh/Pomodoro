# Pomodoro

[![CI](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml)

A Flutter focus timer based on the [POMO UIKIT](https://www.behance.net/gallery/98918603/POMO-UIKIT) design.

![Pomodoro on a phone-sized viewport showing the idle timer and its settings dialog](docs/timer-screens.webp)

## Use the timer

- Start a 25-minute focus interval. Pause preserves the time left. Stop resets the cycle and the session counters.
- After each focus interval, start the suggested 5-minute break. Every fourth focus interval is followed by a 15-minute break. The next interval always waits for Start.
- Open **Settings** in the drawer to save custom intervals of 1–99 minutes on the current device or browser. Saving resets the current cycle and counters.
- The timer restores its current phase, countdown and cycle after reopening. While the app process is alive, elapsed time drives the countdown even if the system clock changes. Reopening after process termination uses the saved deadline and can be affected by clock changes while the app was closed.
- Android and iOS schedule a completion alert when you start a timer. Allow notifications when prompted. Pause and Stop cancel the alert. Android can delay alerts in battery-saving modes, and a force-stop or reboot clears scheduled alerts.
- The browser updates the tab title at completion and can show a notification in supported browsers on HTTPS or localhost. Keep the tab open for alerts. A suspended or closed tab catches up when you return.
- The timer, quotes and bundled Montserrat font work offline after the app loads.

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
- CI uploads a debug APK as a workflow artifact. For a signed Android release locally, supply `POMODORO_KEYSTORE` (absolute keystore path), `POMODORO_STORE_PASSWORD`, `POMODORO_KEY_ALIAS`, and `POMODORO_KEY_PASSWORD` through your local environment. Run `flutter build apk --release`. Release signing uses a dedicated keystore.
- The release workflow builds a signed APK and a web zip when you push a `v*` tag. Configure the repository's `POMODORO_KEYSTORE_BASE64`, `POMODORO_STORE_PASSWORD`, `POMODORO_KEY_ALIAS`, and `POMODORO_KEY_PASSWORD` Actions secrets before pushing a release tag. The first secret holds the base64-encoded dedicated keystore. See the [Flutter Android signing guide](https://docs.flutter.dev/deployment/android#sign-the-app).

## License

[MIT](LICENSE)

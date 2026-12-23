# Pomodoro

[![CI](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml)

A Flutter focus timer based on the [POMO UIKIT](https://www.behance.net/gallery/98918603/POMO-UIKIT) design.

**Try it:** [Pomodoro on GitHub Pages](https://euisuh.github.io/Pomodoro/) once the repository's first Pages deployment completes.

![Pomodoro on a phone-sized viewport showing the idle timer and its settings dialog](docs/timer-screens.webp)

## Use the timer

- Start a 25-minute focus interval. Pause preserves the time left. Stop resets the cycle and the session counters.
- After each focus interval, start the suggested 5-minute break. Every fourth focus interval is followed by a 15-minute break. The next interval always waits for Start.
- Open **Settings** in the drawer to save custom intervals of 1–99 minutes on the current device or browser. Saving resets the current cycle and counters.
- The timer restores its current phase, countdown and cycle after reopening. While the app process is alive, elapsed time drives the countdown even if the system clock changes. Reopening after process termination uses the saved deadline and can be affected by clock changes while the app was closed.
- Android and iOS schedule a completion alert when you start or reopen a running timer. Allow notifications when prompted. Pause and Stop cancel the alert. Android uses exact alarms when permitted and may deliver the fallback alarm late. Reopen the app after a force-stop or reboot to re-arm a running timer.
- The browser updates the tab title at completion and can show a notification on HTTPS or localhost. The first timer tab owns the controls and alerts. Other tabs follow its saved state and take over when it closes. Web controls require browser support for Web Locks. A suspended tab checks its clock when visible again. A forward wall-clock change while hidden can advance the countdown.
- Press **Space** to start or pause, **Esc** to stop, or **?** for shortcuts. In web settings, **Copy link** shares the entered durations. Opening a link with three valid durations applies a different preset and resets the current cycle.
- The timer, quotes and bundled Montserrat font work offline after the app loads.

## Install

- Android and web downloads are published on [GitHub Releases](https://github.com/euisuh/Pomodoro/releases). A debug APK is also available from successful [CI builds](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml).
- On iOS, build from source with Flutter and Xcode. A device install requires signing through Xcode.
- Mobile builds with app ID `io.github.euisuh.pomodoro` install separately from older template-ID builds. Existing local timer settings stay with the earlier installation.

## Run and verify

Use Flutter 3.44.7. Android builds also require a JDK (17+) and the Android SDK.

```bash
flutter pub get --enforce-lockfile
flutter run
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter test --platform chrome test/browser
flutter build web --base-href /Pomodoro/
flutter build apk --debug
flutter build ios --no-codesign --debug
```

## Deploy and release

- In repository settings, select **Pages → Source → GitHub Actions** and set the repository homepage to the Pages URL. Successful CI runs on `master` deploy the web build. Forks with a different repository name must also update the web base path and social preview URL.
- CI uploads a debug APK as a workflow artifact. For a signed Android release locally, supply `POMODORO_KEYSTORE` (absolute keystore path), `POMODORO_STORE_PASSWORD`, `POMODORO_KEY_ALIAS`, and `POMODORO_KEY_PASSWORD` through your local environment. Run `flutter build apk --release`. Release signing uses a dedicated keystore.
- Protect `v*` tags with a repository ruleset that restricts creation, updates and deletion. Tag a commit on `master` with `vMAJOR.MINOR.PATCH`, then run **Release** from `master` and enter that tag. The first release uses `v1.0.0`. The workflow verifies ancestry and builds the artifacts before a separate job publishes them.
- The default release includes a debug APK for sideloading and a web zip. For signed releases, restrict the `release-signing` environment to `master` and configure required reviewers before selecting **signed**. Store the existing signing settings in that environment, including `POMODORO_KEYSTORE_BASE64` for the dedicated keystore. See [GitHub’s environment guide](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) and the [Flutter Android signing guide](https://docs.flutter.dev/deployment/android#sign-the-app).

## License

[MIT](LICENSE)

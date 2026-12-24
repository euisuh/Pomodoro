# Pomodoro

[![CI](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml)

A Flutter focus timer based on the [POMO UIKIT](https://www.behance.net/gallery/98918603/POMO-UIKIT) design.

![Pomodoro on a phone-sized viewport showing the idle timer and its settings dialog](docs/timer-screens.webp)

## How it works

- Start a 25-minute focus interval, then start the suggested 5-minute break. Every fourth focus interval earns a 15-minute break.
- Pause to keep the time left. Stop resets the cycle. **Settings** in the drawer saves custom intervals of 1–99 minutes. Saving unchanged values keeps the current countdown. Changing durations during a session asks before resetting it.
- Press **Space** to start or pause, **Esc** to stop, or **?** for shortcuts.
- In web settings, use **Copy link** to share durations. The tab that owns the timer reads the preset once and asks before replacing a session in progress. Waiting tabs discard incoming presets.

<details>
<summary>Platform notes</summary>

- The timer restores the phase, countdown and cycle after reopening. Elapsed time drives the countdown while the process is alive. After process termination, restore uses a saved wall-clock deadline.
- If timer storage fails to open, controls stay disabled until you retry successfully.
- Android and iOS can schedule completion alerts if notifications are allowed. Pause and Stop cancel alerts. Both platforms play a sound when an interval ends in the foreground. Android records which interval posted a background notification, so reopening after process death plays fallback audio only for an undelivered interval. Android uses exact alarms when permitted and may deliver fallback alerts late. A reboot re-arms a running interval (or posts the alert at once if it already ended) through a boot receiver. A force-stop cancels the alarm and Android sends no boot event, so reopen the app after one.
- On the web, one tab owns controls and alerts through Web Locks. Other tabs follow saved state and can take over when the owner closes. When Web Locks are unavailable, each tab runs independently in memory until the page reloads. The browser updates the tab title, plays a short beep after Start has enabled browser audio, and can show a notification on HTTPS or localhost in desktop browsers (Android Chrome blocks page-level notifications, so mobile web gets only the title change and beep). The Start control is the only browser permission prompt trigger. Hidden-tab throttling may delay completion checks by about a minute. A suspended tab checks its clock when visible again, and a forward wall-clock change while hidden can advance the countdown.
- The timer, quotes and bundled Montserrat font work offline after the app loads.

</details>

## Install

- Build Android or web locally using the commands below. Successful [CI runs](https://github.com/euisuh/Pomodoro/actions/workflows/ci.yml) include a debug APK artifact.
- On iOS, build from source with Flutter and Xcode. A device install requires signing through Xcode.
- Mobile builds with app ID `io.github.euisuh.pomodoro` install separately from older template-ID builds. Existing local timer settings stay with the earlier installation.

## Run and verify

Use Flutter 3.44.7. Android builds also require a JDK (17+) and the Android SDK.

```bash
flutter pub get --enforce-lockfile
flutter run
dart format --output=none --set-exit-if-changed .
bash .github/scripts/check-android-version-test.sh
flutter analyze
flutter test
flutter test --platform chrome test/browser
(cd packages/pomodoro_core && dart pub get --enforce-lockfile && dart test)
flutter build web --base-href /Pomodoro/ --no-web-resources-cdn
flutter build apk --debug
(cd android && ./gradlew testDebugUnitTest)
flutter build ios --no-codesign --debug
```

CI also runs the one-minute Android background notification test. To run it
locally, connect a fresh, disposable Android emulator with API 33 or later and
run `bash .github/scripts/test-android-completion.sh`. It installs a test APK
under the app ID and checks Android’s active notification list.

## Deploy and release

- In repository settings, select **Pages → Source → GitHub Actions** then set the Actions repository variable `PAGES_ENABLED` to `true` and the repository homepage to the Pages URL. Successful CI runs on `master` deploy the web build. Forks with a different repository name must also update the web base path and social preview URL.
- CI uploads debug APKs for testing. A release build produces an unsigned APK. Use the same dedicated signing key across public Android releases so users can install upgrades in place.
- Protect `v*` tags with a repository ruleset that restricts creation, updates and deletion. Tag a commit on `master` with `vMAJOR.MINOR.PATCH` and dispatch **Release** from `master` with that tag. The tag must match `version: MAJOR.MINOR.PATCH+CODE` in the tagged pubspec. Increase `CODE` above every published Android release. The version check rejects unreadable APK release tags except for the `legacy` tag with its unversioned `0.9.0` manifest. The first release uses `v1.0.0`.
- Restrict the `release-signing` environment to `master` and configure required reviewers. Set the environment secrets `POMODORO_KEYSTORE_BASE64`, `POMODORO_STORE_PASSWORD`, `POMODORO_KEY_ALIAS` and `POMODORO_KEY_PASSWORD`. Set the environment variable `POMODORO_CERT_SHA256` to the expected signing certificate's 64 hexadecimal digits without separators. The workflow runs Flutter tests on the tagged commit, builds unsigned, signs and verifies in a separate job, then publishes the verified APK and the web zip. [Android APK signing guide](https://developer.android.com/tools/apksigner)

## Reuse the timer controller

The app uses [Pomodoro Core](packages/pomodoro_core), a standalone Dart package
with injectable clocks, optional host-driven ticks, sleep correction and session
snapshots. See the package README for deterministic simulation and pub.dev
release validation and a reproducible timer reliability benchmark.

## License

[MIT](LICENSE)

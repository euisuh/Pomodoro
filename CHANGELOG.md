# Changelog

## Unreleased

- Re-arm the Android completion alarm after a reboot.
- Model web tab ownership as one `TabRole` instead of separate flags.
- Move iOS completion scheduling into a pure type with `swift test` coverage in CI.
- Read preset links once and preserve the current session on tab takeover.
- Confirm before applying a preset that would replace a session in progress.
- Extract the reusable Pomodoro Core package.
- Sign Android releases in a separate job and verify the certificate before publishing.

## 1.0.0

- Restore running sessions and re-arm mobile alerts after reopening. Android uses exact alarms when available.
- Keep browser tabs in sync, give one tab control of the timer, and account for sleep when the tab becomes visible.
- Share interval presets by URL and use keyboard controls to start, pause and stop.
- Build iOS in CI and prepare Android and web release downloads.

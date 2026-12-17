# Pomodoro

> Early project (2023): a small Flutter app I built while learning Flutter UI and routing. Kept for reference; not maintained.

A small Flutter Pomodoro timer. I built it to practice Flutter UI, routing and
asynchronous code. The visual design follows the
[POMO UIKIT](https://www.behance.net/gallery/98918603/POMO-UIKIT) concept.

![cover](cover.jpg)

## What it does

- 25-minute countdown with a progress bar and start, pause and stop controls
- Counts completed pomodoros in the session
- Shows a random work-motivation quote (bundled in `assets/workHardQuote.json`)
- Onboarding screens, opened from the drawer (`go_router`)

## Not implemented

The drawer lists Settings and Stats, but those entries do nothing yet. The
interval is fixed at 25 minutes; there is no break timer or custom duration.

## Run

Requires the Flutter SDK (tested with Flutter 3.44, Dart 3.12).

```bash
flutter pub get
flutter run
```

## Test

```bash
flutter analyze
flutter test
```

`flutter analyze` reports two file-naming lints (`apiService.dart`,
`ProgressFraction.dart`). The test checks that the bundled quotes load.

## Stack

Flutter, Dart, `go_router`, `google_fonts`, `animated_text_kit`,
`introduction_screen`.

## License

MIT, see [LICENSE](LICENSE).

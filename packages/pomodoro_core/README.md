# Pomodoro Core

Pure Dart controller for focus and break intervals. The Pomodoro app uses this
package for countdowns, sleep correction, and session restore.

Use a path dependency on `packages/pomodoro_core` from a Dart or Flutter app.

Run `dart pub get --enforce-lockfile`, `dart test`, and
`dart run example/pomodoro_core_example.dart` from this directory.

```dart
import 'package:pomodoro_core/pomodoro_core.dart';

final timer = PomodoroController();
timer.configure([25, 5, 15]);
timer.start();
// Use addListener to observe countdown updates. Call dispose when done.
```

Persist `toJson()` on session changes. On startup, configure the same durations
before calling `restore()`. The controller stores a wall-clock deadline for
restore and uses monotonic elapsed time while running. Inject `now` and `elapsed`
for deterministic tests. To account for deep sleep, pass boot uptime to
`syncPlatformClock()` initially and on resume, then call `tick()`. The host app
owns platform clock integration, storage and notifications.

For host-managed ticks and deterministic simulations, pass
`automaticTicks: false` and call `tick()` after advancing the injected clocks.
Use `markBackground()` when hiding a browser tab and
`reconcileBackground()` before ticking on return. Positive wall-clock jumps
while hidden count as missed time because the browser cannot distinguish them
from time spent asleep.

For tests, import `package:pomodoro_core/testing.dart`:

```dart
final clock = FakePomodoroClock();
final timer = PomodoroController(
  now: clock.now,
  elapsed: clock.elapsed,
  automaticTicks: false,
);
timer.syncPlatformClock(clock.uptime);
timer.start();
clock.sleep(const Duration(minutes: 25));
timer.syncPlatformClock(clock.uptime);
timer.tick();
assert(timer.phase == PomodoroPhase.shortBreak);
timer.dispose();
```

Use `advance()` for normal elapsed time and `jumpWallClock()` for an independent
wall-clock adjustment. Call `markBackground()` and `reconcileBackground()`
around `sleep()` to simulate browser suspension.

From this directory, run `dart pub publish --dry-run` to validate the package
before publishing a release to pub.dev.

## Timer reliability benchmark

Run `dart run benchmark/reliability.dart` from this directory. It reports
remaining-time error for four deterministic scenarios and exits with an error
if a countdown or phase differs from the expected result.

- A wall-clock jump while running leaves the monotonic countdown unchanged.
- During native deep sleep, Android’s `elapsedRealtime` and iOS’s
  `mach_continuous_time` advance. The host supplies boot uptime so the controller
  can account for time the local monotonic source missed.
- A hidden tab compares wall time with monotonic elapsed time when it returns.
- After process death, a fresh controller reconstructs the interval from the
  saved wall-clock deadline and advances the phase if the deadline passed.

The benchmark simulates the clocks and can also be compiled with
`dart compile js benchmark/reliability.dart -o /tmp/pomodoro-reliability.js`
and run with `node /tmp/pomodoro-reliability.js`. Physical wake-up and
notification timing depend on the host OS.

`restore()` returns `false` and leaves state untouched when a snapshot is
invalid for the current intervals; discard the stored copy in that case.

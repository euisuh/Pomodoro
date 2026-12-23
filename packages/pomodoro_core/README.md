# Pomodoro Core

Flutter controller for focus and break intervals. The Pomodoro app uses this
package for countdowns, sleep correction, and session restore.

Use the local package through a path dependency on `packages/pomodoro_core`.

```dart
import 'package:pomodoro_core/pomodoro_core.dart';

final timer = PomodoroController();
timer.configure([25, 5, 15]);
timer.start();
// Rebuild from timer notifications and call timer.dispose() when done.
```

Persist `toJson()` on session changes. On startup, configure the same durations
before calling `restore()`. The controller stores a wall-clock deadline for
restore and uses monotonic elapsed time while running. Inject `now` and `elapsed`
for deterministic tests. To account for deep sleep, pass boot uptime to
`syncPlatformClock()` initially and on resume, then call `tick()`. The host app
owns platform clock integration, storage and notifications.

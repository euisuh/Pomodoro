# 0.2.0

- **Breaking:** `restore` returns `bool`; `false` means the snapshot was rejected and state is unchanged.

# 0.1.0

- Run the sleep-aware timer engine with the Dart SDK.
- Restore deadline snapshots and validate all three interval lengths.
- Support host-driven ticks for deterministic simulations.
- Reject snapshots with impossible break and round combinations.
- Add `FakePomodoroClock` for testing normal ticks, sleep, and wall-clock jumps.

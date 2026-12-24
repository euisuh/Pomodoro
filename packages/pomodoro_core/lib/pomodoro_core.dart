import 'dart:async';

enum PomodoroPhase { focus, shortBreak, longBreak }

class PomodoroController {
  /// Set [automaticTicks] to false when the host calls [tick] itself.
  PomodoroController({
    DateTime Function()? now,
    Duration Function()? elapsed,
    bool automaticTicks = true,
    this.onComplete,
    this.onSessionChanged,
  })  : _now = now ?? DateTime.now,
        _automaticTicks = automaticTicks,
        _monotonicSource = elapsed ??
            (now == null
                ? null
                : () => Duration(microseconds: now().microsecondsSinceEpoch));

  static const roundsPerCycle = 4;

  final DateTime Function() _now;
  final Duration Function()? _monotonicSource;
  final bool _automaticTicks;
  final _stopwatch = Stopwatch()..start();
  Duration? _platformClockOffset;
  Duration _sleepCorrection = Duration.zero;
  Duration? _backgroundClockOffset;
  final void Function()? onComplete;
  final void Function()? onSessionChanged;
  final _listeners = <void Function()>{};
  Timer? _timer;
  Duration? _deadline;
  Duration _remaining = const Duration(minutes: 25);
  List<int> _minutes = [25, 5, 15];
  PomodoroPhase _phase = PomodoroPhase.focus;
  int _completed = 0;

  Duration get remaining => _remaining;
  Duration get timeUntilEnd =>
      _deadline == null ? _remaining : _deadline! - _elapsed();
  Duration get duration => Duration(minutes: _minutes[_phase.index]);
  List<int> get minutes => List.unmodifiable(_minutes);
  PomodoroPhase get phase => _phase;
  int get completed => _completed;
  int get round => switch (phase) {
        PomodoroPhase.focus => completed % roundsPerCycle + 1,
        PomodoroPhase.shortBreak => completed % roundsPerCycle,
        PomodoroPhase.longBreak => roundsPerCycle,
      };
  bool get isRunning => _deadline != null;

  Map<String, Object?> toJson() => {
        'phase': _phase.name,
        'completed': _completed,
        'remainingUs': _remaining.inMicroseconds,
        'endAt':
            isRunning ? _now().add(timeUntilEnd).millisecondsSinceEpoch : null,
        'minutes': List.of(_minutes),
      };

  /// Restores a saved snapshot. Returns `false`, leaving state untouched, when
  /// the snapshot is invalid for the current intervals.
  bool restore(Map<String, dynamic> session) {
    final phase = PomodoroPhase.values.asNameMap()[session['phase']];
    final completed = session['completed'];
    final remaining = session['remainingUs'];
    final endAt = session['endAt'];
    final minutes = session['minutes'];
    if (phase == null ||
        completed is! int ||
        completed < 0 ||
        remaining is! int ||
        remaining <= 0 ||
        (minutes is! List<Object?> ||
            minutes.length != _minutes.length ||
            !_minutes
                .asMap()
                .entries
                .every((entry) => minutes[entry.key] == entry.value)) ||
        (endAt != null &&
            (endAt is! int ||
                endAt < -8640000000000000 ||
                endAt > 8640000000000000))) {
      return false;
    }
    final roundInCycle = completed % roundsPerCycle;
    if ((phase == PomodoroPhase.shortBreak && roundInCycle == 0) ||
        (phase == PomodoroPhase.longBreak &&
            (completed == 0 || roundInCycle != 0))) {
      return false;
    }
    final fullInterval = Duration(minutes: _minutes[phase.index]);
    if (remaining > fullInterval.inMicroseconds) return false;

    _cancel();
    _phase = phase;
    _completed = completed;
    _remaining = Duration(microseconds: remaining);
    if (endAt is int) {
      final savedRemaining =
          DateTime.fromMillisecondsSinceEpoch(endAt).difference(_now());
      _run(savedRemaining > _remaining ? _remaining : savedRemaining);
      tick();
    } else {
      _notifyListeners();
    }
    return true;
  }

  void configure(List<int> minutes) {
    if (minutes.length != PomodoroPhase.values.length ||
        minutes.any((value) => value < 1 || value > 99)) {
      throw ArgumentError.value(
          minutes, 'minutes', 'Expected three intervals of 1–99 minutes');
    }
    _minutes = List.of(minutes);
    stop();
  }

  void start() {
    if (isRunning) return;
    _run(_remaining);
    _sessionChanged();
  }

  // The native boot clock includes time spent in deep sleep.
  void syncPlatformClock(Duration uptime) {
    final offset = uptime - _monotonic();
    _platformClockOffset ??= offset;
    final correction = offset - _platformClockOffset!;
    if (correction > _sleepCorrection) _sleepCorrection = correction;
  }

  void markBackground() {
    _backgroundClockOffset = _wallClockOffset();
  }

  void reconcileBackground() {
    final offset = _backgroundClockOffset;
    _backgroundClockOffset = null;
    if (offset == null || !isRunning) return;
    final missed = _wallClockOffset() - offset;
    if (missed > Duration.zero) _sleepCorrection += missed;
  }

  Duration _wallClockOffset() =>
      Duration(microseconds: _now().microsecondsSinceEpoch) - _monotonic();

  Duration _monotonic() => _monotonicSource?.call() ?? _stopwatch.elapsed;

  Duration _elapsed() => _monotonic() + _sleepCorrection;

  void _run(Duration remaining) {
    _deadline = _elapsed() + remaining;
    if (_automaticTicks) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    }
  }

  void tick() {
    if (!isRunning) return;
    final remaining = timeUntilEnd;
    if (remaining <= Duration.zero) {
      _cancel();
      if (_phase == PomodoroPhase.focus) {
        _completed++;
        _phase = _completed % roundsPerCycle == 0
            ? PomodoroPhase.longBreak
            : PomodoroPhase.shortBreak;
      } else {
        _phase = PomodoroPhase.focus;
      }
      _remaining = duration;
      onComplete?.call();
      _sessionChanged();
      return;
    }
    _remaining = remaining;
    _notifyListeners();
  }

  void pause() {
    tick();
    if (!isRunning) return;
    _cancel();
    _sessionChanged();
  }

  void stop() {
    _cancel();
    _completed = 0;
    _phase = PomodoroPhase.focus;
    _remaining = duration;
    _sessionChanged();
  }

  void _sessionChanged() {
    onSessionChanged?.call();
    _notifyListeners();
  }

  void _cancel() {
    _backgroundClockOffset = null;
    _timer?.cancel();
    _timer = null;
    _deadline = null;
  }

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notifyListeners() {
    for (final listener in _listeners.toList()) {
      if (_listeners.contains(listener)) listener();
    }
  }

  void dispose() {
    _cancel();
    _listeners.clear();
  }
}

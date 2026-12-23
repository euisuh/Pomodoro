import 'dart:async';

import 'package:flutter/foundation.dart';

enum PomodoroPhase { focus, shortBreak, longBreak }

class PomodoroController extends ChangeNotifier {
  PomodoroController({DateTime Function()? now, this.onComplete})
      : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final VoidCallback? onComplete;
  Timer? _timer;
  DateTime? _endAt;
  Duration _remaining = const Duration(minutes: 25);
  List<int> _minutes = [25, 5, 15];
  PomodoroPhase _phase = PomodoroPhase.focus;
  int _completed = 0;

  Duration get remaining => _remaining;
  Duration get duration => Duration(minutes: _minutes[_phase.index]);
  List<int> get minutes => List.unmodifiable(_minutes);
  PomodoroPhase get phase => _phase;
  int get completed => _completed;
  int get round => phase == PomodoroPhase.longBreak ? 4 : completed % 4;
  bool get isRunning => _endAt != null;

  void configure(List<int> minutes) {
    _minutes = List.of(minutes);
    stop();
  }

  void start() {
    if (isRunning) return;
    _endAt = _now().add(_remaining);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    notifyListeners();
  }

  void tick() {
    final endAt = _endAt;
    if (endAt == null) return;
    final remaining = endAt.difference(_now());
    if (remaining <= Duration.zero) {
      _cancel();
      if (_phase == PomodoroPhase.focus) {
        _completed++;
        _phase = _completed % 4 == 0
            ? PomodoroPhase.longBreak
            : PomodoroPhase.shortBreak;
      } else {
        _phase = PomodoroPhase.focus;
      }
      _remaining = duration;
      onComplete?.call();
    } else {
      _remaining = remaining > duration ? duration : remaining;
    }
    notifyListeners();
  }

  void pause() {
    tick();
    if (!isRunning) return;
    _cancel();
    notifyListeners();
  }

  void stop() {
    _cancel();
    _completed = 0;
    _phase = PomodoroPhase.focus;
    _remaining = duration;
    notifyListeners();
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    _endAt = null;
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }
}

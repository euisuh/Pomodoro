import 'package:pomodoro_core/pomodoro_core.dart';

void main() {
  var now = DateTime.utc(2026);
  final timer = PomodoroController(now: () => now, automaticTicks: false)
    ..configure([25, 5, 15]);
  timer.start();

  now = now.add(const Duration(minutes: 25));
  timer.tick();
  print('Next interval: ${timer.phase.name} (${timer.duration.inMinutes} min)');
  timer.dispose();
}

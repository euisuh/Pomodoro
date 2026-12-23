import 'package:flutter/widgets.dart';
import 'package:pomodoro/domain/timer_session.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  await binding.endOfFrame;
  final session = TimerSession(
    lifecycle: binding.lifecycleState,
    onChanged: () {},
    onSaveError: () => throw StateError('Could not persist emulator session'),
  );
  AppLifecycleListener(onStateChange: session.onLifecycle);
  await session.load();
  await session.applyPreset([1, 5, 15]);
  if (!session.canControl) throw StateError('Emulator timer could not load');
  session.start();
  await session.flushed;
  debugPrint('Pomodoro emulator interval started');
}

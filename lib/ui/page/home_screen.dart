import 'dart:math';

import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pomodoro/data/provider/api_service.dart';
import 'package:pomodoro/domain/pomodoro_controller.dart';
import 'package:pomodoro/ui/widgets/progress_fraction.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.now});

  final DateTime Function()? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _settingsKey = 'timerMinutes';
  static const _phaseLabels = ['Focus', 'Short break', 'Long break'];

  late final PomodoroController _timer;
  Widget? _quoteAnimation;
  bool _settingsReady = false;

  Future<void> _loadQuotes() async {
    try {
      final quotes = await ApiService.getWorkHardQuote();
      if (!mounted || quotes.isEmpty) return;
      setState(() {
        _quoteAnimation = AnimatedTextKit(
          pause: const Duration(seconds: 5),
          animatedTexts: [
            for (final quote in quotes)
              TypewriterAnimatedText(
                quote.quote,
                textAlign: TextAlign.center,
                textStyle: TextStyle(color: Theme.of(context).disabledColor),
                speed: const Duration(milliseconds: 30),
              ),
          ],
          repeatForever: true,
        );
      });
    } catch (error) {
      debugPrint('Could not load work quotes: $error');
    }
  }

  Future<void> _loadSettings() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final minutes = preferences
          .getStringList(_settingsKey)
          ?.map((value) => int.tryParse(value) ?? 0)
          .toList();
      if (mounted &&
          minutes != null &&
          minutes.length == 3 &&
          minutes.every((value) => value >= 1 && value <= 99)) {
        _timer.configure(minutes);
      }
    } catch (error) {
      debugPrint('Could not load timer settings: $error');
    } finally {
      if (mounted) setState(() => _settingsReady = true);
    }
  }

  Future<void> _editSettings() async {
    Navigator.of(context).pop();
    final minutes = _timer.minutes.toList();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _TimerSettings(minutes: minutes),
    );
    if (!mounted || saved != true) return;

    try {
      final preferences = await SharedPreferences.getInstance();
      final written = await preferences.setStringList(
        _settingsKey,
        minutes.map((value) => '$value').toList(),
      );
      if (!written) throw StateError('Timer settings write failed');
      if (mounted) _timer.configure(minutes);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save timer settings.')),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _timer = PomodoroController(
      now: widget.now,
      onComplete: () {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.vibrate();
      },
    )..addListener(_refresh);
    WidgetsBinding.instance.addObserver(this);
    _loadQuotes();
    _loadSettings();
  }

  void _refresh() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _timer.tick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isActive = _timer.isRunning;
    final seconds =
        (_timer.remaining.inMicroseconds / Duration.microsecondsPerSecond)
            .ceil();
    final minutesText = (seconds ~/ 60).toString().padLeft(2, '0');
    final secondsText = (seconds % 60).toString().padLeft(2, '0');
    final phaseLabel = _phaseLabels[_timer.phase.index];
    final status = !isActive && _timer.remaining < _timer.duration
        ? 'PAUSED'
        : _timer.phase == PomodoroPhase.focus
            ? 'START'
            : phaseLabel;
    return Scaffold(
      drawer: Drawer(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 2,
        width: min(MediaQuery.of(context).size.width * 0.75, 250),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadiusDirectional.horizontal(
            end: Radius.circular(50),
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 100, horizontal: 20),
          children: [
            ListTile(
              title: Text(
                'SETTINGS',
                style: TextStyle(
                  color: Theme.of(context).disabledColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: _settingsReady ? _editSettings : null,
            ),
            const SizedBox(height: 10),
            ListTile(
              title: Text(
                'STATS',
                style: TextStyle(
                  color: Theme.of(context).disabledColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: () {},
            ),
            const SizedBox(height: 10),
            ListTile(
              title: Text(
                'ONBOARDING',
                style: TextStyle(
                  color: Theme.of(context).disabledColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: () {
                context.go('/onboarding');
              },
            ),
            const SizedBox(height: 10),
            ListTile(
              title: Text(
                'CONTACT US',
                style: TextStyle(
                  color: Theme.of(context).disabledColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: () {},
            ),
          ],
        ),
      ),
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: const Color(0x00ffffff),
        elevation: 0,
        title: Text(
          _timer.phase == PomodoroPhase.focus ? 'POMODORO' : phaseLabel,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
      ),
      backgroundColor: isActive
          ? Theme.of(context).primaryColor
          : Theme.of(context).disabledColor,
      body: Column(
        children: [
          Flexible(
            flex: 1,
            child: Container(
              alignment: Alignment.bottomCenter,
              child: Text(
                '$minutesText:$secondsText',
                style: TextStyle(
                  color: Theme.of(context).cardColor,
                  fontSize: 75,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          Flexible(
            flex: 4,
            child: Stack(
              children: [
                Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 50,
                        vertical: 5,
                      ),
                      width: MediaQuery.of(context).size.width,
                      child: LinearProgressIndicator(
                        value: _timer.remaining.inMilliseconds /
                            _timer.duration.inMilliseconds,
                        backgroundColor: Theme.of(
                          context,
                        ).scaffoldBackgroundColor,
                        color: isActive
                            ? Theme.of(context).disabledColor
                            : Theme.of(context).primaryColor,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 50),
                      child: Center(
                        child: (isActive && _timer.phase == PomodoroPhase.focus
                                ? _quoteAnimation
                                : null) ??
                            Text(
                              status,
                              style: TextStyle(
                                color: isActive
                                    ? Theme.of(context).disabledColor
                                    : Theme.of(context).primaryColor,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                      ),
                    ),
                  ],
                ),
                Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        iconSize: 120,
                        color: Theme.of(context).cardColor,
                        tooltip: isActive ? 'Pause' : 'Start',
                        onPressed: !_settingsReady
                            ? null
                            : isActive
                                ? _timer.pause
                                : _timer.start,
                        icon: Icon(
                          isActive
                              ? Icons.pause_circle_outlined
                              : Icons.play_circle_outline,
                        ),
                      ),
                      IconButton(
                        iconSize: 120,
                        color: Theme.of(context).cardColor,
                        tooltip: 'Stop',
                        onPressed: _timer.stop,
                        icon: const Icon(Icons.stop_circle_outlined),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            flex: 1,
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: const BorderRadius.only(
                        topRight: Radius.circular(50),
                        topLeft: Radius.circular(50),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          ProgressFraction(
                            title: 'ROUND',
                            numer: _timer.round,
                            denom: 4,
                          ),
                          VerticalDivider(
                            width: 10,
                            thickness: 2,
                            indent: 15,
                            endIndent: 15,
                            color: Theme.of(context).disabledColor,
                          ),
                          ProgressFraction(
                            title: 'GOAL',
                            numer: _timer.completed,
                            denom: 15,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimerSettings extends StatelessWidget {
  _TimerSettings({required this.minutes});

  final List<int> minutes;
  final _form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Timer settings'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Saving resets the current cycle and session count.'),
              for (final phase in PomodoroPhase.values)
                TextFormField(
                  initialValue: '${minutes[phase.index]}',
                  decoration: InputDecoration(
                    labelText:
                        '${_HomeScreenState._phaseLabels[phase.index]} (minutes)',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (input) {
                    final value = int.tryParse(input ?? '');
                    return value == null || value < 1 || value > 99
                        ? 'Enter 1 to 99 minutes'
                        : null;
                  },
                  onSaved: (input) => minutes[phase.index] = int.parse(input!),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            _form.currentState!.save();
            Navigator.pop(context, true);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

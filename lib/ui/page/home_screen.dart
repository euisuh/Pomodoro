import 'dart:convert';
import 'dart:math';

import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pomodoro/data/notifications/completion_alert.dart';
import 'package:pomodoro/data/provider/api_service.dart';
import 'package:pomodoro/data/timer_tab.dart';
import 'package:pomodoro/domain/pomodoro_controller.dart';
import 'package:pomodoro/ui/widgets/progress_fraction.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.now, this.preset});

  final DateTime Function()? now;
  final Uri? preset;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _sessionKey = 'timerSession';
  static const _settingsKey = 'timerMinutes';
  static const _phaseLabels = ['Focus', 'Short break', 'Long break'];
  static const _presetKeys = ['focus', 'short', 'long'];

  late final PomodoroController _timer;
  Widget? _quoteAnimation;
  bool _settingsReady = false;
  bool _savingSettings = false;
  bool _completedTransition = false;
  bool _completingOnResume = false;
  bool _ownsTimer = !kIsWeb;
  int _settingsLoad = 0;
  bool _presetConsumed = false;
  late final void Function() _closeTab;
  SharedPreferences? _preferences;
  Future<void> _sessionWrite = Future.value();

  bool get _controlsEnabled => _ownsTimer && _settingsReady && !_savingSettings;
  String get _completionMessage =>
      _timer.phase == PomodoroPhase.focus ? 'Focus' : 'Break';
  String get _nextMessage =>
      _timer.phase == PomodoroPhase.focus ? 'Break' : 'Focus';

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

  List<int>? _consumePreset() {
    if (_presetConsumed || widget.preset == null) return null;
    _presetConsumed = true;
    try {
      final query = widget.preset!.queryParameters;
      clearTimerPreset(_presetKeys);
      if (!_ownsTimer) return null;
      final minutes = [
        for (final key in _presetKeys) int.tryParse(query[key] ?? '') ?? 0,
      ];
      return minutes.every((value) => value >= 1 && value <= 99)
          ? minutes
          : null;
    } catch (error) {
      debugPrint('Could not read timer preset: $error');
      return null;
    }
  }

  Future<void> _loadSettings() async {
    final load = ++_settingsLoad;
    final preset = _consumePreset();
    try {
      final preferences = await SharedPreferences.getInstance();
      if (kIsWeb) await preferences.reload();
      if (!mounted || load != _settingsLoad) return;
      _preferences = preferences;
      final minutes = preferences
          .getStringList(_settingsKey)
          ?.map((value) => int.tryParse(value) ?? 0)
          .toList();
      final savedMinutes = minutes != null &&
              minutes.length == 3 &&
              minutes.every((value) => value >= 1 && value <= 99)
          ? minutes
          : [25, 5, 15];
      _timer.configure(savedMinutes);
      try {
        final session = preferences.get(_sessionKey);
        if (session != null) {
          final decoded = session is String ? jsonDecode(session) : null;
          if (decoded is! Map<String, dynamic>) {
            throw const FormatException('Timer session must be an object');
          }
          _timer.restore(decoded);
        }
      } on FormatException {
        if (_ownsTimer) await preferences.remove(_sessionKey);
      }

      if (preset != null && !listEquals(preset, savedMinutes)) {
        if (!mounted || load != _settingsLoad) return;
        if (_timer.isRunning ||
            _timer.remaining < _timer.duration ||
            _timer.completed > 0) {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Replace current session?'),
              content: const Text('Applying this preset resets the timer.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep session'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Apply preset'),
                ),
              ],
            ),
          );
          if (confirmed != true || !mounted || load != _settingsLoad) return;
        }
        if (!await preferences.setStringList(
            _settingsKey, preset.map((value) => '$value').toList())) {
          throw StateError('Timer preset write failed');
        }
        if (!mounted || load != _settingsLoad) return;
        _timer.configure(preset);
        updateCompletionAlert(null, '');
        _persistSession();
      }
    } catch (error) {
      debugPrint('Could not load timer settings: $error');
    } finally {
      if (mounted && load == _settingsLoad) {
        setState(() => _settingsReady = true);
        if (_ownsTimer && _timer.isRunning) {
          updateCompletionAlert(_timer.timeUntilEnd, _nextMessage);
        }
        if (kIsWeb &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.hidden &&
            _timer.isRunning) {
          _timer.markBackground();
        }
      }
    }
  }

  Future<void> _editSettings() async {
    Navigator.of(context).pop();
    final minutes = await showDialog<List<int>>(
      context: context,
      builder: (context) => _TimerSettings(
        minutes: _timer.minutes,
        onCopyLink: kIsWeb ? _copyPreset : null,
      ),
    );
    if (!mounted || minutes == null) return;
    setState(() => _savingSettings = true);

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
    } finally {
      if (mounted) setState(() => _savingSettings = false);
    }
  }

  Future<void> _copyPreset(List<int> minutes) async {
    final link = Uri.base.replace(
      queryParameters: {
        for (var i = 0; i < _presetKeys.length; i++)
          _presetKeys[i]: '${minutes[i]}',
      },
      fragment: '/',
    );
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: link.toString()));
      message = 'Preset link copied.';
    } catch (_) {
      message = 'Could not copy the preset link.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _timer = PomodoroController(
      now: widget.now,
      onComplete: () => _completedTransition = true,
      onSessionChanged: _sessionChanged,
    )..addListener(_refresh);
    WidgetsBinding.instance.addObserver(this);
    _closeTab = observeTimerTab(
      onStorageChanged: () {
        if (!_ownsTimer && _settingsLoad != 0) _loadSettings();
      },
      onAcquired: () {
        setState(() {
          _ownsTimer = true;
          _settingsReady = false;
        });
        _loadSettings();
      },
      onWaiting: _loadSettings,
      flush: () => _sessionWrite,
    );
    _loadQuotes();
    if (!kIsWeb) _loadSettings();
    _syncClock();
  }

  void _sessionChanged() {
    if (!_ownsTimer) {
      _completedTransition = false;
      return;
    }
    if (_completedTransition) {
      _completedTransition = false;
      final resumed =
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      if (_settingsReady && resumed && !kIsWeb) {
        updateCompletionAlert(null, '');
      }
      signalCompletion(_completionMessage,
          restored: !_settingsReady ||
              (!kIsWeb && (!resumed || _completingOnResume)));
    } else if (!_settingsReady) {
      return;
    } else {
      updateCompletionAlert(
        _timer.isRunning ? _timer.timeUntilEnd : null,
        _nextMessage,
      );
    }
    _persistSession();
  }

  void _persistSession() {
    final preferences = _preferences;
    if (!_ownsTimer || preferences == null) return;
    final snapshot = jsonEncode(_timer.toJson());
    _sessionWrite = _sessionWrite.then((_) async {
      try {
        if (!await preferences.setString(_sessionKey, snapshot)) {
          throw StateError('Timer session write failed');
        }
      } catch (error) {
        debugPrint('Could not save timer session: $error');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save timer session.')),
          );
        }
      }
    });
  }

  void _refresh() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_settingsReady) return;
    if (state == AppLifecycleState.resumed) {
      if (kIsWeb) _timer.reconcileBackground();
      _tick(resuming: true);
      _syncClock(resuming: true);
    }
    if (state == AppLifecycleState.hidden && _timer.isRunning) {
      _timer.tick();
      if (kIsWeb && _timer.isRunning) _timer.markBackground();
      if (_timer.isRunning) _persistSession();
    }
  }

  void _tick({required bool resuming}) {
    _completingOnResume = resuming;
    _timer.tick();
    _completingOnResume = false;
  }

  Future<void> _syncClock({bool resuming = false}) async {
    if (widget.now != null) return;
    final uptime = await completionClock();
    if (!mounted || uptime == null) return;
    _timer.syncPlatformClock(uptime);
    _tick(resuming: resuming);
  }

  @override
  void dispose() {
    _closeTab();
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
            ? (isActive ? 'FOCUS' : 'START')
            : phaseLabel;
    final screen = Scaffold(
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
              onTap: _controlsEnabled ? _editSettings : null,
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
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.go('/onboarding');
              },
            ),
          ],
        ),
      ),
      appBar: AppBar(
        centerTitle: true,
        foregroundColor: isActive
            ? Theme.of(context).disabledColor
            : Theme.of(context).cardColor,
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
          if (kIsWeb && !_ownsTimer && _settingsReady)
            const Text('Timer controls are available in the other tab.',
                style: TextStyle(color: Colors.white)),
          Flexible(
            flex: 1,
            child: Container(
              alignment: Alignment.bottomCenter,
              child: Semantics(
                label:
                    '${seconds ~/ 60} minutes ${seconds % 60} seconds remaining',
                excludeSemantics: true,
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
                        semanticsLabel: '$phaseLabel time remaining',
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
                        onPressed: !_controlsEnabled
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
                        onPressed: _controlsEnabled ? _timer.stop : null,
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
                            denom: PomodoroController.roundsPerCycle,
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
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (!_controlsEnabled) return;
          isActive ? _timer.pause() : _timer.start();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_controlsEnabled) _timer.stop();
        },
        const CharacterActivator('?'): () => showDialog<void>(
              context: context,
              builder: (context) => const AlertDialog(
                title: Text('Keyboard shortcuts'),
                content: Text('Space — Start or pause\nEsc — Stop'),
              ),
            ),
      },
      child: Focus(
        autofocus: true,
        child: screen,
      ),
    );
  }
}

class _TimerSettings extends StatefulWidget {
  const _TimerSettings({required this.minutes, this.onCopyLink});

  final List<int> minutes;
  final ValueChanged<List<int>>? onCopyLink;

  @override
  State<_TimerSettings> createState() => _TimerSettingsState();
}

class _TimerSettingsState extends State<_TimerSettings> {
  late final minutes = List.of(widget.minutes);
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
        if (widget.onCopyLink != null)
          TextButton(
            onPressed: () {
              if (!_form.currentState!.validate()) return;
              _form.currentState!.save();
              Navigator.pop(context);
              widget.onCopyLink!(minutes);
            },
            child: const Text('Copy link'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            _form.currentState!.save();
            Navigator.pop(context, minutes);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

import 'dart:math';

import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pomodoro/data/provider/api_service.dart';
import 'package:pomodoro/domain/pomodoro_controller.dart';
import 'package:pomodoro/ui/widgets/progress_fraction.dart';
import 'package:pomodoro/domain/timer_session.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.now, this.preset});

  final DateTime Function()? now;
  final Uri? preset;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _phaseLabels = ['Focus', 'Short break', 'Long break'];

  late final TimerSession _session;
  PomodoroController get _timer => _session.timer;
  Widget? _quoteAnimation;
  bool _savingSettings = false;
  final _root = FocusNode(debugLabel: 'home-root');

  bool get _controlsEnabled => _session.canControl && !_savingSettings;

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

  Future<bool> _confirmPreset() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace current session?'),
          content:
              const Text('Changing the timer durations resets the session.'),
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
      ) ??
      false;

  Future<void> _editSettings() async {
    Navigator.of(context).pop();
    final minutes = await showDialog<List<int>>(
      context: context,
      builder: (context) => _TimerSettings(
        minutes: _timer.minutes,
        onCopyLink: kIsWeb ? _copyPreset : null,
      ),
    );
    if (!mounted || minutes == null || listEquals(minutes, _timer.minutes)) {
      return;
    }
    setState(() => _savingSettings = true);

    try {
      if (_session.hasSession && !await _confirmPreset()) return;
      if (!mounted) return;
      await _session.applyPreset(minutes);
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
        for (var i = 0; i < TimerSession.presetKeys.length; i++)
          TimerSession.presetKeys[i]: '${minutes[i]}',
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  void initState() {
    super.initState();
    _session = TimerSession(
      now: widget.now,
      lifecycle: WidgetsBinding.instance.lifecycleState,
      onChanged: () => setState(() {}),
      onSaveError: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save timer session.')),
        );
      },
    );
    WidgetsBinding.instance.addObserver(this);
    _session.open(widget.preset, _confirmPreset);
    _loadQuotes();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _session.onLifecycle(state);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    _root.dispose();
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
      // The drawer scope takes focus when it opens; hand it back so Space/Esc work.
      onDrawerChanged: (open) {
        if (!open) _root.requestFocus();
      },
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
          if (_session.storageUnavailable)
            TextButton(
              onPressed: _session.retryStorage,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Timer storage unavailable. Retry'),
            ),
          if (_session.waiting)
            const Text(
              'Timer controls are available in the other tab.',
              style: TextStyle(color: Colors.white),
            ),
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
                            Semantics(
                              liveRegion: true,
                              child: Text(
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
                                : _session.start,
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
    // Act only when the root node itself has primary focus, so Space/Esc never
    // steal activation from a focused button, drawer tile or text field.
    return Focus(
      focusNode: _root,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent || !_root.hasPrimaryFocus) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.space) {
          if (_controlsEnabled) isActive ? _timer.pause() : _session.start();
        } else if (key == LogicalKeyboardKey.escape) {
          if (_controlsEnabled) _timer.stop();
        } else if (event.character == '?') {
          showDialog<void>(
            context: context,
            builder: (context) => const AlertDialog(
              title: Text('Keyboard shortcuts'),
              content: Text('Space — Start or pause\nEsc — Stop'),
            ),
          );
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: screen,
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

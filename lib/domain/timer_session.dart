import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:pomodoro/data/notifications/completion_alert.dart';
import 'package:pomodoro/data/timer_tab.dart';
import 'package:pomodoro/domain/pomodoro_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which tab runs the timer. Web starts `pending` until the lock resolves;
/// native is always `owner`. `isolated` = no Web Locks, in-memory storage.
enum TabRole { pending, waiting, owner, isolated }

class TimerSession {
  TimerSession({
    DateTime Function()? now,
    required AppLifecycleState? lifecycle,
    required this.onChanged,
    required this.onSaveError,
    Future<SharedPreferences> Function()? preferences,
    void Function(Duration?, String)? alert,
    void Function(String, {required bool restored})? signal,
  })  : _lifecycle = lifecycle,
        _preferencesProvider = preferences ?? SharedPreferences.getInstance,
        _usePlatformClock = now == null {
    _alert = (delay, message, {preserveDelivered = false}) {
      if (alert != null) {
        alert(delay, message);
      } else {
        updateCompletionAlert(delay, message,
            sessionId: _completionId, preserveDelivered: preserveDelivered);
      }
    };
    _signal = signal ??
        (message, {required restored}) => signalCompletion(message,
            restored: restored &&
                !(_android && _lifecycle == AppLifecycleState.resumed),
            sessionId: _completionId);
    timer = PomodoroController(
      now: now,
      onComplete: () => _completed = true,
      onSessionChanged: _sessionChanged,
    )..addListener(onChanged);
  }

  static const _sessionKey = 'timerSession';
  static const _settingsKey = 'timerMinutes';
  static const presetKeys = ['focus', 'short', 'long'];
  static final _isolatedValues = <String, Object>{};

  late final PomodoroController timer;
  final VoidCallback onChanged;
  final VoidCallback onSaveError;
  final Future<SharedPreferences> Function() _preferencesProvider;
  late final void Function(Duration?, String, {bool preserveDelivered}) _alert;
  late final void Function(String, {required bool restored}) _signal;
  String? _completionId;
  final bool _usePlatformClock;
  AppLifecycleState? _lifecycle;
  SharedPreferences? _preferences;
  Future<void> _sessionWrite = Future.value();
  VoidCallback? _closeTab;
  bool _disposed = false;
  TabRole _role = kIsWeb ? TabRole.pending : TabRole.owner;
  bool _ready = false;
  bool _restoring = false;
  bool _androidCompletionPending = false;
  bool _completed = false;
  bool _presetConsumed = false;
  bool _resuming = false;
  int _load = 0;
  Future<void> Function()? _retryStorage;

  bool get _ownsTimer => _role == TabRole.owner || _role == TabRole.isolated;
  bool get _isolated => _role == TabRole.isolated;

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get canControl => _ready && _ownsTimer;
  bool get waiting => _ready && !_ownsTimer;
  bool get storageUnavailable => _retryStorage != null;
  Future<void>? retryStorage() => _retryStorage?.call();
  bool get hasSession =>
      timer.isRunning ||
      timer.remaining < timer.duration ||
      timer.completed > 0;
  Future<void> get flushed => _sessionWrite;
  String get _nextPhase =>
      timer.phase == PomodoroPhase.focus ? 'Break' : 'Focus';

  void open(Uri? preset, Future<bool> Function() confirmPreset) {
    Future<void> read() async {
      final minutes = _consumePreset(preset);
      await load(preset: minutes, confirmPreset: confirmPreset);
    }

    _closeTab = observeTimerTab(
      onStorageChanged: () {
        if (!_ownsTimer && _load != 0) read();
      },
      onAcquired: () {
        _role = TabRole.owner;
        read();
      },
      onWaiting: () {
        if (_role == TabRole.pending) _role = TabRole.waiting;
        read();
      },
      onIsolated: () {
        _role = TabRole.isolated;
        read();
      },
      flush: () => _sessionWrite,
    );
    if (!kIsWeb) read();
    _syncClock();
  }

  List<int>? _consumePreset(Uri? preset) {
    if (_presetConsumed || preset == null) return null;
    _presetConsumed = true;
    try {
      final query = preset.queryParameters;
      clearTimerPreset(presetKeys);
      return _ownsTimer
          ? _parseMinutes([for (final key in presetKeys) query[key]])
          : null;
    } catch (error) {
      debugPrint('Could not read timer preset: $error');
      return null;
    }
  }

  static List<int>? _parseMinutes(Object? raw) {
    if (raw is! List || raw.length != 3) return null;
    final minutes = [
      for (final value in raw)
        if (value is String) int.tryParse(value) ?? 0 else 0,
    ];
    return minutes.every((value) => value >= 1 && value <= 99) ? minutes : null;
  }

  Future<void> load({
    List<int>? preset,
    Future<bool> Function()? confirmPreset,
  }) async {
    final load = ++_load;
    bool current() => !_disposed && load == _load;
    _ready = false;
    _retryStorage = null;
    onChanged();
    try {
      final preferences = _isolated ? null : await _preferencesProvider();
      if (kIsWeb) await preferences?.reload();
      if (!current()) return;
      _preferences = preferences;
      List<int>? settingsMinutes;
      try {
        settingsMinutes = _parseMinutes(_isolated
            ? _isolatedValues[_settingsKey]
            : preferences?.get(_settingsKey));
      } on TypeError {
        // Web preferences lazily cast JSON arrays to List<String>.
      }
      final rawSession = _isolated
          ? _isolatedValues[_sessionKey]
          : preferences?.get(_sessionKey);
      Map<String, dynamic>? snapshot;
      try {
        if (rawSession != null) {
          final decoded = rawSession is String ? jsonDecode(rawSession) : null;
          if (decoded is! Map<String, dynamic>) {
            throw const FormatException('Timer session must be an object');
          }
          snapshot = decoded;
        }
      } on FormatException {
        if (_ownsTimer) {
          if (_isolated) {
            _isolatedValues.remove(_sessionKey);
          } else {
            await preferences?.remove(_sessionKey);
          }
        }
      }
      if (!current()) return;
      final sessionMinutes = snapshot?['minutes'];
      final savedMinutes = settingsMinutes ??
          (sessionMinutes is List &&
                  sessionMinutes.length == presetKeys.length &&
                  sessionMinutes.every((value) => value is int)
              ? _parseMinutes(sessionMinutes.map((value) => '$value').toList())
              : null) ??
          [25, 5, 15];
      timer.configure(savedMinutes);
      if (snapshot != null) {
        final completionId = snapshot['completionId'];
        _completionId = completionId is String ? completionId : null;
        _restoring = true;
        var restored = false;
        try {
          restored = timer.restore(snapshot);
        } finally {
          _restoring = false;
        }
        if (!restored) {
          _completionId = null;
          if (_ownsTimer) {
            if (_isolated) {
              _isolatedValues.remove(_sessionKey);
            } else {
              await preferences?.remove(_sessionKey);
            }
          }
        }
      }
      if (_ownsTimer && timer.isRunning) {
        if (_android && _completionId == null) {
          _completionId = _newCompletionId();
          _persist();
        }
        _alert(timer.timeUntilEnd, _nextPhase);
      }
      if (kIsWeb && _lifecycle == AppLifecycleState.hidden && timer.isRunning) {
        timer.markBackground();
      }

      if (preset != null && !listEquals(preset, savedMinutes)) {
        if (hasSession && !(await confirmPreset?.call() ?? false)) return;
        if (current()) {
          try {
            await applyPreset(preset);
          } catch (error) {
            debugPrint('Could not save timer preset: $error');
            if (current()) onSaveError();
            return;
          }
          if (current()) {
            _alert(null, '');
            _persist();
          }
        }
      }
    } catch (error) {
      debugPrint('Could not load timer settings: $error');
      if (current()) {
        _retryStorage =
            () => this.load(preset: preset, confirmPreset: confirmPreset);
      }
    } finally {
      if (current()) {
        _ready = !storageUnavailable;
        onChanged();
      }
    }
  }

  void start() {
    if (!canControl || timer.isRunning) return;
    requestCompletionPermission();
    timer.start();
  }

  Future<void> applyPreset(List<int> minutes) async {
    final values = minutes.map((value) => '$value').toList();
    if (_parseMinutes(values) == null) {
      throw ArgumentError.value(
          minutes, 'minutes', 'Expected three intervals of 1–99 minutes');
    }
    if (_isolated) {
      _isolatedValues[_settingsKey] = values;
    } else {
      final preferences = _preferences ?? await _preferencesProvider();
      if (!await preferences.setStringList(_settingsKey, values)) {
        throw StateError('Timer settings write failed');
      }
      _preferences = preferences;
    }
    if (!_disposed) timer.configure(minutes);
  }

  void _sessionChanged() {
    final completed = _completed;
    _completed = false;
    if (!_ownsTimer) return;
    if (completed) {
      final foreground = _lifecycle == AppLifecycleState.resumed;
      if (foreground && !kIsWeb) {
        _alert(null, '', preserveDelivered: true);
      }
      _androidCompletionPending = _android && !foreground;
      _signal(
        _nextPhase,
        restored: _restoring ||
            (!kIsWeb && (!foreground || (_resuming && !_android))),
      );
    } else if (_ready) {
      _androidCompletionPending = false;
      _completionId = _android && timer.isRunning ? _newCompletionId() : null;
      _alert(timer.isRunning ? timer.timeUntilEnd : null, _nextPhase);
    } else {
      return;
    }
    _persist();
  }

  String _newCompletionId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 31)}';

  void _persist() {
    final preferences = _preferences;
    if (!_ownsTimer || (!_isolated && preferences == null)) return;
    final snapshot = jsonEncode({
      ...timer.toJson(),
      if (timer.isRunning && _completionId != null)
        'completionId': _completionId,
    });
    if (_isolated) {
      _isolatedValues[_sessionKey] = snapshot;
      return;
    }
    _sessionWrite = _sessionWrite.then((_) async {
      try {
        if (!await preferences!.setString(_sessionKey, snapshot)) {
          throw StateError('Timer session write failed');
        }
      } catch (error) {
        debugPrint('Could not save timer session: $error');
        if (!_disposed) onSaveError();
      }
    });
  }

  void onLifecycle(AppLifecycleState state) {
    _lifecycle = state;
    if (state == AppLifecycleState.resumed) {
      if (_androidCompletionPending) {
        _androidCompletionPending = false;
        _alert(null, '', preserveDelivered: true);
        _signal(_nextPhase, restored: false);
      }
      if (kIsWeb) timer.reconcileBackground();
      _tick(resuming: true);
      _syncClock(resuming: true);
    }
    if (state == AppLifecycleState.hidden && timer.isRunning) {
      timer.tick();
      if (kIsWeb && timer.isRunning) timer.markBackground();
      if (timer.isRunning) _persist();
    }
  }

  void _tick({required bool resuming}) {
    _resuming = resuming;
    try {
      timer.tick();
    } finally {
      _resuming = false;
    }
  }

  Future<void> _syncClock({bool resuming = false}) async {
    if (!_usePlatformClock) return;
    final uptime = await completionClock();
    if (_disposed || uptime == null) return;
    timer.syncPlatformClock(uptime);
    _tick(resuming: resuming);
  }

  void dispose() {
    _disposed = true;
    _closeTab?.call();
    timer.dispose();
  }
}

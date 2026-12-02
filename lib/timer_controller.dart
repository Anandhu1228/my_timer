import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum TimerPhase { setup, running, paused, finished }

enum RestPhase { hidden, setup, running, finished }

const keyActions = ['mute', 'stop', 'repeat', 'start_secondary'];

String keyActionLabel(String action) {
  switch (action) {
    case 'mute':
      return 'Mute';
    case 'stop':
      return 'Stop';
    case 'repeat':
      return 'Repeat';
    case 'start':
      return 'Start';
    case 'start_secondary':
      return 'Start secondary';
    default:
      return 'Mute';
  }
}

/// Talks to the Android foreground service. The service owns the end
/// timestamp; this class only mirrors the latest snapshot.
class TimerController extends ChangeNotifier with WidgetsBindingObserver {
  static const _methods = MethodChannel('com.timerapp.timer_app/timer');
  static const _events = EventChannel('com.timerapp.timer_app/timer_events');

  TimerPhase phase = TimerPhase.setup;
  int remainingMs = 0;
  int totalMs = 0;
  bool alertActive = false;
  RestPhase restPhase = RestPhase.hidden;
  int restRemainingMs = 0;
  int restTotalMs = 0;
  bool restAlertActive = false;
  bool audioEnabled = false;
  bool primaryAudio = false;
  bool restAudio = false;
  bool muted = false;
  String powerAction = 'mute';
  String volumeUpAction = 'mute';
  String volumeDownAction = 'mute';
  int powerSecondaryMs = 0;
  int volumeUpSecondaryMs = 0;
  int volumeDownSecondaryMs = 0;
  bool notificationsGranted = true;
  bool ready = false;
  bool _alertWindow = false;

  StreamSubscription<dynamic>? _eventsSub;
  bool _started = false;

  Future<void> init() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    // Show the wheels immediately. The permission request suspends this
    // method, and the first frame should not be a blank screen.
    ready = true;
    try {
      final granted = await _methods.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      notificationsGranted = granted ?? true;
      _eventsSub = _events.receiveBroadcastStream().listen(
        _apply,
        onError: (_) {},
      );
      _apply(await _methods.invokeMethod<dynamic>('getState'));
    } catch (_) {
      notificationsGranted = true;
    }
    ready = true;
    notifyListeners();
  }

  Future<void> start(int total) => _call('start', {'totalMs': total});

  Future<void> pause() => _call('pause');

  Future<void> resume() => _call('resume');

  Future<void> stop() => _call('stop');

  Future<void> restart() => _call('restart');

  Future<void> repeat() => _call('repeat');

  Future<void> dismissAlert() => _call('dismissAlert');

  Future<void> reset() => _call('reset');

  Future<void> startRest(int total) => _call('startRest', {'totalMs': total});

  Future<void> restartRest() => _call('restartRest');

  Future<void> stopRest() => _call('stopRest');

  Future<void> ignoreRest() => _call('ignoreRest');

  Future<void> setAudioEnabled(bool enabled) =>
      _call('setAudioEnabled', {'enabled': enabled});

  Future<void> pickAudio(String slot) => _call('pickAudio', {'slot': slot});

  Future<void> setKeyAction(String key, String action, {int secondaryMs = 0}) {
    return _call('setKeyAction', {
      'key': key,
      'action': action,
      'secondaryMs': secondaryMs,
    });
  }

  Future<void> _call(String method, [Map<String, Object>? args]) async {
    try {
      _apply(await _methods.invokeMethod<dynamic>(method, args));
    } catch (_) {
      // The service also pushes the same snapshot on the event stream.
    }
  }

  void _apply(dynamic raw) {
    if (raw is! Map) return;
    phase = _phaseFrom(raw['phase'] as String?);
    remainingMs = (raw['remainingMs'] as num?)?.toInt() ?? 0;
    totalMs = (raw['totalMs'] as num?)?.toInt() ?? 0;
    alertActive = raw['alertActive'] as bool? ?? false;
    restPhase = _restFrom(raw['restPhase'] as String?);
    restRemainingMs = (raw['restRemainingMs'] as num?)?.toInt() ?? 0;
    restTotalMs = (raw['restTotalMs'] as num?)?.toInt() ?? 0;
    restAlertActive = raw['restAlertActive'] as bool? ?? false;
    audioEnabled = raw['audioEnabled'] as bool? ?? false;
    primaryAudio = raw['primaryAudio'] as bool? ?? false;
    restAudio = raw['restAudio'] as bool? ?? false;
    muted = raw['muted'] as bool? ?? false;
    powerAction = raw['powerAction'] as String? ?? 'mute';
    volumeUpAction = raw['volumeUpAction'] as String? ?? 'mute';
    volumeDownAction = raw['volumeDownAction'] as String? ?? 'mute';
    powerSecondaryMs = (raw['powerSecondaryMs'] as num?)?.toInt() ?? 0;
    volumeUpSecondaryMs = (raw['volumeUpSecondaryMs'] as num?)?.toInt() ?? 0;
    volumeDownSecondaryMs =
        (raw['volumeDownSecondaryMs'] as num?)?.toInt() ?? 0;
    final alerting = _ringing;
    if (alerting != _alertWindow) {
      _alertWindow = alerting;
      unawaited(
        _methods
            .invokeMethod<void>('setAlertWindow', {'on': alerting})
            .catchError((Object _) {}),
      );
    }
    notifyListeners();
  }

  bool get _ringing {
    if (restPhase == RestPhase.finished && restAlertActive) return true;
    if (restPhase == RestPhase.running) return false;
    return phase == TimerPhase.finished && alertActive;
  }

  RestPhase _restFrom(String? raw) {
    switch (raw) {
      case 'setup':
        return RestPhase.setup;
      case 'running':
        return RestPhase.running;
      case 'finished':
        return RestPhase.finished;
      default:
        return RestPhase.hidden;
    }
  }

  TimerPhase _phaseFrom(String? raw) {
    switch (raw) {
      case 'running':
        return TimerPhase.running;
      case 'paused':
        return TimerPhase.paused;
      case 'finished':
        return TimerPhase.finished;
      default:
        return TimerPhase.setup;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _call('getState');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _eventsSub?.cancel();
    super.dispose();
  }
}

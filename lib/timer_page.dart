import 'dart:async';

import 'package:flutter/material.dart';

import 'customize_page.dart';
import 'dial.dart';
import 'time_format.dart';
import 'timer_controller.dart';
import 'timer_theme.dart';

class TimerPage extends StatefulWidget {
  const TimerPage({super.key, required this.controller});

  final TimerController controller;

  @override
  State<TimerPage> createState() => _TimerPageState();
}

class _TimerPageState extends State<TimerPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  FixedExtentScrollController? _hoursController;
  FixedExtentScrollController? _minutesController;
  FixedExtentScrollController? _secondsController;
  FixedExtentScrollController? _restHoursController;
  FixedExtentScrollController? _restMinutesController;
  FixedExtentScrollController? _restSecondsController;
  var _hours = 0;
  var _minutes = 0;
  var _seconds = 0;
  var _restHours = 0;
  var _restMinutes = 0;
  var _restSeconds = 0;
  var _mainDialMounted = false;
  var _restDialMounted = false;
  String? _modeNote;
  Timer? _modeNoteTimer;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    widget.controller.addListener(_onTimer);
    unawaited(widget.controller.init());
  }

  void _onTimer() {
    _syncPulse();
    if (mounted) setState(() {});
  }

  bool _mainRinging(TimerController timer) {
    return timer.phase == TimerPhase.finished &&
        timer.alertActive &&
        timer.restPhase != RestPhase.running &&
        timer.restPhase != RestPhase.finished;
  }

  bool _primaryPulsing(TimerController timer) {
    return _mainRinging(timer) && !timer.muted;
  }

  void _applyLastSecondary(int totalMs) {
    final secondsTotal = totalMs <= 0 ? 0 : totalMs ~/ 1000;
    _restHours = (secondsTotal ~/ 3600).clamp(0, 23);
    _restMinutes = ((secondsTotal % 3600) ~/ 60).clamp(0, 59);
    _restSeconds = (secondsTotal % 60).clamp(0, 59);
  }

  void _syncPulse() {
    final timer = widget.controller;
    final pulse =
        _primaryPulsing(timer) ||
        (timer.restPhase == RestPhase.finished &&
            timer.restAlertActive &&
            !timer.muted);
    if (pulse) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 1;
    }
  }

  /// The centered row is the only duration Start will use. A wheel that
  /// leaves the tree is created again at that same index, so an old minute
  /// cannot stay stored while the dial draws 00.
  void _presentDials() {
    final timer = widget.controller;
    if (!timer.ready) return;
    final setup = timer.phase == TimerPhase.setup;
    if (setup && !_mainDialMounted) {
      _replaceDial(
        hours: _hours,
        minutes: _minutes,
        seconds: _seconds,
        onHours: (c) => _hoursController = c,
        onMinutes: (c) => _minutesController = c,
        onSeconds: (c) => _secondsController = c,
        previousHours: _hoursController,
        previousMinutes: _minutesController,
        previousSeconds: _secondsController,
      );
      _mainDialMounted = true;
      _scheduleDialSync();
    } else if (!setup) {
      _mainDialMounted = false;
    }

    final restSetup = timer.restPhase == RestPhase.setup;
    if (restSetup && !_restDialMounted) {
      _applyLastSecondary(timer.restTotalMs);
      _replaceDial(
        hours: _restHours,
        minutes: _restMinutes,
        seconds: _restSeconds,
        onHours: (c) => _restHoursController = c,
        onMinutes: (c) => _restMinutesController = c,
        onSeconds: (c) => _restSecondsController = c,
        previousHours: _restHoursController,
        previousMinutes: _restMinutesController,
        previousSeconds: _restSecondsController,
      );
      _restDialMounted = true;
      _scheduleDialSync();
    } else if (!restSetup) {
      _restDialMounted = false;
    }
  }

  void _replaceDial({
    required int hours,
    required int minutes,
    required int seconds,
    required void Function(FixedExtentScrollController) onHours,
    required void Function(FixedExtentScrollController) onMinutes,
    required void Function(FixedExtentScrollController) onSeconds,
    required FixedExtentScrollController? previousHours,
    required FixedExtentScrollController? previousMinutes,
    required FixedExtentScrollController? previousSeconds,
  }) {
    previousHours?.dispose();
    previousMinutes?.dispose();
    previousSeconds?.dispose();
    onHours(_dialController(hours));
    onMinutes(_dialController(minutes));
    onSeconds(_dialController(seconds));
  }

  FixedExtentScrollController _dialController(int item) {
    return FixedExtentScrollController(
      initialItem: item,
      keepScrollOffset: false,
    );
  }

  void _scheduleDialSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _adoptVisibleDial();
    });
  }

  int _visible(FixedExtentScrollController? controller, int stored, int count) {
    if (controller == null || !controller.hasClients) {
      return dialIndex(stored, count);
    }
    return dialIndex(controller.selectedItem, count);
  }

  void _adoptVisibleDial() {
    final hours = _visible(_hoursController, _hours, 24);
    final minutes = _visible(_minutesController, _minutes, 60);
    final seconds = _visible(_secondsController, _seconds, 60);
    final restHours = _visible(_restHoursController, _restHours, 24);
    final restMinutes = _visible(_restMinutesController, _restMinutes, 60);
    final restSeconds = _visible(_restSecondsController, _restSeconds, 60);
    if (hours == _hours &&
        minutes == _minutes &&
        seconds == _seconds &&
        restHours == _restHours &&
        restMinutes == _restMinutes &&
        restSeconds == _restSeconds) {
      return;
    }
    setState(() {
      _hours = hours;
      _minutes = minutes;
      _seconds = seconds;
      _restHours = restHours;
      _restMinutes = restMinutes;
      _restSeconds = restSeconds;
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTimer);
    _modeNoteTimer?.cancel();
    _pulse.dispose();
    _hoursController?.dispose();
    _minutesController?.dispose();
    _secondsController?.dispose();
    _restHoursController?.dispose();
    _restMinutesController?.dispose();
    _restSecondsController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _presentDials();
    final timer = widget.controller;
    return Scaffold(
      backgroundColor: TimerColors.black,
      body: SafeArea(
        child: timer.ready ? _body(timer) : const SizedBox.expand(),
      ),
    );
  }

  Widget _body(TimerController timer) {
    final setup = timer.phase == TimerPhase.setup;
    final showRest = !setup && timer.restPhase != RestPhase.hidden;
    return Column(
      children: [
        _toolbar(timer),
        Expanded(
          child: setup
              ? _picker()
              : Column(
                  children: [
                    if (showRest) _restPanel(timer),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _countdown(timer),
                      ),
                    ),
                  ],
                ),
        ),
        if (setup && !timer.notificationsGranted)
          const Padding(
            padding: EdgeInsets.fromLTRB(32, 0, 32, 16),
            child: Text(
              'Allow notifications to keep the timer alive with the screen off.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: TimerColors.secondary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        if (setup || timer.phase == TimerPhase.finished) _presets(),
        if (_mainRinging(timer) ||
            (timer.restPhase == RestPhase.finished && timer.restAlertActive))
          _swipeUp(timer),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: setup ? _startButton() : _runButtons(timer),
        ),
      ],
    );
  }

  void _showMode(bool music) {
    _modeNoteTimer?.cancel();
    setState(() => _modeNote = music ? 'Music' : 'Vibration only');
    _modeNoteTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      setState(() => _modeNote = null);
    });
  }

  void _zeroSecondary() {
    _restHoursController?.jumpToItem(0);
    _restMinutesController?.jumpToItem(0);
    _restSecondsController?.jumpToItem(0);
    setState(() {
      _restHours = 0;
      _restMinutes = 0;
      _restSeconds = 0;
    });
  }

  Widget _toolbar(TimerController timer) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) =>
                      CustomizePage(controller: widget.controller),
                ),
              );
            },
            icon: const Icon(Icons.settings_outlined, color: TimerColors.white),
            tooltip: 'Customize',
          ),
          Expanded(
            child: Text(
              _modeNote ?? '',
              textAlign: TextAlign.center,
              maxLines: 1,
              style: const TextStyle(
                color: TimerColors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(
            value: timer.audioEnabled,
            onChanged: (enabled) {
              timer.setAudioEnabled(enabled);
              _showMode(enabled);
            },
            thumbColor: WidgetStateProperty.resolveWith((states) {
              return states.contains(WidgetState.selected)
                  ? TimerColors.white
                  : TimerColors.secondary;
            }),
            trackColor: WidgetStateProperty.resolveWith((states) {
              return states.contains(WidgetState.selected)
                  ? TimerColors.button
                  : TimerColors.surface;
            }),
          ),
          IconButton(
            onPressed: () => _chooseSong(timer),
            icon: const Icon(
              Icons.file_open_outlined,
              color: TimerColors.white,
            ),
            tooltip: 'Audio file',
          ),
        ],
      ),
    );
  }

  Future<void> _chooseSong(TimerController timer) async {
    final slot = await showDialog<String>(
      context: context,
      barrierColor: const Color(0xCC000000),
      builder: (context) =>
          _SongDialog(primarySet: timer.primaryAudio, restSet: timer.restAudio),
    );
    if (slot == null) return;
    await timer.pickAudio(slot);
  }

  Widget _restPanel(TimerController timer) {
    final setup = timer.restPhase == RestPhase.setup;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Column(
        children: [
          const Text(
            'SECONDARY',
            style: TextStyle(
              color: TimerColors.secondary,
              fontSize: 11,
              letterSpacing: 1.6,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          if (setup) _restWheels() else _secondaryCountdown(timer),
          const SizedBox(height: 8),
          if (setup)
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    label: 'Ignore',
                    onPressed: timer.ignoreRest,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ActionButton(
                    label: 'Reset',
                    onPressed: _zeroSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: _restStartButton()),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    label: 'Restart',
                    onPressed: timer.restartRest,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ActionButton(
                    label: 'Stop',
                    onPressed: timer.stopRest,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _restWheels() {
    return SizedBox(
      height: 112,
      child: ClipRect(
        child: Stack(
          children: [
            Row(
              children: [
                Expanded(
                  child: _wheel(
                    controller: _restHoursController!,
                    count: 24,
                    value: _restHours,
                    fontSize: 28,
                    onChanged: (value) => setState(() => _restHours = value),
                  ),
                ),
                const _Colon(size: 22),
                Expanded(
                  child: _wheel(
                    controller: _restMinutesController!,
                    count: 60,
                    value: _restMinutes,
                    fontSize: 28,
                    onChanged: (value) => setState(() => _restMinutes = value),
                  ),
                ),
                const _Colon(size: 22),
                Expanded(
                  child: _wheel(
                    controller: _restSecondsController!,
                    count: 60,
                    value: _restSeconds,
                    fontSize: 28,
                    onChanged: (value) => setState(() => _restSeconds = value),
                  ),
                ),
              ],
            ),
            const _WheelFade(top: true),
            const _WheelFade(top: false),
          ],
        ),
      ),
    );
  }

  Widget _restStartButton() {
    final totalMs = _durationMs(
      _visible(_restHoursController, _restHours, 24),
      _visible(_restMinutesController, _restMinutes, 60),
      _visible(_restSecondsController, _restSeconds, 60),
    );
    return _ActionButton(
      label: 'Start',
      primary: true,
      onPressed: totalMs == 0
          ? null
          : () => widget.controller.startRest(totalMs),
    );
  }

  Widget _secondaryCountdown(TimerController timer) {
    final ringing =
        timer.restPhase == RestPhase.finished && timer.restAlertActive;
    final fraction = timer.restTotalMs <= 0
        ? 0.0
        : (timer.restRemainingMs / timer.restTotalMs).clamp(0.0, 1.0);
    final text = formatCountdown(
      timer.restPhase == RestPhase.finished ? 0 : timer.restRemainingMs,
    );
    return Column(
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            return Opacity(
              opacity: ringing && !timer.muted
                  ? 0.45 + (0.55 * _pulse.value)
                  : 1,
              child: child,
            );
          },
          child: Text(text, style: timerDigits.copyWith(fontSize: 40)),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 2,
            backgroundColor: TimerColors.button,
            color: TimerColors.white,
          ),
        ),
      ],
    );
  }

  Widget _picker() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          height: 196,
          child: ClipRect(
            child: Stack(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _wheel(
                        controller: _hoursController!,
                        count: 24,
                        value: _hours,
                        onChanged: (value) => setState(() => _hours = value),
                      ),
                    ),
                    const _Colon(),
                    Expanded(
                      child: _wheel(
                        controller: _minutesController!,
                        count: 60,
                        value: _minutes,
                        onChanged: (value) => setState(() => _minutes = value),
                      ),
                    ),
                    const _Colon(),
                    Expanded(
                      child: _wheel(
                        controller: _secondsController!,
                        count: 60,
                        value: _seconds,
                        onChanged: (value) => setState(() => _seconds = value),
                      ),
                    ),
                  ],
                ),
                const _WheelFade(top: true),
                const _WheelFade(top: false),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Row(
          children: [
            Expanded(child: _WheelLabel('HOURS')),
            SizedBox(width: 28),
            Expanded(child: _WheelLabel('MINUTES')),
            SizedBox(width: 28),
            Expanded(child: _WheelLabel('SECONDS')),
          ],
        ),
      ],
    );
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required int value,
    required ValueChanged<int> onChanged,
    double fontSize = 40,
  }) {
    return DialColumn(
      controller: controller,
      count: count,
      value: value,
      onChanged: onChanged,
      fontSize: fontSize,
    );
  }

  Widget _presets() {
    const options = <(String, int)>[
      ('1 min', 60 * 1000),
      ('5 min', 5 * 60 * 1000),
      ('10 min', 10 * 60 * 1000),
      ('20 min', 20 * 60 * 1000),
      ('30 min', 30 * 60 * 1000),
      ('1 hour', 60 * 60 * 1000),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: SizedBox(
                  height: 36,
                  child: TextButton(
                    onPressed: () => widget.controller.start(option.$2),
                    style: TextButton.styleFrom(
                      backgroundColor: TimerColors.white,
                      foregroundColor: TimerColors.black,
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        option.$1,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _swipeUp(TimerController timer) {
    final secondary =
        timer.restPhase == RestPhase.finished && timer.restAlertActive;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: _SwipeLane(
              label: 'Repeat',
              onSwipe: secondary ? timer.restartRest : widget.controller.repeat,
            ),
          ),
          const SizedBox(width: 28),
          Expanded(
            child: _SwipeLane(
              label: 'Stop',
              onSwipe: secondary
                  ? timer.stopRest
                  : widget.controller.dismissAlert,
            ),
          ),
        ],
      ),
    );
  }

  Widget _countdown(TimerController timer) {
    final fraction = timer.totalMs <= 0
        ? 0.0
        : (timer.remainingMs / timer.totalMs).clamp(0.0, 1.0);
    final text = formatCountdown(timer.remainingMs);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 300,
          height: 300,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: fraction,
                  strokeWidth: 2.5,
                  strokeCap: StrokeCap.round,
                  backgroundColor: TimerColors.button,
                  color: TimerColors.white,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) {
                    return Opacity(
                      opacity: _primaryPulsing(timer)
                          ? 0.45 + (0.55 * _pulse.value)
                          : 1,
                      child: child,
                    );
                  },
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Semantics(
                      liveRegion: true,
                      label: 'Remaining $text',
                      child: ExcludeSemantics(
                        child: Text(
                          text,
                          style: timerDigits.copyWith(fontSize: 56),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 18,
          child: Text(
            timer.phase == TimerPhase.paused ? 'Paused' : '',
            style: const TextStyle(
              color: TimerColors.secondary,
              fontSize: 13,
              letterSpacing: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _startButton() {
    final totalMs = _durationMs(
      _visible(_hoursController, _hours, 24),
      _visible(_minutesController, _minutes, 60),
      _visible(_secondsController, _seconds, 60),
    );
    return _ActionButton(
      label: 'Start',
      primary: true,
      onPressed: totalMs == 0 ? null : () => widget.controller.start(totalMs),
    );
  }

  int _durationMs(int hours, int minutes, int seconds) {
    return (hours * 3600 + minutes * 60 + seconds) * 1000;
  }

  Widget _runButtons(TimerController timer) {
    final finished = timer.phase == TimerPhase.finished;
    final paused = timer.phase == TimerPhase.paused;
    return Row(
      children: [
        Expanded(
          child: _ActionButton(
            label: finished ? 'Repeat' : (paused ? 'Resume' : 'Pause'),
            onPressed: () {
              if (finished) {
                widget.controller.repeat();
              } else if (paused) {
                widget.controller.resume();
              } else {
                widget.controller.pause();
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionButton(
            label: 'Stop',
            onPressed: () {
              if (finished) {
                widget.controller.dismissAlert();
              } else {
                widget.controller.stop();
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionButton(
            label: finished ? 'Reset' : 'Restart',
            onPressed: () {
              if (finished) {
                widget.controller.reset();
              } else {
                widget.controller.restart();
              }
            },
          ),
        ),
      ],
    );
  }
}

class _Colon extends StatelessWidget {
  const _Colon({this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      child: Center(
        child: Text(
          ':',
          style: TextStyle(color: TimerColors.white, fontSize: size, height: 1),
        ),
      ),
    );
  }
}

class _WheelLabel extends StatelessWidget {
  const _WheelLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: TimerColors.secondary,
        fontSize: 11,
        letterSpacing: 1.6,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _WheelFade extends StatelessWidget {
  const _WheelFade({required this.top});

  final bool top;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top ? 0 : null,
      bottom: top ? null : 0,
      left: 0,
      right: 0,
      height: 52,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: const [TimerColors.black, Color(0x00000000)],
            ),
          ),
        ),
      ),
    );
  }
}

class _SongDialog extends StatelessWidget {
  const _SongDialog({required this.primarySet, required this.restSet});

  final bool primarySet;
  final bool restSet;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: TimerColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Song for',
              style: TextStyle(
                color: TimerColors.secondary,
                fontSize: 13,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            _SongRow(label: 'Main', chosen: primarySet, slot: 'primary'),
            _SongRow(label: 'Secondary', chosen: restSet, slot: 'rest'),
          ],
        ),
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.label,
    required this.chosen,
    required this.slot,
  });

  final String label;
  final bool chosen;
  final String slot;

  @override
  Widget build(BuildContext context) {
    final mark = chosen ? TimerColors.white : TimerColors.secondary;
    return InkWell(
      onTap: () => Navigator.pop(context, slot),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: TimerColors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: mark, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(
              chosen ? 'Chosen' : 'None',
              style: TextStyle(color: mark, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final background = !enabled
        ? TimerColors.surface
        : (primary ? TimerColors.white : TimerColors.button);
    final foreground = !enabled
        ? TimerColors.secondary
        : (primary ? TimerColors.black : TimerColors.white);
    return SizedBox(
      height: 56,
      width: primary ? double.infinity : null,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: TimerColors.surface,
          disabledForegroundColor: TimerColors.secondary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
        child: Text(label, maxLines: 1),
      ),
    );
  }
}

class _SwipeLane extends StatefulWidget {
  const _SwipeLane({required this.label, required this.onSwipe});

  final String label;
  final VoidCallback onSwipe;

  @override
  State<_SwipeLane> createState() => _SwipeLaneState();
}

class _SwipeLaneState extends State<_SwipeLane>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rise;
  var _drag = 0.0;

  @override
  void initState() {
    super.initState();
    _rise = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => _drag = 0,
      onVerticalDragUpdate: (details) => _drag += details.delta.dy,
      onVerticalDragEnd: (_) {
        if (_drag < -64) widget.onSwipe();
      },
      child: SizedBox(
        height: 78,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              height: 42,
              width: 36,
              child: ClipRect(
                child: AnimatedBuilder(
                  animation: _rise,
                  builder: (context, child) {
                    return Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        for (var i = 0; i < 3; i++)
                          _RisingArrow(travel: (_rise.value + i / 3) % 1),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.label,
              style: const TextStyle(
                color: TimerColors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RisingArrow extends StatelessWidget {
  const _RisingArrow({required this.travel});

  final double travel;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: Offset(0, -28 * travel),
      child: Opacity(
        opacity: (1 - travel).clamp(0.12, 1),
        child: const Icon(
          Icons.keyboard_arrow_up,
          color: TimerColors.white,
          size: 26,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'dial.dart';
import 'time_format.dart';
import 'timer_controller.dart';
import 'timer_theme.dart';

/// Power, volume up, and volume down, each mapped to one action while the
/// timer is ringing. Start secondary also stores the interval it should run.
class CustomizePage extends StatefulWidget {
  const CustomizePage({super.key, required this.controller});

  final TimerController controller;

  @override
  State<CustomizePage> createState() => _CustomizePageState();
}

class _CustomizePageState extends State<CustomizePage> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTimer);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTimer);
    super.dispose();
  }

  void _onTimer() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final timer = widget.controller;
    return Scaffold(
      backgroundColor: TimerColors.black,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back, color: TimerColors.white),
                ),
                const SizedBox(width: 4),
                const Text(
                  'Customize',
                  style: TextStyle(
                    color: TimerColors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'These run while the timer is ringing.',
              style: TextStyle(color: TimerColors.secondary, fontSize: 13),
            ),
            const SizedBox(height: 20),
            _KeyTile(
              title: 'Power',
              action: timer.powerAction,
              secondaryMs: timer.powerSecondaryMs,
              onTap: () => _edit('power'),
            ),
            _KeyTile(
              title: 'Volume up',
              action: timer.volumeUpAction,
              secondaryMs: timer.volumeUpSecondaryMs,
              onTap: () => _edit('volumeUp'),
            ),
            _KeyTile(
              title: 'Volume down',
              action: timer.volumeDownAction,
              secondaryMs: timer.volumeDownSecondaryMs,
              onTap: () => _edit('volumeDown'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(String key) async {
    final choice = await showDialog<_KeyChoice>(
      context: context,
      barrierColor: const Color(0xCC000000),
      builder: (context) => Dialog(
        backgroundColor: TimerColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: const _ActionSheet(),
      ),
    );
    if (choice == null || !mounted) return;
    await widget.controller.setKeyAction(
      key,
      choice.action,
      secondaryMs: choice.secondaryMs,
    );
  }
}

class _KeyTile extends StatelessWidget {
  const _KeyTile({
    required this.title,
    required this.action,
    required this.secondaryMs,
    required this.onTap,
  });

  final String title;
  final String action;
  final int secondaryMs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detail = action == 'start_secondary' && secondaryMs > 0
        ? '${keyActionLabel(action)}  ${formatCountdown(secondaryMs)}'
        : keyActionLabel(action);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: TimerColors.button,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: TimerColors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    detail,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: TimerColors.secondary,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyChoice {
  const _KeyChoice(this.action, {this.secondaryMs = 0});

  final String action;
  final int secondaryMs;
}

class _ActionSheet extends StatefulWidget {
  const _ActionSheet();

  @override
  State<_ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<_ActionSheet> {
  var _pickingTime = false;
  var _hours = 0;
  var _minutes = 0;
  var _seconds = 0;
  late final FixedExtentScrollController _hoursController;
  late final FixedExtentScrollController _minutesController;
  late final FixedExtentScrollController _secondsController;

  @override
  void initState() {
    super.initState();
    _hoursController = FixedExtentScrollController(keepScrollOffset: false);
    _minutesController = FixedExtentScrollController(keepScrollOffset: false);
    _secondsController = FixedExtentScrollController(keepScrollOffset: false);
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    super.dispose();
  }

  int _visible(FixedExtentScrollController controller, int stored, int count) {
    if (!controller.hasClients) return dialIndex(stored, count);
    return dialIndex(controller.selectedItem, count);
  }

  int get _totalMs {
    final hours = _visible(_hoursController, _hours, 24);
    final minutes = _visible(_minutesController, _minutes, 60);
    final seconds = _visible(_secondsController, _seconds, 60);
    return (hours * 3600 + minutes * 60 + seconds) * 1000;
  }

  void _choose(String action) {
    if (action == 'start_secondary') {
      setState(() => _pickingTime = true);
      return;
    }
    Navigator.pop(context, _KeyChoice(action));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottom),
      child: _pickingTime ? _timePicker() : _actions(),
    );
  }

  Widget _actions() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final action in keyActions)
          _SheetRow(
            label: keyActionLabel(action),
            onTap: () => _choose(action),
          ),
      ],
    );
  }

  Widget _timePicker() {
    final totalMs = _totalMs;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Secondary time',
          style: TextStyle(
            color: TimerColors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'This interval starts when the button is pressed.',
          style: TextStyle(color: TimerColors.secondary, fontSize: 13),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 112,
          child: Row(
            children: [
              Expanded(
                child: DialColumn(
                  controller: _hoursController,
                  count: 24,
                  value: _hours,
                  fontSize: 28,
                  onChanged: (value) => setState(() => _hours = value),
                ),
              ),
              const Text(
                ':',
                style: TextStyle(color: TimerColors.white, fontSize: 22),
              ),
              Expanded(
                child: DialColumn(
                  controller: _minutesController,
                  count: 60,
                  value: _minutes,
                  fontSize: 28,
                  onChanged: (value) => setState(() => _minutes = value),
                ),
              ),
              const Text(
                ':',
                style: TextStyle(color: TimerColors.white, fontSize: 22),
              ),
              Expanded(
                child: DialColumn(
                  controller: _secondsController,
                  count: 60,
                  value: _seconds,
                  fontSize: 28,
                  onChanged: (value) => setState(() => _seconds = value),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: TextButton(
            onPressed: totalMs == 0
                ? null
                : () => Navigator.pop(
                    context,
                    _KeyChoice('start_secondary', secondaryMs: totalMs),
                  ),
            style: TextButton.styleFrom(
              backgroundColor: totalMs == 0
                  ? TimerColors.button
                  : TimerColors.white,
              foregroundColor: TimerColors.black,
              disabledForegroundColor: TimerColors.secondary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text(
              'Use this time',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
          label,
          style: const TextStyle(color: TimerColors.white, fontSize: 16),
        ),
      ),
    );
  }
}

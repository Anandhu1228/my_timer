import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'timer_theme.dart';

/// Maps any scroll index onto `0 .. count - 1`, including indexes above the
/// last value and below zero. Dart's `%` keeps the sign of the dividend, so a
/// negative index has to be shifted back into range.
int dialIndex(int index, int count) {
  final wrapped = index % count;
  return wrapped < 0 ? wrapped + count : wrapped;
}

/// One looping hour, minute, or second column.
class DialColumn extends StatelessWidget {
  const DialColumn({
    super.key,
    required this.controller,
    required this.count,
    required this.value,
    required this.onChanged,
    this.fontSize = 40,
  });

  final FixedExtentScrollController controller;
  final int count;
  final int value;
  final ValueChanged<int> onChanged;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: fontSize >= 40 ? 64 : 44,
      diameterRatio: 3,
      perspective: 0.0008,
      squeeze: 1.05,
      physics: const FixedExtentScrollPhysics(),
      overAndUnderCenterOpacity: 0.28,
      onSelectedItemChanged: (index) {
        if (index == value) return;
        HapticFeedback.selectionClick();
        onChanged(index);
      },
      childDelegate: LoopingDialDelegate(count: count, fontSize: fontSize),
    );
  }
}

/// The same 00–23 or 00–59 labels, repeated in both directions.
///
/// [estimatedChildCount] stays null so the scroll range is unbounded. Only the
/// labels that are on screen are built.
class LoopingDialDelegate extends ListWheelChildDelegate {
  LoopingDialDelegate({required this.count, required this.fontSize});

  final int count;
  final double fontSize;

  @override
  int? get estimatedChildCount => null;

  @override
  int trueIndexOf(int index) => dialIndex(index, count);

  @override
  Widget? build(BuildContext context, int index) {
    final value = dialIndex(index, count);
    return Center(
      child: Text(
        value.toString().padLeft(2, '0'),
        style: timerDigits.copyWith(fontSize: fontSize),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant LoopingDialDelegate oldDelegate) {
    return count != oldDelegate.count || fontSize != oldDelegate.fontSize;
  }
}

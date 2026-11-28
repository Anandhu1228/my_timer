import 'package:flutter/material.dart';

/// Monochrome AMOLED palette. Nothing else is used in the UI.
abstract final class TimerColors {
  static const black = Color(0xFF000000);
  static const surface = Color(0xFF1C1C1E);
  static const button = Color(0xFF2C2C2E);
  static const white = Color(0xFFFFFFFF);
  static const secondary = Color(0xFF8E8E93);
}

const timerDigits = TextStyle(
  color: TimerColors.white,
  fontFamily: 'monospace',
  fontWeight: FontWeight.w500,
  fontFeatures: [FontFeature.tabularFigures()],
  height: 1,
);

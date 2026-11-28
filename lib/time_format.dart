/// Whole seconds still left, rounded up so each second stays on screen
/// until it has fully elapsed. Zero stays zero.
int countdownSeconds(int milliseconds) {
  if (milliseconds <= 0) return 0;
  return (milliseconds + 999) ~/ 1000;
}

/// `HH:MM:SS` from a remaining duration. Hours are unclamped so a restored
/// value still renders, but the picker only produces 00:00:00–23:59:59.
String formatCountdown(int milliseconds) {
  final totalSeconds = countdownSeconds(milliseconds);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

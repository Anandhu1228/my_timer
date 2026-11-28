import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer_app/time_format.dart';
import 'package:timer_app/timer_controller.dart';
import 'package:timer_app/timer_page.dart';

void main() {
  test('rounds the visible second up until it has fully elapsed', () {
    expect(formatCountdown(0), '00:00:00');
    expect(formatCountdown(1), '00:00:01');
    expect(formatCountdown(1000), '00:00:01');
    expect(formatCountdown(1001), '00:00:02');
    expect(formatCountdown(59000), '00:00:59');
    expect(formatCountdown(59001), '00:01:00');
    expect(formatCountdown(60000), '00:01:00');
    expect(formatCountdown(3599000), '00:59:59');
    expect(formatCountdown(3599001), '01:00:00');
    expect(formatCountdown(3600000), '01:00:00');
    expect(formatCountdown(86399000), '23:59:59');
  });

  testWidgets('Start is disabled when the wheel is 00:00:00', (tester) async {
    final controller = TimerController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: TimerPage(controller: controller)),
    );
    await tester.pump();
    await tester.pump();

    final start = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Start'),
    );
    expect(start.onPressed, isNull);
    expect(find.text('Pause'), findsNothing);
    expect(find.text('HOURS'), findsOneWidget);
  });

  testWidgets('scrolling up from 00 wraps to the last value', (tester) async {
    final controller = TimerController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: TimerPage(controller: controller)),
    );
    await tester.pump();
    await tester.pump();

    await tester.drag(
      find.byType(ListWheelScrollView).at(2),
      const Offset(0, 70),
    );
    await tester.pumpAndSettle();

    final start = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Start'),
    );
    expect(start.onPressed, isNotNull);
    expect(find.text('59'), findsWidgets);
  });
}

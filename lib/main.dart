import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'timer_controller.dart';
import 'timer_page.dart';
import 'timer_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: TimerColors.black,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: TimerColors.black,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const TimerApp());
}

class TimerApp extends StatefulWidget {
  const TimerApp({super.key});

  @override
  State<TimerApp> createState() => _TimerAppState();
}

class _TimerAppState extends State<TimerApp> {
  final TimerController _controller = TimerController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'my_timer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: TimerColors.black,
        splashColor: TimerColors.white.withValues(alpha: 0.08),
        highlightColor: TimerColors.white.withValues(alpha: 0.04),
        colorScheme: const ColorScheme.dark(
          surface: TimerColors.surface,
          primary: TimerColors.white,
          onPrimary: TimerColors.black,
          secondary: TimerColors.secondary,
        ),
      ),
      home: TimerPage(controller: _controller),
    );
  }
}

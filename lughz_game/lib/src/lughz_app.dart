import 'package:flutter/material.dart';
import 'theme.dart';
import 'screens/shell_screen.dart';

class LughzApp extends StatelessWidget {
  const LughzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'لُغز',
      debugShowCheckedModeBanner: false,
      theme: LughzTheme.dark(),
      locale: const Locale('ar'),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const ShellScreen(),
    );
  }
}

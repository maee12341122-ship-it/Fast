import 'package:flutter/material.dart';
import 'theme.dart';
import 'screens/intro_screen.dart';
import 'services/sync_service.dart';

class LughzApp extends StatefulWidget {
  const LughzApp({super.key});
  @override
  State<LughzApp> createState() => _LughzAppState();
}

class _LughzAppState extends State<LughzApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _trySync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _trySync();
  }

  Future<void> _trySync() async {
    try {
      await SyncService().syncPending();
    } catch (_) {/* Offline use is unaffected. */}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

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
      home: const IntroScreen(),
    );
  }
}

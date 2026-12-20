import 'package:flutter/material.dart';

import 'screens/intro_screen.dart';
import 'services/cloud_service.dart';
import 'services/sync_service.dart';
import 'theme.dart';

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
    // Initial sync is started by main() only after Supabase initialization.
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _trySync();
    }
  }

  Future<void> _trySync() async {
    if (!CloudService.initialized) return;

    try {
      await SyncService().syncPending();
    } catch (error, stack) {
      debugPrint('RESUME SYNC ERROR: $error');
      debugPrintStack(stackTrace: stack);
      // Local/offline play remains available when the network is unavailable.
    }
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

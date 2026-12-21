import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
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
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CloudService.authRevisionNotifier.addListener(_trySync);
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((result) => result != ConnectivityResult.none)) _trySync();
    });
    // main() starts the first sync only after the optional cloud service is ready.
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
    CloudService.authRevisionNotifier.removeListener(_trySync);
    _connectivitySubscription?.cancel();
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

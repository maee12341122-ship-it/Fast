import 'package:flutter/material.dart';
import 'src/lughz_app.dart';
import 'src/services/cloud_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await CloudService.initialize();
    // Restores the admin state of an already signed-in account.
    await CloudService.refreshAdminStatus();
  } catch (_) {
    // Preserve local play even when cloud configuration is invalid.
  }
  runApp(const LughzApp());
}

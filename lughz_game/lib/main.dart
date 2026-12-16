import 'package:flutter/material.dart';
import 'src/lughz_app.dart';
import 'src/services/cloud_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await CloudService.initialize();
  runApp(const LughzApp());
}

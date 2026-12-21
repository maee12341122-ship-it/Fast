import 'package:flutter/material.dart';
import '../services/cloud_service.dart';
import 'admin_screen.dart';

/// Server-gated entry point for the management area.
/// Email OTP is completed through the regular account sign-in flow; this widget
/// never exposes an admin login prompt or admin metadata to ordinary players.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  bool _checking = true;
  bool _allowed = false;

  @override
  void initState() {
    super.initState();
    CloudService.adminNotifier.addListener(_refreshFromNotifier);
    _verifyAccess();
  }

  @override
  void dispose() {
    CloudService.adminNotifier.removeListener(_refreshFromNotifier);
    super.dispose();
  }

  void _refreshFromNotifier() {
    if (!mounted) return;
    final permitted = CloudService.currentUser != null && CloudService.isAdmin;
    setState(() => _allowed = permitted);
  }

  Future<void> _verifyAccess() async {
    var permitted = false;
    if (CloudService.currentUser != null) {
      permitted = await CloudService.refreshAdminStatus();
    }
    if (!mounted) return;
    setState(() {
      _allowed = permitted && CloudService.isAdmin;
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!_allowed || !CloudService.isAdmin) {
      return const SizedBox.shrink();
    }
    return const AdminScreen();
  }
}

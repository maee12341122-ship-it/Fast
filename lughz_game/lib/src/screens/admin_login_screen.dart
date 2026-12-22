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
  String _message = 'جارٍ التحقق من صلاحية الإدارة...';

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
    setState(() {
      _allowed = permitted;
      if (permitted) _message = '';
    });
  }

  Future<void> _verifyAccess() async {
    if (mounted) setState(() { _checking = true; });
    var permitted = false;
    if (CloudService.currentUser != null) {
      permitted = await CloudService.refreshAdminStatus();
    } else {
      CloudService.adminStatusMessage =
          'سجّل الدخول من صفحة حسابي بالبريد الإلكتروني المعتمد للمشرف.';
    }
    if (!mounted) return;
    setState(() {
      _allowed = permitted && CloudService.isAdmin;
      _checking = false;
      _message = permitted && CloudService.isAdmin
          ? ''
          : CloudService.adminStatusMessage;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!_allowed || !CloudService.isAdmin) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.admin_panel_settings_outlined, size: 48),
                    const SizedBox(height: 12),
                    const Text('تعذر فتح لوحة الإدارة',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    Text(_message.isEmpty
                        ? 'تحقق من تسجيل الدخول واعتماد البريد كمشرف.'
                        : _message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _checking ? null : _verifyAccess,
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة التحقق'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return const AdminScreen();
  }
}

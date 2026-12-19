import 'package:flutter/material.dart';
import '../services/cloud_service.dart';
import '../theme.dart';
import 'admin_screen.dart';

/// Dedicated sign-in page for administrators. The person signs in with an
/// email code (the same passwordless flow players use); the server then checks
/// the confirmed email against its admin allow-list.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});
  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String _message = '';

  @override
  void initState() {
    super.initState();
    CloudService.adminNotifier.addListener(_onAdminChanged);
    if (CloudService.currentUser != null) CloudService.refreshAdminStatus();
  }

  @override
  void dispose() {
    CloudService.adminNotifier.removeListener(_onAdminChanged);
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _onAdminChanged() {
    if (mounted) setState(() {});
  }

  bool get _validEmail {
    final value = _email.text.trim();
    return value.contains('@') && value.contains('.') && value.length >= 6;
  }

  Future<void> _sendCode() async {
    if (!_validEmail) {
      setState(() => _message = 'اكتب بريداً إلكترونياً صحيحاً.');
      return;
    }
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      await CloudService.sendEmailCode(_email.text);
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _message = 'أرسلنا رمز الدخول إلى بريدك.';
      });
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر إرسال الرمز: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_code.text.trim().length < 6) {
      setState(() => _message = 'اكتب الرمز المرسل إلى بريدك.');
      return;
    }
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      await CloudService.verifyEmailCode(_email.text, _code.text);
      final admin = await CloudService.refreshAdminStatus();
      if (!mounted) return;
      setState(() => _message = admin
          ? ''
          : 'تم تسجيل الدخول، لكن هذا البريد غير مخوّل بصلاحية الإدارة.');
    } catch (e) {
      if (mounted) setState(() => _message = 'رمز غير صحيح أو منتهي: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await CloudService.signOut();
    if (!mounted) return;
    setState(() {
      _codeSent = false;
      _code.clear();
      _message = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = CloudService.currentUser;
    final isAdmin = CloudService.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('دخول المشرف')),
      body: SafeArea(
          child: !CloudService.initialized
              ? const Center(
                  child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                      'الاتصال السحابي غير مُعد في هذه النسخة، لذلك لا يمكن الدخول كمشرف.',
                      textAlign: TextAlign.center),
                ))
              : user != null && isAdmin
                  ? const AdminScreen()
                  : ListView(padding: const EdgeInsets.all(22), children: [
                      const Icon(Icons.admin_panel_settings,
                          size: 68, color: LughzTheme.gold),
                      const SizedBox(height: 10),
                      const Text('لوحة إدارة LUGHZ',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 26, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 6),
                      const Text(
                          'يُعرَّف المشرف من خلال بريده الإلكتروني المؤكد برمز الدخول.',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(color: LughzTheme.muted, height: 1.6)),
                      const SizedBox(height: 22),
                      if (user == null) ...[
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textDirection: TextDirection.ltr,
                          enabled: !_codeSent && !_busy,
                          decoration: const InputDecoration(
                              labelText: 'البريد الإلكتروني للمشرف',
                              prefixIcon: Icon(Icons.email_outlined)),
                        ),
                        if (_codeSent) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _code,
                            keyboardType: TextInputType.number,
                            textDirection: TextDirection.ltr,
                            decoration: const InputDecoration(
                                labelText: 'رمز الدخول',
                                prefixIcon: Icon(Icons.pin_outlined)),
                          ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed:
                              _busy ? null : (_codeSent ? _verify : _sendCode),
                          icon: Icon(_codeSent ? Icons.login : Icons.send),
                          label: Text(_busy
                              ? 'لحظة...'
                              : (_codeSent
                                  ? 'تأكيد الدخول'
                                  : 'إرسال رمز الدخول')),
                        ),
                        if (_codeSent)
                          TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                        _codeSent = false;
                                        _code.clear();
                                        _message = '';
                                      }),
                              child: const Text('تغيير البريد')),
                      ] else ...[
                        Card(
                            child: ListTile(
                          leading:
                              const Icon(Icons.person, color: LughzTheme.mint),
                          title: Text(user.email ?? 'حساب بلا بريد'),
                          subtitle: const Text(
                              'هذا الحساب غير مخوّل بصلاحية الإدارة.'),
                        )),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                            onPressed: () => CloudService.refreshAdminStatus(),
                            icon: const Icon(Icons.refresh),
                            label: const Text('إعادة التحقق')),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                            onPressed: _signOut,
                            icon: const Icon(Icons.logout),
                            label: const Text('تسجيل الخروج وتجربة بريد آخر')),
                      ],
                      if (_message.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Text(_message,
                                textAlign: TextAlign.center,
                                style:
                                    const TextStyle(color: LughzTheme.gold))),
                    ])),
    );
  }
}

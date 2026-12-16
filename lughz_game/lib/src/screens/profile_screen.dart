import 'package:flutter/material.dart';
import '../content.dart';
import '../services/progress_service.dart';
import '../theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final service = ProgressService();
  int coins = 30;
  Set<String> completed = {};
  @override
  void initState() { super.initState(); load(); }
  Future<void> load() async {
    final c = await service.coins();
    final d = await service.completed();
    if (mounted) setState(() { coins = c; completed = d; });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('ملفي', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: LughzTheme.panel, borderRadius: BorderRadius.circular(25)),
          child: Column(children: [
            const CircleAvatar(radius: 38, backgroundColor: Color(0xFF315B58), child: Icon(Icons.psychology_alt, size: 42, color: LughzTheme.mint)),
            const SizedBox(height: 12),
            const Text('مستكشف جديد', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const Text('رحلتك تصنع قصتك', style: TextStyle(color: LughzTheme.muted)),
            const SizedBox(height: 20),
            Row(children: [
              _stat('${completed.length}', 'مراحل'),
              _stat('$coins', 'عملات'),
              _stat('${completed.length * 3}', 'نجوم تقريبية'),
            ]),
          ]),
        ),
        const SizedBox(height: 20),
        const Text('إعدادات التجربة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        const Card(child: SwitchListTile(value: true, onChanged: null, title: Text('الوضع الليلي'), subtitle: Text('ألوان هادئة للعب الطويل'))),
        Card(child: ListTile(leading: const Icon(Icons.cloud_sync_outlined), title: const Text('المزامنة السحابية'), subtitle: const Text('تحتاج إعداد حساب Supabase قبل تفعيلها'))),
        Card(child: ListTile(leading: const Icon(Icons.info_outline), title: const Text('عن لُغز'), subtitle: const Text('نسخة تأسيسية قابلة للتوسع — 1.0.0'))),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            await service.resetForTesting();
            await load();
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تصفير تقدم هذا الجهاز للتجربة.')));
          },
          icon: const Icon(Icons.restart_alt),
          label: const Text('تصفير التقدم التجريبي'),
        ),
      ],
    );
  }

  Widget _stat(String value, String label) => Expanded(child: Column(children: [
    Text(value, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: LughzTheme.gold)),
    Text(label, style: const TextStyle(color: LughzTheme.muted, fontSize: 12)),
  ]));
}

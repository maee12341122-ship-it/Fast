import 'dart:async';
import 'package:flutter/material.dart';
import '../services/daily_service.dart';
import '../theme.dart';

class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key});
  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  late Timer timer;
  Duration remaining = DailyService.remaining();
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => remaining = DailyService.remaining());
    });
  }
  @override
  void dispose() { timer.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('مهمات اليوم', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        const Text('تحديات قصيرة تكسر الروتين وتنعش التفكير.', style: TextStyle(color: LughzTheme.muted)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(23),
            gradient: const LinearGradient(colors: [Color(0xFF5B4A37), Color(0xFF283541)]),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('⏳  يتجدد التحدي بعد', style: TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(DailyService.format(remaining), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 2)),
            const Text('التوقيت حسب ساعة جهازك في هذه النسخة التجريبية.', style: TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
        const SizedBox(height: 20),
        _mission(Icons.extension_rounded, 'حل 3 ألغاز', 'أكمل ثلاث مراحل اليوم', '0 / 3', 0.0, LughzTheme.mint),
        _mission(Icons.lightbulb_outline, 'فكر دون مساعدة', 'حل لغزًا دون استخدام تلميح', '0 / 1', 0.0, LughzTheme.gold),
        _mission(Icons.explore_outlined, 'اكتشف عالمًا', 'افتح عالمًا جديدًا', '0 / 1', 0.0, LughzTheme.coral),
        const SizedBox(height: 14),
        const Text('أحداث قادمة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        const Card(child: ListTile(leading: Text('⚡', style: TextStyle(fontSize: 27)), title: Text('ساعة التركيز'), subtitle: Text('تحدي سرعة أسبوعي — قيد التجهيز'), trailing: Icon(Icons.lock_outline))),
        const Card(child: ListTile(leading: Text('🏅', style: TextStyle(fontSize: 27)), title: Text('بطولة العقول'), subtitle: Text('منافسة أصحاب أعلى النقاط — قيد التجهيز'), trailing: Icon(Icons.lock_outline))),
      ],
    );
  }

  Widget _mission(IconData icon, String title, String desc, String count, double value, Color color) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(children: [
          CircleAvatar(backgroundColor: color.withOpacity(.15), child: Icon(icon, color: color)),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(desc, style: const TextStyle(color: LughzTheme.muted, fontSize: 12)),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: value, backgroundColor: Colors.white10, color: color),
          ])),
          const SizedBox(width: 10),
          Text(count, style: const TextStyle(color: LughzTheme.muted, fontSize: 12)),
        ]),
      ),
    );
  }
}

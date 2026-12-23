# تركيب تحديث LUGHZ 2.8.2+16 — الحزمة الكاملة

## ما الذي تسلّمه هذه الحزمة؟

هذا ZIP يحتوي مستودع المشروع كاملًا، وليس مجموعة snippets. افتح مجلد `LUGHZ-main` وستجد داخله ملف `codemagic.yaml` ومجلد `lughz_game` ومحتويات المشروع الأخرى.

## التثبيت

1. احتفظ بنسخة احتياطية من مستودع GitHub الحالي.
2. ارفع كامل محتويات `LUGHZ-main` إلى جذر المستودع نفسه والفرع نفسه، مع استبدال الملفات القديمة.
3. لا ترفع ملف `lughz_game/android/local.properties` من جهاز تطويرك؛ هذا الملف محلي ويجب أن يُنشأ من Codemagic وقت البناء.
4. تأكد من متغيرات Codemagic في مجموعة `LUGHZ`: `SUPABASE_URL` و`SUPABASE_PUBLISHABLE_KEY`، ومن إعداد Android signing الحالي `fast_delivery_upload`.
5. شغّل Workflow `lughz_android` وانتظر نتيجة Analyze وTests وAPK وAAB في نفس السجل.

## قاعدة البيانات

لا تنفّذ SQL لهذا التحديث. ترحيل 019 مطبق بالفعل بحسب تأكيدك. لا تعِد تشغيل migrations 001–019، ولا تفتح `supabase/operations/manual_player_data_reset.sql` للتنفيذ؛ قد يحذف هذا الملف بيانات لاعبين وهو غير مطلوب.

## الملفات الأهم التي تغيرت

- `lib/src/screens/live_match_screen.dart`: استعادة حالة المباراة والإجابات المحتسبة من الخادم.
- `lib/src/screens/competition_screen.dart`: ترتيب اللاعب العالمي، ترتيب المواسم، المطالبة بالمكافآت، ونتائج الفعاليات.
- `lib/src/screens/admin_screen.dart`: ضبط شرائح جوائز المواسم وإقفال الموسم.
- `lib/src/services/progress_service.dart`: ترحيل بيانات الضيف القديمة دون حذفها، وتوحيد اليوم/الأسبوع على توقيت اليمن.
- `lib/src/services/player_data_reset_service.dart` و`lib/main.dart`: تعطيل إعادة ضبط بيانات اللاعب عند التشغيل.
- `lib/src/services/rewarded_hint_ads.dart`: انتظار تأكيد مكافأة الإعلان من AdMob SSV للحساب المسجل.
- `test/progress_account_scope_test.dart` و`tool/validate_lughz_012.py`: اختبارات وفحوصات حماية التقدم والوظائف الجديدة.
- `pubspec.yaml`: الإصدار `2.8.2+16`.

## ملاحظة الاختبار

نجح الفحص الساكن المضمّن: 66/66. لم تتوفر Flutter/Dart SDK في بيئة الإعداد؛ لذلك يجب اعتبار نجاح Codemagic في analyze/test/build شرطًا قبل النشر. لا أصف هذه النسخة بأنها مختبرة إنتاجيًا قبل إجراء الاختبار الفعلي.

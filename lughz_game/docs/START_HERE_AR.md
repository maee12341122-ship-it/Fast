# ابدأ من هنا — LUGHZ 2.8.4+18

## 1. رفع المشروع

هذا التسليم ZIP كامل للمستودع. فك الضغط، ثم ارفع كامل محتويات `LUGHZ-main` إلى جذر مستودع GitHub الحالي والفرع نفسه، مع استبدال ملفات المصدر القديمة. لا ترفع ملف `android/local.properties` من جهازك؛ Codemagic ينشئه وقت البناء.

## 2. Codemagic

تأكد من وجود متغيرات المجموعة `LUGHZ`:

- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`

وتأكد من ربط إعداد توقيع Android الحالي `fast_delivery_upload`. شغّل Workflow `lughz_android` وتحقق من نجاح Analyze وRun Flutter Tests وBuild Android APK وBuild Android App Bundle.

## 3. قاعدة البيانات

**لا تنفّذ SQL لهذا التحديث.** migration 019 مطبقة بالفعل بحسب تأكيدك. لا تعِد تشغيل migrations 001–019 ولا تنفّذ `supabase/operations/manual_player_data_reset.sql`؛ الأخير قد يحذف سجلات اللاعبين وليس جزءًا من التحديث.

## 4. إعداد موسم جديد

من لوحة الإدارة أنشئ الموسم كمسودة، ثم اضبط شرائح المكافآت الخمس. بعد ذلك انشر الموسم. وبعد تاريخ النهاية استخدم «إقفال وإعلان النتائج». بعد الإقفال يظهر ترتيب الموسم للاعبين ويمكنهم المطالبة بمكافآتهم من الخادم مرة واحدة.

قيم المكافآت الافتراضية قابلة للتعديل من الشاشة: المركز الأول، المركزان 2–3، المراكز 4–10، والمراكز 11–50، والمراكز 51–100.

## 5. التحقق المحلي الاختياري

داخل `lughz_game` شغّل:

```bash
python3 tool/validate_release.py
python3 tool/validate_catalogue_data.py
flutter pub get
flutter analyze
flutter test
```

الفحص الساكن اجتاز 66/66، كما اجتاز الكتالوج. لم تتوفر Flutter/Dart SDK في بيئة إعداد الحزمة، لذا لم نشغّل `flutter analyze` أو `flutter test` أو نبني APK/AAB هنا.

## 6. النطاق المعروف

Workflow المرفق حاليًا Android فقط. لم يتم إنشاء iOS/Web project scaffolding أو إجراء اختبار حي بحسابين على Supabase أو اختبار production callback من AdMob. نفّذ اختبارات Codemagic والتجارب الفعلية قبل النشر العام.

حزمة ملفات LUGHZ المعدّلة — الإصدار 2.8.3+17

مهم: هذه الحزمة تحتوي على الملفات الكاملة المعدّلة فقط، وليست المشروع كاملاً.

طريقة الرفع من الجوال:
1) فك ضغط الحزمة على الهاتف.
2) افتح مجلد الحزمة، ثم ارفع كل ملف إلى المسار نفسه داخل مستودع GitHub، واختر استبدال الملف الموجود عند تطابق المسار.
3) لا ترفع هذا الملف الإرشادي إلى المستودع.
4) احذف الملف القديم التالي من مستودع GitHub لأنه يحتوي مسار Flutter محلياً خاصاً بجهاز Windows:
   lughz_game/android/local.properties
   افتح الملف في GitHub واختر Delete this file ثم Commit changes. ملف .gitignore الجديد لا يحذف الملف القديم تلقائياً لأنه كان متتبعاً بالفعل.
5) بعد رفع الملفات، افتح ملف قاعدة البيانات:
   lughz_game/supabase/migrations/020_competition_player_names_secure.sql
   انسخ محتواه إلى Supabase SQL Editor ونفّذه مرة واحدة فقط، بعد نسخة احتياطية والتأكد أن migrations من 001 إلى 019 مطبقة بالفعل. لا تعِد تشغيله إذا كان قد طُبق مسبقاً.
6) شغّل Workflow باسم LUGHZ Android 2.8.3+17 في Codemagic. لا تنشر التطبيق حتى تنجح اختبارات Analyze وTests والبناء.

الملفات التي يجب رفعها إلى GitHub بمساراتها كما هي:
- codemagic.yaml
- lughz_game/.gitignore  (ملف جديد)
- lughz_game/README.md
- lughz_game/codemagic.yaml
- lughz_game/docs/BUILD_AND_PUBLISH_AR.md
- lughz_game/lib/src/screens/competition_screen.dart
- lughz_game/lib/src/services/player_data_reset_service.dart
- lughz_game/lib/src/services/remote_content_service.dart
- lughz_game/supabase/migrations/020_competition_player_names_secure.sql

ملخص التعديلات:
- منع قراءة أسماء لاعبين آخرين مباشرة من جدول profiles في شاشة المنافسات، واستخدام RPC محدودة الأسماء والصلاحيات.
- تمكين عرض أسماء أصحاب النتائج في قوائم المواسم المنشورة.
- تحميل مراحل المحتوى السحابي على صفحات من 500 صف بدلاً من استعلام واحد قد يتأثر بحدود PostgREST.
- تعديل shim خدمة تصفير بيانات اللاعب ليشير إلى عدم تنفيذ أي تصفير، مع عدم لمس بيانات اللاعب.
- توحيد أسماء Workflow وتوثيق الإصدار والترحيل المطلوب، وإضافة .gitignore في مجلد تطبيق Flutter.

التحقق المنفذ هنا:
- فحص LUGHZ الساكن: 66/66 ناجح.
- فحص بيانات الكتالوج: ناجح (20 عالماً، 50 مرحلة لكل عالم).
- ملفات YAML: اجتازت التحليل.
- لم يتوفر Flutter/Dart SDK في بيئة العمل؛ لذلك لم يتم تشغيل flutter analyze أو flutter test أو بناء APK/AAB.

# تركيب تحديث LUGHZ المدمج

1. فك ضغط ZIP فوق مجلد المشروع الحالي، ووافق على استبدال الملفات.
2. ارفع الملفات إلى GitHub.
3. تأكد أن مجموعة متغيرات Codemagic اسمها `LUGHZ` وتحتوي `SUPABASE_URL` و`SUPABASE_PUBLISHABLE_KEY`.
4. طبّق ترحيل قاعدة البيانات `supabase/migrations/011_concise_stage_prompts.sql` مرة واحدة من Supabase SQL Editor إذا لم تكن طبقته من قبل.
5. شغّل Workflow `lughz_android` ثم اختبر APK على الهاتف.

## الملفات الجديدة أو المعدّلة المهمة في هذا التحديث

- `lib/src/screens/shell_screen.dart`: يحتفظ بالصفحات داخل IndexedStack ويثبت خلفية الجسم لمنع الشاشة الفارغة/الرمادية وقت التنقل.
- `lib/src/services/cloud_service.dart`: يميّز مفتاح Supabase العام عن المفتاح السري ويعرض تشخيص Invalid API key.
- `lib/src/screens/profile_screen.dart`: يعرض مشكلة إعداد المفتاح قبل محاولة الإرسال.
- `codemagic.yaml`: يستورد مجموعة LUGHZ ويتحقق من نوع المفتاح قبل البناء.
- `pubspec.yaml`: الإصدار `2.8.1+15` لتمكين تثبيت التحديث فوق build 14.
- `test/shell_navigation_test.dart`: اختبار تبديل صفحات التبويب.
- `test/cloud_service_config_test.dart`: اختبارات صيغة مفاتيح Supabase.

تتضمن الحزمة أيضًا تحسينات الأسئلة المختصرة والمحاولات الثلاث والمؤقت، وإصلاحات صندوق الإشعارات والصوت الهادئ السابقة.

# LUGHZ

لعبة ألغاز وذكاء عربية مبنية باستخدام Flutter، مع وضع لعب Offline وأساس خدمات Online عبر Supabase.

اقرأ دليل التشغيل والتسليم العربي في [`docs/RELEASE_HANDOFF_AR.md`](docs/RELEASE_HANDOFF_AR.md)، وسجل التغييرات في [`docs/PHASE_3_CHANGELOG_AR.md`](docs/PHASE_3_CHANGELOG_AR.md).

## التقنيات

- Flutter / Dart
- SharedPreferences للتقدم المحلي وقائمة المزامنة
- Supabase Auth / PostgreSQL / RPC للخدمات السحابية
- Codemagic لبناء Android وWeb وiOS

## المحتوى الحالي

10 عوالم، 70 مرحلة، و16 تصنيفاً للألغاز، مع فتح تدريجي للعوالم والمراحل، وشارات إنجاز، وتبويب إدارة لنشر المواسم والفعاليات. اللعبة قابلة للتوسع، لكن الأعداد أعلاه تصف المحتوى الموجود في هذه الحزمة فقط.

## إعداد Supabase

نفّذ ملفات `supabase/migrations` بترتيب 001 ثم 002 ثم 003. لا تستخدم `service_role` داخل التطبيق. إعداد متغيرات Codemagic وقالب Email OTP موضح في دليل التسليم.

## أوامر التحقق

```bash
flutter pub get
flutter analyze
flutter test
```

لم يتم تأكيد نجاح البناء ضمن بيئة إنشاء هذا الأرشيف؛ شغّل الأوامر أعلاه في بيئة Flutter قبل النشر.


## المرحلة 4
راجع `docs/PHASE_4_CHANGELOG_AR.md` (ما الجديد)، و`docs/ADMIN_SETUP_AR.md` (إعداد المشرف بالبريد)، و`docs/BUILD_AND_PUBLISH_AR.md` (الفحص والنشر وما تبقى).

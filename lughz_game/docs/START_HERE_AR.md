> **الحالة الحالية — LUGHZ 2.8.1+15 / ترقية 012**  
> هذه الفقرة تتقدم على أي تعليمات أقدم أدناه. قبل قاعدة البيانات اقرأ `docs/IMPLEMENTATION_012_AR.md`، ولا تنفّذ ملفات `001–011` مرة أخرى. الترحيل الجديد هو `supabase/migrations/012_progress_economy_hints_competition_admin.sql`، ويجب التأكد من سجل الترحيلات الحقيقي وتجربته على staging أولًا.  
> الفحص الساكن الحالي: `python3 tool/validate_release.py` و`python3 tool/validate_catalogue_data.py`. ثم على جهاز مثبت عليه Flutter/Dart نفّذ `flutter pub get` و`dart format lib test tool` و`flutter analyze` و`flutter test` وابنِ APK/AAB. هذه الحزمة لم تخضع بعد لهذه الخطوات لعدم توفر SDK في بيئة إعدادها.  
> التلميح الأول يستهلك قلبًا، والثاني يحتاج مكافأة Rewarded Ad موثّقة عبر AdMob SSV؛ لا توجد مكافآت عملات للمرحلة الفردية. تفاصيل إعداد المالك وAdMob والقيود المعروفة في `docs/IMPLEMENTATION_012_AR.md`.  

---

# LUGHZ 2.6.0 — ابدأ من هنا

## الإعدادات المعتمدة
- تنويع المراحل: Balanced؛ توزيع الكتالوج ومعرّفاته محفوظان دون تبديل محتوى مراحل مكتملة.
- التحدي: Hard؛ مؤقت اختياري افتراضي من 3 إلى 2 دقيقة بحسب درجة المرحلة. انتهاء الوقت لا يمنع الحل ولا يمسح التقدم، لكنه يلغي نجمة السرعة.
- المنافسات: Both؛ الترتيب العالمي وترتيب الأصدقاء المقبولين، مع طلبات الصداقة ودعوات التحدي الحالية.

## ما في المشروع
- 20 عالماً × 50 مرحلة = 1,000 مرحلة، مع 20 نمط ألغاز.
- 133 معرّفاً قديماً محفوظاً و867 مرحلة جديدة بمعرّفات منفصلة.
- حفظ محلي، وعملات وXP ونجوم وسلاسل ومهمات وإنجازات.
- تسجيل دخول بالبريد وOTP، مزامنة وترتيب عالمي ومحرر محتوى للمشرف بعد إعداد Supabase.
- الأطلس التفاعلي في الرئيسية وفي قسم الرحلة؛ يمثل الوجهات العشرين المتوفرة في كتالوج اللعبة. العلامات تقريبية وأشكال القارات فنية، وليست خريطة سياسية أو تغطية لكل دول العالم.
- تحدي اليوم قابل للتشغيل من الرئيسية ومن صفحة المهمات.

## خطوات التشغيل المحلية

1. فك ملف ZIP وافتح مجلد `LUGHZ` في VS Code أو Android Studio.
2. ثبّت Flutter SDK المتوافق مع قيد Dart في `pubspec.yaml`، وثبّت Android SDK عند استهداف Android.
3. من الطرفية داخل مجلد المشروع شغّل:

```bash
python3 tool/validate_release.py
python3 tool/validate_catalogue_data.py
flutter pub get
dart format lib test tool
flutter analyze
flutter test
flutter run
```

اللعب المحلي متاح دون مفاتيح Supabase. الحساب والمزامنة والتنافس المتصل تتطلب إعداد الخدمة أدناه.

## إعداد Supabase

مرّر عنوان المشروع وPublishable Key من الطرفية ولا تضع `service_role` داخل التطبيق:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

جهّز OTP وSMTP وسياسات RLS وصلاحية المشرف كما في `ACCOUNT_ACCESS_ONBOARDING_AR.md` و`ADMIN_SETUP_AR.md` و`DATABASE_SETUP_AND_ADMIN_CMS_AR.md`.

## مهم جداً لقاعدة بياناتك الحالية

إصدار 2.6.0 يضيف migration `009_live_friend_matches.sql` للمباريات المباشرة وتسجيل نقاط فعاليات المباريات. طبّقه فقط بعد migrations `001` إلى `008` وبعد أخذ نسخة احتياطية وتجربته على staging. لا تعِد تشغيل `001` إلى `008` ولا تعِد إدخال المراحل على قاعدة قائمة. راجع `PHASE_14_LIVE_MATCHES_AR.md`.

إذا كانت قاعدة جديدة تماماً، استخدم دليل إعداد قاعدة البيانات بعد مراجعته. أما التحديث من 2.4.4 إلى هذا المصدر فلا يتطلب SQL إضافياً.

## بناء APK للتجربة أو AAB للنشر

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY

flutter build appbundle --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

للنشر على Google Play يلزم Keystore إنتاجي وإعداد التوقيع الآمن، بالإضافة إلى سياسات الخصوصية واختبارات الأجهزة. لا تضع Keystore أو كلمات مروره داخل هذا الأرشيف.

## ما لا تدّعيه هذه النسخة

- لا تحتوي خريطة دقيقة بحدود جميع دول العالم؛ الموجود أطلس فني لـ20 وجهة مرتبطة بالعوالم.
- لا توجد مباريات لاعب ضد لاعب realtime؛ دعوات الأصدقاء غير متزامنة.
- الفعاليات المنشورة تظهر في التطبيق، لكن لا يوجد مسار كامل لإرسال نتائج الفعاليات واحتسابها خادمياً.
- Hard يضيف تحدي وقت ونظام نجمة سرعة، ولا يغير إجابات الألغاز أو يرفع درجة كل مرحلة تلقائياً.
- لم يتم تشغيل `flutter analyze` أو `flutter test` أو بناء APK/AAB في بيئة إعداد ZIP لعدم توفر Flutter/Dart SDK. يجب تنفيذها على جهاز تطوير قبل النشر.
- أُجري تحقق ساكن للكتالوج، لكن المراحل المولدة تحتاج تحكيماً لغوياً وتعليمياً بشرياً.

## وثائق مرتبطة

- `PHASE_13_CHANGELOG_AR.md`: ما تغير في الإصدار الحالي.
- `BUILD_AND_PUBLISH_AR.md`: أوامر التحقق والبناء والنشر.
- `SAFE_DATABASE_PATCH_AR.md`: مبادئ التحديث الآمن لقاعدة حالية.
- `ADS_AND_HINTS_SETUP_AR.md`: إعداد الإعلانات والخصوصية.
- `CATALOGUE_1000_REPORT_AR.md`: تقرير المراحل والألغاز.

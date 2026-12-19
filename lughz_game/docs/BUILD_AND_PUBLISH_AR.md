# التشغيل والفحص والنشر — LUGHZ 2.6.0

## 1) المتطلبات

- Flutter SDK يدعم قيد Dart الموجود في `pubspec.yaml` (Dart `>=3.10.0 <4.0.0`).
- Android SDK وAndroid Studio عند البناء لنظام Android.
- Python 3 مع PyYAML لتشغيل فاحص المصدر.
- مفاتيح Supabase العامة الخاصة بمشروعك فقط، إذا أردت الحساب والمزامنة والميزات المتصلة.

## 2) التحقق قبل التشغيل

من جذر مجلد المشروع:

```bash
python3 tool/validate_release.py
python3 tool/validate_catalogue_data.py
flutter pub get
dart format lib test tool
flutter analyze
flutter test
```

فحوص Python ساكنة وتتحقق من البنية والكتالوج وبعض الاتساق؛ لا تثبت صحة compilation أو runtime. يجب نجاح أو معالجة نتائج Dart/Flutter على بيئة تطوير حقيقية.

## 3) تشغيل دون خدمة سحابية

```bash
flutter run
```

يمكن اختبار المراحل المحلية والأطلس والتقدم المحلي دون متغيرات اتصال Supabase.

## 4) تشغيل مع Supabase

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

استخدم Publishable Key فقط في التطبيق. لا تضمّن `service_role` أو أسرار الخادم في أي dart-define أو ملف مصدر. يلزم إعداد OTP/SMTP وRLS وصلاحية المشرف وفق وثائق الحساب والإدارة.

## 5) قاعدة البيانات — migration الإصدار 2.6.0

هذا الإصدار يضيف `009_live_friend_matches.sql` فقط. خذ نسخة احتياطية، وطبّقه أولاً على staging بعد التأكد أن migrations `001` إلى `008` مطبقة. لا تعِد تشغيل `001` إلى `008` أو `007_catalogue_1000.sql` على قاعدة موجودة، ولا تعِد إدخال المراحل. لا يحذف migration 009 بيانات اللاعب أو المراحل. راجع `PHASE_14_LIVE_MATCHES_AR.md` واختبر RLS وRealtime قبل الإنتاج.

لإنشاء قاعدة جديدة من الصفر، راجع `DATABASE_SETUP_AND_ADMIN_CMS_AR.md` و`SAFE_DATABASE_PATCH_AR.md` واتبع ترتيب migrations هناك بعد مراجعتها. لا تستخدم إجراءات إعداد القاعدة الجديدة على مشروع إنتاج قائم دون تشخيص مسبق.

## 6) بناء Android APK / AAB

للاختبار المباشر:

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

للنشر على Google Play:

```bash
flutter build appbundle --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY \
  --dart-define=ADMOB_REWARDED_UNIT_ID=YOUR_REWARDED_UNIT_ID
```

جهّز Keystore إنتاجياً وإعداد توقيع Android آمناً خارج الأرشيف. لا ترفع Keystore أو كلمات المرور إلى Git أو ZIP. إعداد معرف AdMob وUMP وسياسة الخصوصية مطلوب قبل تفعيل الإعلانات في نسخة عامة.

## 7) بوابات ما قبل النشر

1. تشغيل `dart format`, `flutter analyze`, `flutter test` والبناء على Flutter SDK متوافق.
2. اختبار الأطلس وعلامات الفتح والتقدم والنقر على أحجام شاشات مختلفة.
3. اختبار Hard timer: الإيقاف بالخلفية، استئناف التطبيق، إكمال المرحلة بعد انتهاء الوقت، والتأكد من عدم حذف التقدم.
4. اختبار كل محركات الألغاز وواجهات RTL وإمكانية الوصول على أجهزة Android فعلية.
5. اختبار OTP وRLS ومزامنة التقدم على مشروع Supabase تجريبي ثم إنتاجي.
6. مراجعة محتوى الألف مرحلة لغوياً وتعليمياً وبشرياً.
7. استكمال حذف الحساب، سياسة الخصوصية وروابطها، وإعدادات AdMob/UMP. لا تعتمد مكافآت عالية القيمة قبل SSV والتحقق الخادمي.
8. اختبر المباريات المباشرة الخمسية مع حسابين حقيقيين، وانقطاع الاتصال، انتهاء الوقت، ومحاولات إعادة إرسال الإجابة. تأكد من تسجيل نقاط الفعالية مرة واحدة فقط.
9. جهّز مفتاح توقيع إنتاجياً، ابنِ AAB، واختبره على مسار داخلي قبل النشر العام.

## 8) حدود مثبتة في هذا الإصدار

- الأطلس الفني يربط الوجهات العشرين فقط ولا يقدم حدوداً سياسية دقيقة.
- Hard يضيف ضغط وقت ونجمة سرعة؛ لا يغيّر معرّفات المراحل أو ينشئ محتوى أصعب تلقائياً.
- المباريات المباشرة تقتصر حالياً على تحدي صديق مقبول وخمس مراحل؛ لا يوجد matchmaking عام.
- نقاط الفعاليات تُمنح من نتائج المباريات المكتملة فقط للفعاليات المنشورة من النوع `live_match` أو `challenge`.
- لم تُنفذ Flutter analyze/test أو بناء Android في بيئة تجهيز ZIP لعدم توفر Flutter/Dart SDK.

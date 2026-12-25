# التشغيل والفحص والنشر — LUGHZ 2.8.4+18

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

## 5) قاعدة البيانات — migration 020

يضيف هذا التحديث الدالة `get_competition_player_names_secure` من خلال الملف `supabase/migrations/020_competition_player_names_secure.sql`، حتى تعرض شاشة المنافسات أسماء اللاعبين المسموح بعرضها فقط دون قراءة ملفات `profiles` الخاصة بالآخرين مباشرة.

1. خذ نسخة احتياطية من قاعدة البيانات.
2. تأكد أن migrations من `001` إلى `019` مطبقة بالفعل.
3. افتح ملف migration `020_competition_player_names_secure.sql` في مستودع المشروع، وانسخ محتواه إلى SQL Editor في Supabase ثم نفّذه مرة واحدة.
4. تحقق من وجود الدالة `public.get_competition_player_names_secure(uuid[])`.
5. لا تعِد تشغيل migration `020` أو migrations السابقة على قاعدة إنتاج قائمة. لا يحذف هذا الترحيل بيانات اللاعبين أو المراحل.

جرّب الترحيل أولاً على بيئة staging متى كانت متاحة. لإنشاء قاعدة جديدة من الصفر، راجع `DATABASE_SETUP_AND_ADMIN_CMS_AR.md` و`SAFE_DATABASE_PATCH_AR.md` واتبع ترتيب migrations كاملاً بعد مراجعته.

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
- لم يُنفذ Flutter analyze أو flutter test أو بناء Android في بيئة تجهيز هذا التحديث لعدم توفر Flutter/Dart SDK؛ يجب انتظار نجاح هذه الخطوات في Codemagic قبل نشر إصدار عام.

## ملاحظة الإصدار 2.8.4+18

يتطلب هذا الإصدار ترحيلين إضافيين بعد الترحيل 020:

- `021_rewards_recovery_sessions.sql`: إصلاح مكافأة عملات المرحلة، واستيراد تقدم الضيف بعد التحقق الخادمي، ومزامنة الجلسة النشطة.
- `022_picture_crossword_stages.sql`: إضافة مراحل الكلمات المصورة الثلاث.

نفّذ فقط الترحيلات الناقصة بالترتيب بعد أخذ نسخة احتياطية. لا تُعد تشغيل الترحيلات القديمة المطبقة.

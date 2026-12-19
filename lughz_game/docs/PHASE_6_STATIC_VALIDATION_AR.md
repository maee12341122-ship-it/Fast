# تقرير الفحص الساكن — Phase 6

## نتيجة الفاحص المرفق

آخر تشغيل لـ `python3 tool/validate_release.py` أعطى **79/79 فحصاً ساكناً ناجحاً**. تشمل الفحوص:

- قراءة `pubspec.yaml` وتحليل Android Manifest XML.
- وجود migrations `001` إلى `006`، وتوازن علامات SQL ذات الاقتباس الدولاري، ووجود بداية/نهاية المعاملة في الترحيلين الأخيرين.
- وجود دوال CMS والتحقق من إجابة المرحلة، ومنع المسارات الدائرية بين العوالم، واشتراط وجود تلميحين.
- تطابق 133 معرّف مرحلة فريداً في بيانات SQL، وتطابق 18 مرحلة مضافة في Dart مع migration `006`.
- وجود 20 نوع ألغاز، واستدعاءات إدارة المحتوى، وربط زر المشرف بفحص صلاحية الخادم.
- عدم وجود أسماء مزود الخدمة أو عبارات التطوير/التجربة ضمن نصوص شاشات اللعب.
- فحص توازن الأقواس في ملفات Dart، وعدم وجود ملفات أسرار أو توقيع محلي، وعدم تضمين معرفات إعلانات اختبار في ملفات التشغيل والبناء.

## حدود هذه النتيجة

هذه فحوص ساكنة وليست محللاً نحوياً رسمياً للغة Dart، ولا تثبت أن Flutter سيترجم التطبيق أو أن SQL سينفذ على قاعدة مستضافة. لم يتوفر Flutter/Dart SDK أو PostgreSQL أو اتصال بخدمة قاعدة بيانات في بيئة إعداد الأرشيف؛ لذلك **لم تُشغّل** `flutter analyze` أو `flutter test` أو `flutter build appbundle`، ولم تنفذ migrations على مشروع حقيقي.

## الاختبارات المطلوبة على جهاز تطوير

```bash
python3 tool/validate_release.py
flutter pub get
dart format lib test tool
flutter analyze
flutter test
flutter build appbundle --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY \
  --dart-define=ADMOB_REWARDED_UNIT_ID=YOUR_REWARDED_AD_UNIT
```

نفّذ migrations الستة بالترتيب في مشروع قاعدة بيانات تجريبي أولاً. اختبر حساب لاعب عادياً وحساب مشرف وبريد غير مصرح به، ثم اختبر إنشاء عالم ومرحلة ونشرها وإخفاءها وإعادة فتح التطبيق، والإجابة الصحيحة والخاطئة، وفصل الإنترنت. راجع `DATABASE_SETUP_AND_ADMIN_CMS_AR.md`.

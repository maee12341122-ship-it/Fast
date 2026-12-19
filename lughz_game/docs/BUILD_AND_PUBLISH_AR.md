# التشغيل والفحص والنشر

## 1) الفحص المحلي (إلزامي قبل كل بناء)
```bash
cd lughz_game
flutter pub get
dart format lib test tool
flutter analyze
flutter test
```
إذا غيّرت أي مرحلة في `content.dart` أو `content_v3.dart` أعد توليد ملف SQL:
```bash
GENERATE_MIGRATION=1 flutter test test/migration_sync_test.dart
```
(على ويندوز PowerShell: `$env:GENERATE_MIGRATION=1; flutter test test/migration_sync_test.dart`)

## 2) قاعدة البيانات
نفّذ `001` إلى `004` بالترتيب، ثم أضف بريد المشرف (انظر `ADMIN_SETUP_AR.md`).

## 3) تشغيل التطبيق
```bash
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
```
دون هذين المتغيرين تعمل اللعبة أوفلاين بدون حساب ولا مشرف.

## 4) البناء للنشر (أندرويد)
```bash
flutter build appbundle --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
```
أو عبر Codemagic الموجود في `codemagic.yaml` بعد إضافة المتغيرين وتوقيع المتجر.
ملاحظة: الملف `android/local.properties` يخص جهازاً بعينه ولا يجب رفعه إلى Git (أضيف إلى `.gitignore`).

## 5) ما الذي بقي قبل نشر لعبة منافسة حقيقية
1. **حماية الإجابات**: الإجابات الصحيحة مضمّنة في ملفات التطبيق، ويمكن استخراجها من أي نسخة. لتنافس حقيقي انقل المحتوى إلى الخادم (جدول `levels` يملك `public_payload` أصلاً) وأرسل للتطبيق الأسئلة بلا إجابات.
2. **التحقق من المتاهات والذاكرة**: ما زال فوزهما محلياً ولا يُحتسب في لوحة الصدارة السحابية.
3. **محتوى أكثر**: لتكون اللعبة منافسة استهدف 300 مرحلة فأكثر، وأضف مسابقة يومية بمرحلة جديدة كل يوم.
4. **اللغات**: الواجهة عربية فقط؛ أضف الإنجليزية (حزمة `intl` وملفات ARB) لو أردت جمهوراً عالمياً.
5. **الصوت والاهتزاز**: لا توجد مؤثرات صوتية بعد (الاهتزاز الخفيف أُضيف في المحرك الجديد فقط).
6. **متطلبات المتجر**: سياسة خصوصية ورابطها، لقطات شاشة، تصنيف عمري، حذف الحساب داخل التطبيق (Google Play يشترطه)، وتتبع الأعطال (Crashlytics أو Sentry).
7. **اختبار على أجهزة حقيقية**: خصوصاً شاشات صغيرة وخطوط عربية كبيرة؛ شبكات المتاهة 7×7 وأعمدة التوصيل صُممت لعرض 360dp فأكثر.
8. **أمان البريد**: أعدّ SMTP خاصاً وحدّ معدل الطلبات قبل الإطلاق.

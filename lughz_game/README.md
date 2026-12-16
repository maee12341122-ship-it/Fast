# لُغز | LUGHZ — Arabic Brain Game

نسخة Flutter تأسيسية متقدمة للعبة ألغاز عربية، بهوية بصرية أصلية قابلة للتطوير.

## ما الموجود في الحزمة؟

- واجهة عربية RTL داكنة بألوان زمردية وذهبية هادئة.
- شاشة رئيسية، خريطة عوالم، تفاصيل العوالم، المهام، والملف الشخصي.
- 6 تصنيفات للألغاز و24 مرحلة تجريبية.
- محرك تكوين إجابة من الحروف مع تطبيع أولي للنص العربي.
- حفظ محلي للتقدم والعملات باستخدام SharedPreferences.
- تلميحات مدفوعة بالعملات.
- عدّاد تجديد يومي محلي.
- إعداد Supabase اختياري، ومخطط SQL تأسيسي.
- إعداد Codemagic لبناء APK وAAB وWeb.

## متطلبات البناء

- Flutter stable حديث.
- Dart المتوافق مع قيود pubspec.
- Android SDK عند البناء المحلي.
- Codemagic أو بيئة macOS لبناء iOS.

## التشغيل المحلي

```bash
flutter pub get
flutter run
```

اللعب الأساسي يعمل دون إدخال مفاتيح Supabase.

## إعداد المنصات إذا لم تكن مجلدات Android/iOS/Web موجودة

```bash
flutter create --platforms=android,ios,web .
flutter pub get
```

## إعداد Supabase الاختياري

1. أنشئ مشروعًا في Supabase.
2. افتح SQL Editor.
3. شغّل `supabase/migrations/001_lughz_core.sql`.
4. أضف متغيري البناء:

```bash
--dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co
--dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

لا تضع `service_role` أو مفاتيح سرية في تطبيق Flutter أو GitHub.

## Codemagic

1. ارفع المجلد إلى GitHub.
2. أضف المشروع في Codemagic.
3. اختر `codemagic.yaml`.
4. شغّل workflow `lughz-android-release`.
5. ستجد APK وAAB ضمن artifacts.

لبناء iOS اختر workflow باسم `lughz-ios-build`؛ ينتج بناءً غير موقّع للاختبار التقني. للنشر في App Store يلزم Apple Developer account وإعداد شهادات التوقيع وProvisioning Profile داخل Codemagic. لا يمكن تجهيز توقيع متجر Apple دون حسابك وشهاداتك.

## حدود هذه النسخة — اقرأ قبل النشر

هذه حزمة تأسيسية قابلة للتشغيل والتطوير، وليست إصدارًا تجاريًا مكتملًا أو جاهزًا للنشر العام دون مراجعة.

- المراحل الـ24 بيانات تجريبية وليست 500 مرحلة مكتملة ومدققة.
- جميع الأنماط الستة معرفة في البيانات، لكن واجهة اللعب الحالية تستخدم آلية تكوين الكلمات من الحروف؛ محركات الشبكة المتقاطعة والأمثال والكنز المتخصصة تحتاج استكمالًا.
- التقدم الحالي محلي على الجهاز. لا توجد مزامنة حسابات أو تحقق سحابي فعّال في هذه النسخة.
- عداد المهمة اليومية محلي ويُحسب وفق ساعة الجهاز، وليس نظام أحداث موثوقًا من الخادم.
- نظام ترتيب عالمي، اللعب الجماعي، المشتريات، الإعلانات، الإشعارات، ومكافحة الغش لم تُفعّل.
- لا توجد أصول رسومية نهائية مرخصة؛ الواجهة تستخدم رموزًا تعبيرية وأشكال Flutter.
- يجب اختبار جميع الإجابات، سهولة الاستخدام، الأداء، وسياسات الخصوصية والمتاجر قبل الإطلاق.

## خطة ما قبل النشر

1. استكمال محرك مستقل لكل نمط.
2. إنشاء RPC آمن للتحقق من الإجابات وتسجيل المكافآت ذريًا.
3. إضافة Auth والمزامنة وحل تعارض التقدم بين الأجهزة.
4. بناء لوحة إدارة للمحتوى وإدارة الإصدارات.
5. إعداد 100–200 مرحلة أصلية ومراجعتها لغويًا.
6. اختبار Android وiOS وWeb على أجهزة حقيقية.
7. إضافة سياسة خصوصية وشروط استخدام وحذف الحساب.
8. إعداد توقيع Android وApple وإكمال بيانات المتاجر.

## هوية التصميم

اسم العمل: لُغز — LUGHZ  
الفكرة: رحلة ذهنية عربية عبر عوالم، اكتشافات، ومهام قصيرة.  
الألوان: Ink / Deep Teal / Mint / Warm Gold.  
الهدف: وضوح بصري، تباين مريح، تفاعل مباشر، وعدم ازدحام الشاشة.

## Android platform files

The project now includes an `android/` directory with the Android app module, manifest, Kotlin `MainActivity`, Gradle settings, and build configuration. The Gradle launcher delegates to the Gradle installation available in the build environment. Use Codemagic (or a machine with Flutter and Android SDK installed) to compile and validate the APK/AAB.

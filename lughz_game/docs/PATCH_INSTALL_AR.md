# تركيب تحديث LUGHZ 2.8.4+18 من الهاتف

1. فك ضغط ZIP الخاص بالتحديث.
2. افتح المستودع في GitHub، وارفع الملفات إلى المسارات المطابقة داخل `lughz_game`، واستبدل الملفات القديمة.
3. ارفع ملفي SQL 021 و022 إلى مجلد `lughz_game/supabase/migrations/`.
4. طبّق الترحيلات الناقصة بالترتيب الموضح في `RELEASE_HANDOFF_AR.md`. لا تعِد تشغيل الترحيلات القديمة المطبقة.
5. احذف `lughz_game/android/local.properties` من GitHub. Codemagic ينشئه أثناء البناء.
6. اترك الإعلانات مغلقة؛ القيمة الافتراضية `LUGHZ_ADS_ENABLED=false`.
7. شغّل Workflow `lughz_android`، وتأكد من اجتياز فحص الإضافات وFlutter Analyze وFlutter Tests وAPK وAAB.

هذه الحزمة لا تحتوي المشروع كاملاً ولا ملفات التوقيع. احتفظ بإعداد Android signing الحالي داخل Codemagic.

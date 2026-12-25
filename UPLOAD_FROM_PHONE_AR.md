# رفع تحديث LUGHZ 2.8.4+20 من الهاتف

هذه الحزمة تستهدف فرع `main` الحالي. فك ضغط ZIP ثم ارفع الملفات إلى المستودع مع المحافظة على المسارات النسبية الموجودة داخل الحزمة.

## 1) الملفات داخل GitHub

- استبدل ملفات Dart وملفات `pubspec.yaml` و`codemagic.yaml` وملفات التوثيق في المسارات نفسها.
- أضف المجلد `lughz_game/assets/images/crossword/` كاملاً؛ يحتوي 100 صورة محلية، صورة لكل مرحلة متقاطعة.
- أضف الاختبارات الجديدة وملف الفحص `lughz_game/tool/validate_crossword_distribution.py`.
- لا ترفع مجلد المشروع كاملاً، ولا تحذف أي ملف من المراحل أو قاعدة البيانات القديمة.

## 2) ترحيلات Supabase

افتح SQL Editor في **مشروع Supabase نفسه** المرتبط بالتطبيق. تحقّق أولاً من الترحيلات المنفذة. بعد التأكد من اكتمال الترحيلات السابقة حتى 020، نفّذ الملفات الناقصة فقط بهذا الترتيب:

1. `lughz_game/supabase/migrations/021_rewards_recovery_sessions.sql`
2. `lughz_game/supabase/migrations/022_picture_crossword_stages.sql`
3. `lughz_game/supabase/migrations/023_distributed_crossword_worlds.sql`

لا تنفذ ترحيلاً سبق تطبيقه. الترحيلات إضافية، وتحافظ على `player_progress` ومعرّفات المراحل الحالية. ترحيل 023 يضيف خمس مراحل متقاطعة لكل عالم، ويحتفظ بالمعرّفات القديمة `W20X01` و`W20X02` و`W20X03`.

## 3) ما الذي تتأكد منه قبل البناء

- مجموعة Codemagic `LUGHZ` تحتوي `SUPABASE_URL` و`SUPABASE_PUBLISHABLE_KEY` من المشروع نفسه.
- لا تضع `service_role` أو `sb_secret` داخل التطبيق.
- الإعلانات تبقى مغلقة افتراضياً؛ لا تغيّر `LUGHZ_ADS_ENABLED` إلى `true`.
- اترك Codemagic ينشئ `android/local.properties`؛ لا ترفع هذا الملف إلى GitHub.

## 4) البناء

شغّل Workflow `lughz_android`. يتحقق أولاً من توزيع الصور المتقاطعة وملفاتها، ثم ينفذ تحليل Flutter والاختبارات، وبعد نجاحها يبني APK وAAB.

**هذه الحزمة ليست APK جاهزاً**؛ إنها ملفات المصدر والاستبدال التي يقرأها Codemagic لإنتاج APK. لا يمكن تأكيد نجاح البناء قبل ظهور نتيجة التشغيل الفعلية.

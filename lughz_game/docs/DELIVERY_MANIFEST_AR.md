# بيان تسليم LUGHZ 2.8.1+15 — ترقية 012

## نطاق الحزمة

الحزمة الكاملة تحت `Fast-main/lughz_game/` وتحتفظ بمشروع Flutter الأصلي وملفات Android وCodemagic وبيانات المراحل والاختبارات والوثائق وترحيلات Supabase الأصلية. أُضيف ترحيل تراكمي واحد `012_progress_economy_hints_competition_admin.sql`؛ لم تُعدّل ملفات `001–011` ولم تُحذف ملفات المشروع الأصلية.

## الأنظمة المنفذة

- نظام تلميحات مركزي: تلميح أول بقلب من 5 قلوب وتجديد كل 30 دقيقة، وتلميح ثانٍ بعد `onUserEarnedReward` مع SSV موثق للحساب. الضيف يحفظ الاستحقاق محليًا.
- اقتصاد مفصول: لا مكافآت عملات للمراحل الفردية أو المهام اليومية العادية؛ الرصيد الافتراضي للحساب الجديد صفر؛ أرصدة الحسابات الحالية لا تُصفّر. معادلة XP ثابتة وتعتمد على صعوبة المرحلة والنجوم فقط، ولا ترتبط بحقل العملات القديم. العملات والـXP والنجوم ونقاط التنافس حقول مستقلة.
- إنجازات متدرجة للرحلة والمهارة والنجوم والمنافسة؛ مزامنة الإنجازات للحساب مع تحقق خادمي ومنع التكرار.
- منافسات: نقاط تنافس ودوريات من البرونزي إلى الماسي، اختيار المنافس من قائمة اللاعبين، تدفق الصداقة/الدعوة/المباراة، نتائج ومكافآت خادمية idempotent.
- مزامنة تلقائية وقائمة محلية معلقة، بما فيها أدلة المراحل ذات الإجابة النصية الفارغة.
- صلاحيات إدارة تعتمد بريدًا مؤكدًا وقائمة سماح خاصة؛ دورا owner وmoderator؛ رمز OTP يمر عبر تسجيل الدخول المعتاد في صفحة الحساب، ثم لا يظهر تبويب الإدارة إلا بعد تحقق الخادم. `AdminLoginScreen` بوابة داخلية محمية وليست شاشة عامة؛ الشاشات الإدارية لا تعرض محتوى عند غياب الصلاحية. دوال الإدارة وسياسات المواسم والفعاليات وقراءة CMS محمية خادميًا.
- صفحة حساب وإعدادات مبسطة، تأكيد مغادرة المرحلة، صوت واهتزاز يخضعان لمفاتيح الإعدادات، وخيارات خصوصية UMP عند الحاجة.
- حذف نافذة استعادة الحساب من بداية اللعب؛ يظل تسجيل الدخول متاحًا من صفحة الحساب.

## جرد الملفات مقارنة بالأرشيف المرفق

- الملفات الأصلية التي تمت مقارنتها: 142 ملفًا.
- الملفات الأصلية التي بقي محتواها محفوظًا: جميعها؛ لم يُحذف محتوى ملف أصلي.
- الملفات الأصلية المعدّلة: 34 ملفًا.
- الملفات الجديدة المضافة: 16 ملفًا.
- جرى توحيد اسم ملف دليل البداية العربي الذي كان اسم دخوله داخل ZIP مشفرًا بصيغة `#U...` إلى `اقرأني_أولاً_AR.txt`، مع الحفاظ على محتواه.

## الملفات التي عُدلت

### التطبيق والخدمات والشاشات

- `lib/src/services/progress_service.dart`
- `lib/src/services/sync_service.dart`
- `lib/src/services/cloud_service.dart`
- `lib/src/services/game_settings_service.dart`
- `lib/src/services/rewarded_hint_ads.dart`
- `lib/src/lughz_app.dart`
- `lib/src/screens/puzzle_screen.dart`
- `lib/src/screens/challenge_engine.dart`
- `lib/src/screens/relation_engine.dart`
- `lib/src/screens/remote_puzzle_screen.dart`
- `lib/src/screens/home_screen.dart`
- `lib/src/screens/profile_screen.dart`
- `lib/src/screens/settings_screen.dart`
- `lib/src/screens/competition_screen.dart`
- `lib/src/screens/live_match_screen.dart`
- `lib/src/screens/shell_screen.dart`
- `lib/src/screens/admin_screen.dart`
- `lib/src/screens/admin_login_screen.dart`
- `lib/src/screens/admin_content_screen.dart`
- `lib/src/screens/missions_screen.dart`
- `lib/src/generated_catalogue_1000.dart`

### البيانات، الإعدادات والاختبارات

- `tool/generate_catalogue_1000.py`
- `tool/validate_release.py`
- `pubspec.yaml`
- `test/hint_progress_test.dart`
- `test/hard_mode_settings_test.dart`

### الوثائق الموجودة التي حُدثت

- `README.md`
- `اقرأني_أولاً_AR.txt`
- `docs/START_HERE_AR.md`
- `docs/DELIVERY_MANIFEST_AR.md`
- `docs/ADS_AND_HINTS_SETUP_AR.md`
- `docs/PHASE_15_UI_REWARD_REWORK_AR.md` (أضيف تنبيه بأنها وثيقة تاريخية)
- `docs/PHASE_5_STATIC_VALIDATION_AR.md` (أضيف تنبيه بأنها وثيقة تاريخية)
- `docs/RELEASE_HANDOFF_AR.md` (أضيف تنبيه بأنها وثيقة تاريخية)
- `docs/ADMIN_SETUP_AR.md` (توضيح تهيئة المالك الأول وفصل دوره عن المشرف)

## الملفات الجديدة

- `lib/src/services/hint_service.dart`
- `lib/src/services/game_audio_service.dart`
- `supabase/migrations/012_progress_economy_hints_competition_admin.sql`
- `supabase/functions/admob-rewarded-hint/index.ts`
- `supabase/config.toml`
- `tool/validate_lughz_012.py`
- `tool/validate_release_pre_012.py` (حفظ للفاحص السابق، لاستخدامه كمرجع تاريخي فقط)
- `docs/IMPLEMENTATION_012_AR.md`
- `assets/audio/tap.wav`
- `assets/audio/select.wav`
- `assets/audio/correct.wav`
- `assets/audio/wrong.wav`
- `assets/audio/success.wav`
- `assets/audio/achievement.wav`
- `assets/audio/notification.wav`

## البيانات والمحافظة

- بقيت أسماء ومعرفات كل المراحل وبيانات المراحل الأصلية في مواضعها؛ لم تحذف أي مرحلة أو تقدم لاعب من الأرشيف.
- بقيت ملفات ترحيل Supabase `001–011` دون تعديل. ملف `012` إضافة منفصلة.
- لا يغيّر الترحيل أرصدة المحافظ الموجودة؛ يغيّر القيمة الافتراضية وسلوك إنشاء الحساب الجديد فقط.
- تم تحديث نصوص التلميحات للـ867 سجلًا المولّد. لم يُجرَ تدقيق دلالي شامل يدوي للـ133 سجلًا التاريخي.

## نتائج التحقق في بيئة إعداد الحزمة

- `python3 tool/validate_release.py`: **PASS — 49/49 فحصًا ساكنًا**.
- `python3 tool/validate_catalogue_data.py`: **PASS — 867 مرحلة مولّدة، 20 عالمًا، 20 نمطًا**.
- `python3 tool/validate_lughz_012.py`: **PASS — 49/49 فحصًا ساكنًا** (تكرار مقصود للفحص المخصص للترقية).
- فحص تطابق عبارة الإجابة ضمن كلمات التلميحين للـ867 سجلًا المولّد: 0 تطابقات نصية مباشرة. هذا ليس تقييمًا دلاليًا بشريًا.
- فحص تطابق معرفات وترتيب سجلات الكتالوج المولّد مع النسخة الأصلية: لم يتغير العدد أو الترتيب أو المعرفات.
- لم يتوفر Flutter أو Dart أو Android SDK أو PostgreSQL/Supabase CLI أو Deno في بيئة إعداد الحزمة؛ لذلك لم تُشغّل `flutter pub get` أو `dart format` أو `flutter analyze` أو `flutter test`، ولم يُبنَ APK/AAB أو تُنفّذ ترقية SQL/Edge Function فعليًا.
- بعد استلام تقرير تحليل Flutter من المستخدم، أُصلحت عشرة أخطاء compile/analyzer ظاهرة فيه، وأزيلت خمسة تحذيرات شيفرة غير مستخدمة. مجلد `assets/audio/` موجود في الحزمة ويحتوي سبعة ملفات WAV. لم يُعاد تشغيل Flutter Analyzer في هذه البيئة لغياب Flutter/Dart؛ التقرير المرفق سابق للتصحيح وليس نتيجة تحليل النسخة المصححة.

## القيود التي يجب إكمالها قبل النشر

1. تدقيق سجل ترحيلات Supabase الفعلي وتطبيق 012 على staging ثم الإنتاج بموافقة المالك.
2. نشر Edge Function وضبط AdMob App ID وRewarded Unit ID وSSV URL ومفتاح `SUPABASE_SERVICE_ROLE_KEY` داخل أسرار الخادم فقط.
3. تهيئة أول بريد owner في `private.admin_emails` كما في `docs/IMPLEMENTATION_012_AR.md`.
4. إكمال تدفق مطالبات جوائز نهاية الموسم/البطولة؛ نقاط المباريات على الفعاليات تعمل، لكن دورة المطالبة النهائية ليست مكتملة.
5. إثبات تفاعلات الذاكرة والمتاهة خادميًا يتحقق من حل صحيح مقدّم، لكنه لا يثبت تسلسل كل لمسة/حركة من المستخدم. مقاومة الغش الكاملة تحتاج جلسة لعب خادمية مرحلية.
6. الاستماع للأصوات واختبار الأداء والصوت والاهتزاز على أجهزة Android فعلية.
7. تنفيذ اختبارات Flutter والبناء بتوقيع Release حقيقي قبل رفع Google Play.

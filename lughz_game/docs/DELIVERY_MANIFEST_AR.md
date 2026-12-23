# بيان تسليم LUGHZ 2.8.2+16 — الحزمة الكاملة

## نطاق الحزمة

أُعيد بناء ZIP من كامل المشروع الذي رفعه المستخدم `LUGHZ-main.zip`. يحتوي على مصدر Flutter، كتالوج المراحل، Android، Codemagic، migrations الأصلية، وظائف Supabase، الاختبارات والوثائق. لم يُحذف أي migration. لم يُنشأ SQL إضافي لهذا الإصدار لأن المستخدم أكد تطبيق migration 019 مسبقًا.

## التغييرات الوظيفية

1. **المباريات المباشرة:** جلب حالة `live_matches`، تحميل `live_match_submissions` للحساب الحالي، متابعة أول سؤال لم تتم الإجابة عنه، واستدعاء `finalize_expired_live_match` الموجود في migration 019 عند العودة بعد الموعد.
2. **دعوة المباراة:** إرسال `p_level_id: null` إلى `create_player_challenge_secure`، لأن `start_live_friend_match` يختار بنفسه خمس مراحل منشورة مدعومة بالإجابة.
3. **الترتيب العالمي:** تحميل مركز الحساب الحالي بصورة مستقلة عن أول 30 لاعبًا، مع الحفاظ على ترتيب العرض وفق نقاط التنافس ثم XP ثم المراحل المكتملة.
4. **المواسم:** تحميل ترتيب الموسم ونتيجة المستخدم من `season_results`، واستخدام `get_season_leaderboard_secure` و`claim_season_reward_secure` لاستعراض الترتيب والمطالبة الآمنة أحادية المرة.
5. **الفعاليات:** إظهار `player_event_scores` في بطاقات الفعاليات.
6. **لوحة المشرف:** إعداد خمس شرائح لمكافآت المواسم عبر `admin_set_season_reward` وإقفال الموسم بعد نهايته عبر `admin_finalize_season`.
7. **حماية التقدم المحلي:** إزالة استدعاء reset من بداية التطبيق، وجعل خدمة reset القديمة واجهة توافق غير مدمرة. تُنسخ مفاتيح اللاعب المحلية القديمة إلى مساحة `guest_device` فقط عند عدم تسجيل الدخول، وتبقى المفاتيح الأصلية محفوظة. لا تنتقل بيانات الضيف إلى حساب جديد.
8. **التاريخ:** حساب اليوم والأسبوع المحليين على توقيت Asia/Aden (UTC+3).
9. **AdMob SSV:** الحساب المسجل لا يحصل على موافقة UI النهائية بمجرد callback المحلي؛ ينتظر نجاح `claim_rewarded_second_hint_secure` بعد وصول إيصال SSV الخادمي.
10. **التوافق:** إزالة `dart:io` من خدمة الإعلانات المشتركة واستعمال `defaultTargetPlatform` لئلا يكون استيراد dart:io مانعًا في بناء Flutter Web.

## ملفات المصدر المعدلة الرئيسية

- `lughz_game/lib/main.dart`
- `lughz_game/lib/src/services/progress_service.dart`
- `lughz_game/lib/src/services/player_data_reset_service.dart`
- `lughz_game/lib/src/services/rewarded_hint_ads.dart`
- `lughz_game/lib/src/screens/live_match_screen.dart`
- `lughz_game/lib/src/screens/competition_screen.dart`
- `lughz_game/lib/src/screens/admin_screen.dart`
- `lughz_game/lib/src/screens/settings_screen.dart`
- `lughz_game/pubspec.yaml`
- `lughz_game/test/progress_account_scope_test.dart`
- `lughz_game/tool/validate_lughz_012.py`
- `lughz_game/tool/validate_release.py`
- الوثائق وملفات Codemagic

## قاعدة البيانات وحماية البيانات

- لا يتضمن التسليم migration جديدة، ولا يطلب إعادة تشغيل migration 019.
- ملفات SQL الحالية مرفقة كجزء من المصدر فقط؛ لا تشغّلها من جديد.
- `supabase/operations/manual_player_data_reset.sql` موجود في المستودع كملف تشغيلي قديم لكنه ليس مطلوبًا، ولا يجب تشغيله لهذا التحديث.
- لم تُجرَ أي عملية اتصال مباشرة بقاعدة بيانات Supabase للمستخدم، ولم تُحذف بيانات سحابية.

## نتائج التحقق

- `python3 tool/validate_lughz_012.py`: 66/66 فحصًا ساكنًا ناجحًا.
- تم التحقق من توازن الأقواس في ملفات Dart، وصحة YAML في ملفات المشروع بواسطة فاحص المشروع.
- لم تتوفر Flutter/Dart SDK؛ لم يُشغّل `flutter analyze` أو `flutter test` ولم يُبنَ APK/AAB داخل بيئة إعداد ZIP.
- لم يُجر اختبار حي بمستخدمين اثنين أو AdMob production SSV.
- Codemagic workflow الموجود في هذه الحزمة هو Android. لم يتم إنشاء iOS/Web scaffolding في هذا التسليم.

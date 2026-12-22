import 'package:flutter/material.dart';

import '../models.dart';
import '../services/first_run_service.dart';
import '../theme.dart';

class PuzzleGuideContent {
  const PuzzleGuideContent({
    required this.title,
    required this.summary,
    required this.steps,
  });

  final String title;
  final String summary;
  final List<String> steps;
}

/// A reusable, offline guide for every puzzle engine supported by LUGHZ.
/// The guide is shown once per engine and remains available from the help icon.
class PuzzleGuide {
  PuzzleGuide._();

  static const Map<PuzzleType, PuzzleGuideContent> content = {
    PuzzleType.pictureWord: PuzzleGuideContent(
      title: 'صورة وكلمة',
      summary: 'حوّل ما تراه في الصورة إلى كلمة دقيقة.',
      steps: [
        'لاحظ تفاصيل الصورة ولا تتوقف عند أول معنى يخطر ببالك.',
        'اقرأ الوصف واستعن بالحروف المتاحة لتكوين الكلمة.',
        'رتّب الحروف ثم أكّد إجابتك؛ يمكنك إزالة أي حرف اخترته بالخطأ.',
      ],
    ),
    PuzzleType.letterGrid: PuzzleGuideContent(
      title: 'شبكة الحروف',
      summary: 'اكتشف الكلمة المطلوبة وسط الحروف المتاحة.',
      steps: [
        'اقرأ تلميح المرحلة وحدد معنى الكلمة قبل اختيار الحروف.',
        'افحص الحروف المتاحة واستبعد الحروف التي لا تخدم الإجابة.',
        'اختر الحروف بالترتيب الصحيح ثم اضغط تأكيد الإجابة.',
      ],
    ),
    PuzzleType.proverb: PuzzleGuideContent(
      title: 'أمثال وحكم',
      summary: 'استعن بالمعنى والسياق لتكتمل الحكمة.',
      steps: [
        'اقرأ العبارة وابحث عن المعنى المقصود لا عن تشابه الكلمات فقط.',
        'فكّر في المثل أو الحكمة الشائعة التي تناسب السياق.',
        'كوّن الجزء الناقص من الحروف ثم تحقّق من الإجابة.',
      ],
    ),
    PuzzleType.crossword: PuzzleGuideContent(
      title: 'كلمات متقاطعة',
      summary: 'حل التعريف ووازن بين عدد الحروف وترتيبها.',
      steps: [
        'استخرج الكلمة الأقرب إلى التعريف المعروض.',
        'استخدم عدد الخانات والحروف المتاحة لتضييق الاحتمالات.',
        'أدخل الكلمة بالترتيب الصحيح ثم أكّد الحل.',
      ],
    ),
    PuzzleType.treasure: PuzzleGuideContent(
      title: 'مهمة الكنز',
      summary: 'كل دليل يقربك من كلمة الكنز.',
      steps: [
        'اقرأ وصف المهمة وابحث عن الشيء الذي تشير إليه القرائن.',
        'اربط الرمز بالمعنى، واستبعد التفسيرات غير المناسبة.',
        'كوّن كلمة الكنز من الحروف المتاحة ثم أكّدها.',
      ],
    ),
    PuzzleType.password: PuzzleGuideContent(
      title: 'كلمة السر',
      summary: 'استنتج كلمة المرور من الدليل دون تخمين عشوائي.',
      steps: [
        'ركّز على الكلمات المفتاحية في وصف كلمة السر.',
        'حدّد الكلمة المرتبطة بالدليل، ثم راجع الحروف المتاحة.',
        'أدخل الحروف بترتيبها الصحيح وأكّد الإجابة.',
      ],
    ),
    PuzzleType.numberPattern: PuzzleGuideContent(
      title: 'تسلسل منطقي',
      summary: 'اكتشف القاعدة التي تربط الأعداد.',
      steps: [
        'قارن الفرق بين كل عدد والذي يليه.',
        'إن لم يتكرر الفرق، اختبر الضرب أو قاعدة تتغير بانتظام.',
        'طبّق القاعدة نفسها على الحد الأخير ثم أدخل الناتج.',
      ],
    ),
    PuzzleType.mathChallenge: PuzzleGuideContent(
      title: 'نمط قديم',
      summary: 'هذا النمط لم يعد مستخدماً في مراحل LUGHZ الحالية.',
      steps: [
        'ارجع إلى خريطة المراحل واختر مرحلة من الأنماط الحالية.',
        'تعرّف على نوع اللغز من عنوانه ورمزه.',
        'استخدم التلميحات عند الحاجة ثم أكمل التحدي.',
      ],
    ),
    PuzzleType.memoryMatch: PuzzleGuideContent(
      title: 'اختبار الذاكرة',
      summary: 'اعثر على البطاقات المتطابقة بأقل عدد من المحاولات.',
      steps: [
        'اضغط بطاقة واحدة لكشف الرمز الموجود خلفها.',
        'اكشف بطاقة ثانية؛ إذا تطابقتا فسيبقى الزوج ظاهراً.',
        'تذكّر مواقع الرموز غير المتطابقة حتى تكشف كل الأزواج.',
      ],
    ),
    PuzzleType.visualPattern: PuzzleGuideContent(
      title: 'نمط بصري',
      summary: 'لاحظ التكرار والتغيّر في الأشكال والرموز.',
      steps: [
        'راقب ترتيب الأشكال والألوان واتجاهاتها.',
        'ابحث عن العنصر الذي يتكرر أو يتغير وفق قاعدة ثابتة.',
        'اختر الشكل الذي يكمل النمط وفق القاعدة المكتشفة.',
      ],
    ),
    PuzzleType.quickChoice: PuzzleGuideContent(
      title: 'تحدي سريع',
      summary: 'اختر الإجابة الصحيحة بعد قراءة السؤال بعناية.',
      steps: [
        'اقرأ السؤال كاملاً قبل لمس أي خيار.',
        'قارن الخيارات واستبعد ما يخالف المعطيات.',
        'اضغط الخيار الأنسب؛ يمكنك المحاولة مجدداً عند الخطأ.',
      ],
    ),
    PuzzleType.logicRiddle: PuzzleGuideContent(
      title: 'لغز استنتاج',
      summary: 'اجمع القرائن للوصول إلى نتيجة منطقية.',
      steps: [
        'قسّم اللغز إلى معلومات مؤكدة وأسئلة تحتاج إلى استنتاج.',
        'اربط القرائن ببعضها ولا تفترض معلومة لم يذكرها اللغز.',
        'اختر النتيجة التي تفسر جميع القرائن معاً.',
      ],
    ),
    PuzzleType.mazePath: PuzzleGuideContent(
      title: 'متاهة المسار',
      summary: 'ارسم طريقاً متصلاً من نقطة البداية إلى المخرج.',
      steps: [
        'ابدأ من علامة البداية وتحرك إلى خانة مجاورة فقط.',
        'تجنب الخانات المغلقة ولا تكرر خانة زرتها في المسار نفسه.',
        'يمكنك الرجوع خطوة عند الحاجة؛ الوصول إلى النهاية يكمل التحدي.',
      ],
    ),
    PuzzleType.oddOneOut: PuzzleGuideContent(
      title: 'اكتشف المختلف',
      summary: 'حدّد العنصر الذي لا ينتمي إلى بقية المجموعة.',
      steps: [
        'افهم العلاقة المشتركة بين معظم العناصر أولاً.',
        'اختبر كل عنصر وفق الفئة أو الوظيفة أو المعنى.',
        'اختر العنصر الوحيد الذي لا يشارك المجموعة في الرابط.',
      ],
    ),
    PuzzleType.sequenceChallenge: PuzzleGuideContent(
      title: 'أكمل التسلسل',
      summary: 'استنتج الخطوة التالية في النمط المعروض.',
      steps: [
        'لاحظ مقدار التغير بين العناصر المتتابعة.',
        'اختبر إن كانت القاعدة جمعاً أو طرحاً أو ضرباً أو تناوباً.',
        'طبّق القاعدة على آخر عنصر وأدخل ما يأتي بعده.',
      ],
    ),
    PuzzleType.pictureLogic: PuzzleGuideContent(
      title: 'منطق الصور',
      summary: 'حوّل الرموز المصورة إلى قيم ثم احسب الناتج.',
      steps: [
        'استخرج قيمة كل رمز من المعادلات أو القرائن المعروضة.',
        'عوّض عن الرموز بقيمها مع الحفاظ على ترتيب العمليات.',
        'احسب الناتج النهائي ثم اختر أو أدخل الإجابة الصحيحة.',
      ],
    ),
    PuzzleType.connectPairs: PuzzleGuideContent(
      title: 'توصيل العلاقات',
      summary: 'اربط كل عنصر بنظيره الصحيح.',
      steps: [
        'ابدأ بالزوج الذي تبدو علاقته أوضح من غيره.',
        'اضغط العنصر الأول ثم العنصر الذي يناسبه في الطرف الآخر.',
        'راجع الروابط المتبقية؛ المطلوب إكمال جميع الأزواج دون تكرار.',
      ],
    ),
    PuzzleType.commonLink: PuzzleGuideContent(
      title: 'الرابط المشترك',
      summary: 'ابحث عن فكرة واحدة تجمع العناصر المعروضة.',
      steps: [
        'اقرأ كل العناصر ولا تعتمد على أول عنصر وحده.',
        'ابحث عن فئة أو استخدام أو معنى مشترك بينها.',
        'اختر الرابط الذي يفسر جميع العناصر بأقل استثناءات.',
      ],
    ),
    PuzzleType.multiSelect: PuzzleGuideContent(
      title: 'اختر كل ما ينتمي',
      summary: 'حدّد جميع العناصر التي تحقق الشرط.',
      steps: [
        'اقرأ الشرط وحدد صفات العنصر المطلوب.',
        'افحص كل خيار بشكل مستقل؛ قد تكون هناك عدة إجابات صحيحة.',
        'حدّد كل الخيارات المناسبة فقط ثم أكّد اختيارك.',
      ],
    ),
    PuzzleType.sequenceOrder: PuzzleGuideContent(
      title: 'رتّب بالتسلسل',
      summary: 'ضع العناصر في ترتيبها المنطقي أو الزمني الصحيح.',
      steps: [
        'حدّد معيار الترتيب: زمن، حجم، خطوات، أو تسلسل منطقي.',
        'ابحث عن نقطة البداية والنهاية ثم رتّب العناصر بينهما.',
        'راجع الترتيب كاملاً قبل تأكيد الإجابة.',
      ],
    ),
  };

  static PuzzleGuideContent forType(PuzzleType type) => content[type]!;

  static Future<void> showFirstVisit(
    BuildContext context,
    PuzzleType type,
  ) async {
    try {
      if (await FirstRunService.modeTutorialWasSeen(type.dbName) ||
          !context.mounted) {
        return;
      }
      await show(context, type);
      await FirstRunService.markModeTutorialSeen(type.dbName);
    } catch (error, stack) {
      // A first-run preference failure must never prevent the player from
      // entering or continuing a puzzle.
      debugPrint('PUZZLE GUIDE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
  }

  static Future<void> show(BuildContext context, PuzzleType type) async {
    final guide = forType(type);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: LughzTheme.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: LughzTheme.mint.withOpacity(.13),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(type.icon, style: const TextStyle(fontSize: 29)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        guide.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        guide.summary,
                        style: const TextStyle(
                          color: LughzTheme.muted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            for (var i = 0; i < guide.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 29,
                      height: 29,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: LughzTheme.violet.withOpacity(.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: LughzTheme.mint,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        guide.steps[i],
                        style: const TextStyle(height: 1.55, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            FilledButton.icon(
              onPressed: () => Navigator.pop(sheetContext),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('فهمت، لنبدأ'),
              style: FilledButton.styleFrom(
                backgroundColor: LughzTheme.mint,
                foregroundColor: const Color(0xFF102A31),
                minimumSize: const Size.fromHeight(49),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

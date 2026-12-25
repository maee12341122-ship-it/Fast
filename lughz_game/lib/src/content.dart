import 'dart:math';

import 'package:flutter/material.dart';

import 'models.dart';
import 'content_extra.dart';
import 'content_v3.dart';
import 'content_phase6.dart';
import 'content_phase7.dart';
import 'generated_catalogue_1000.dart';

final _baseWorlds = <WorldInfo>[
  const WorldInfo(
    id: 1,
    name: 'بوابة البدايات',
    subtitle: 'اكتشف قوة ملاحظتك',
    emoji: '🌱',
    color: Color(0xFF5CC9A7),
    levelCount: 50,
  ),
  const WorldInfo(
    id: 2,
    name: 'حديقة الأسرار',
    subtitle: 'كل تفصيلة تقود إلى حل',
    emoji: '🌿',
    color: Color(0xFF83B7A0),
    levelCount: 50,
  ),
  const WorldInfo(
    id: 3,
    name: 'سوق الحكايات',
    subtitle: 'لغة وأمثال وأشياء',
    emoji: '🏺',
    color: Color(0xFFFFBE69),
    levelCount: 50,
  ),
  const WorldInfo(
    id: 4,
    name: 'مرصد النجوم',
    subtitle: 'فكر خارج المألوف',
    emoji: '🌌',
    color: Color(0xFF9E9BEE),
    levelCount: 50,
  ),
  const WorldInfo(
    id: 5,
    name: 'دهليز العباقرة',
    subtitle: 'تحديات مركبة',
    emoji: '🧠',
    color: Color(0xFFFF9186),
    levelCount: 50,
  ),
  const WorldInfo(
    id: 6,
    name: 'خزنة النور',
    subtitle: 'الاختبار الكبير',
    emoji: '🏆',
    color: Color(0xFFFFD36B),
    levelCount: 50,
  ),
  ...extraWorlds,
  ...phase4Worlds,
  ...catalogue1000Worlds,
];

/// Journey order. Specialist worlds branch from their prerequisite worlds.
const _worldDisplayOrder = <int>[
  1,
  2,
  11,
  3,
  15,
  4,
  12,
  5,
  13,
  6,
  7,
  8,
  14,
  9,
  10,
  16,
  17,
  18,
  19,
  20,
];

final worlds = <WorldInfo>[
  for (final id in _worldDisplayOrder)
    _baseWorlds.firstWhere((world) => world.id == id),
];

WorldInfo? worldById(int id) {
  for (final world in worlds) {
    if (world.id == id) return world;
  }
  return null;
}

/// Country labels used by the world map. The artwork is illustrative.
const _worldCountries = <int, ({String code, String name, String flag})>{
  1: (code: 'SA', name: 'السعودية', flag: '🇸🇦'),
  2: (code: 'EG', name: 'مصر', flag: '🇪🇬'),
  3: (code: 'MA', name: 'المغرب', flag: '🇲🇦'),
  4: (code: 'JP', name: 'اليابان', flag: '🇯🇵'),
  5: (code: 'IT', name: 'إيطاليا', flag: '🇮🇹'),
  6: (code: 'FR', name: 'فرنسا', flag: '🇫🇷'),
  7: (code: 'DE', name: 'ألمانيا', flag: '🇩🇪'),
  8: (code: 'TR', name: 'تركيا', flag: '🇹🇷'),
  9: (code: 'AU', name: 'أستراليا', flag: '🇦🇺'),
  10: (code: 'US', name: 'الولايات المتحدة', flag: '🇺🇸'),
  11: (code: 'IN', name: 'الهند', flag: '🇮🇳'),
  12: (code: 'BR', name: 'البرازيل', flag: '🇧🇷'),
  13: (code: 'GR', name: 'اليونان', flag: '🇬🇷'),
  14: (code: 'CA', name: 'كندا', flag: '🇨🇦'),
  15: (code: 'GB', name: 'المملكة المتحدة', flag: '🇬🇧'),
  16: (code: 'AE', name: 'الإمارات', flag: '🇦🇪'),
  17: (code: 'ES', name: 'إسبانيا', flag: '🇪🇸'),
  18: (code: 'MX', name: 'المكسيك', flag: '🇲🇽'),
  19: (code: 'ZA', name: 'جنوب أفريقيا', flag: '🇿🇦'),
  20: (code: 'ID', name: 'إندونيسيا', flag: '🇮🇩'),
};

String countryNameForWorld(WorldInfo world) =>
    world.countryName?.trim().isNotEmpty == true
        ? world.countryName!.trim()
        : (_worldCountries[world.id]?.name ?? world.name);

String countryCodeForWorld(WorldInfo world) =>
    world.countryCode?.trim().isNotEmpty == true
        ? world.countryCode!.trim().toUpperCase()
        : (_worldCountries[world.id]?.code ?? '');

String countryFlagForWorld(WorldInfo world) =>
    _worldCountries[world.id]?.flag ?? '🌍';

final levels = <PuzzleLevel>[
  const PuzzleLevel(
    id: 'L001',
    world: 1,
    number: 1,
    type: PuzzleType.pictureWord,
    difficulty: 1,
    title: 'فاكهة الشمس',
    clue: 'فاكهة صفراء يحبها القرود',
    emoji: '🍌',
    letters: ['م', 'و', 'ز', 'ت', 'ب'],
    answer: 'موز',
    hint: 'تبدأ بحرف الميم',
  ),
  const PuzzleLevel(
    id: 'L002',
    world: 1,
    number: 2,
    type: PuzzleType.pictureWord,
    difficulty: 1,
    title: 'رفيق وفي',
    clue: 'حيوان أليف يحرس البيت',
    emoji: '🐕',
    letters: ['ك', 'ل', 'ب', 'س', 'م'],
    answer: 'كلب',
    hint: 'ثلاثة أحرف، يبدأ بالكاف',
  ),
  const PuzzleLevel(
    id: 'L003',
    world: 1,
    number: 3,
    type: PuzzleType.letterGrid,
    difficulty: 1,
    title: 'شيء نقرأه',
    clue: 'نجمع الحروف لنصل إلى شيء نقرأه',
    emoji: '📖',
    letters: ['ك', 'ت', 'ا', 'ب', 'ر'],
    answer: 'كتاب',
    hint: 'يوجد في المكتبة',
  ),
  const PuzzleLevel(
    id: 'L004',
    world: 1,
    number: 4,
    type: PuzzleType.password,
    difficulty: 2,
    title: 'سر الوقت',
    clue: 'له عقارب ولا يجرح، ويخبرك بالوقت',
    emoji: '⏰',
    letters: ['س', 'ا', 'ع', 'ة', 'ب'],
    answer: 'ساعة',
    hint: 'تلبس في المعصم أو تعلق على الحائط',
  ),
  const PuzzleLevel(
    id: 'L005',
    world: 2,
    number: 1,
    type: PuzzleType.pictureWord,
    difficulty: 1,
    title: 'ملك الغابة',
    clue: 'حيوان قوي له لبدة',
    emoji: '🦁',
    letters: ['أ', 'س', 'د', 'ر', 'ن'],
    answer: 'أسد',
    hint: 'ثلاثة أحرف',
  ),
  const PuzzleLevel(
    id: 'L006',
    world: 2,
    number: 2,
    type: PuzzleType.letterGrid,
    difficulty: 2,
    title: 'طقس جميل',
    clue: 'ينزل من السحاب ويروي الأرض',
    emoji: '🌧️',
    letters: ['م', 'ط', 'ر', 'س', 'ب'],
    answer: 'مطر',
    hint: 'يأتي في الشتاء',
  ),
  const PuzzleLevel(
    id: 'L007',
    world: 2,
    number: 3,
    type: PuzzleType.proverb,
    difficulty: 2,
    title: 'حكمة معروفة',
    clue: 'أكمل المعنى: الوقت كـ ...',
    emoji: '⌛',
    letters: ['ذ', 'ه', 'ب', 'ف', 'ض'],
    answer: 'ذهب',
    hint: 'معدن ثمين أصفر',
  ),
  const PuzzleLevel(
    id: 'L008',
    world: 2,
    number: 4,
    type: PuzzleType.crossword,
    difficulty: 2,
    title: 'مكان المعرفة',
    clue: 'مكان مليء بالكتب والقراءة',
    emoji: '🏛️',
    letters: ['م', 'ك', 'ت', 'ب', 'ة'],
    answer: 'مكتبة',
    hint: 'تبدأ بميم وتنتهي بتاء مربوطة',
  ),
  const PuzzleLevel(
    id: 'L009',
    world: 3,
    number: 1,
    type: PuzzleType.pictureWord,
    difficulty: 2,
    title: 'ضيف الصباح',
    clue: 'مشروب ساخن يبدأ به كثيرون يومهم',
    emoji: '☕',
    letters: ['ق', 'ه', 'و', 'ة', 'ش'],
    answer: 'قهوة',
    hint: 'أربع حروف',
  ),
  const PuzzleLevel(
    id: 'L010',
    world: 3,
    number: 2,
    type: PuzzleType.proverb,
    difficulty: 3,
    title: 'مثل مشهور',
    clue: 'ما الشيء الذي يزداد كلما أخذت منه؟',
    emoji: '🕳️',
    letters: ['ح', 'ف', 'ر', 'ة', 'ب'],
    answer: 'حفرة',
    hint: 'تجدها في الأرض',
  ),
  const PuzzleLevel(
    id: 'L011',
    world: 3,
    number: 3,
    type: PuzzleType.password,
    difficulty: 3,
    title: 'لغة بلا صوت',
    clue: 'تتحدث بها الألوان والخطوط والرسوم',
    emoji: '🎨',
    letters: ['ف', 'ن', 'ل', 'غ', 'ة'],
    answer: 'فن',
    hint: 'كلمتان؟ لا، كلمة من حرفين',
  ),
  const PuzzleLevel(
    id: 'L012',
    world: 3,
    number: 4,
    type: PuzzleType.treasure,
    difficulty: 3,
    title: 'مفتاح الخزنة',
    clue: 'شيء نستخدمه لفتح الباب، وقد يكون معدنيًا',
    emoji: '🗝️',
    letters: ['م', 'ف', 'ت', 'ا', 'ح'],
    answer: 'مفتاح',
    hint: 'خمسة أحرف',
  ),
  const PuzzleLevel(
    id: 'L013',
    world: 4,
    number: 1,
    type: PuzzleType.letterGrid,
    difficulty: 3,
    title: 'فوقنا دائمًا',
    clue: 'فضاء نرى فيه الشمس والنجوم',
    emoji: '🌌',
    letters: ['س', 'م', 'ا', 'ء', 'ر'],
    answer: 'سماء',
    hint: 'أربع حروف',
  ),
  const PuzzleLevel(
    id: 'L014',
    world: 4,
    number: 2,
    type: PuzzleType.crossword,
    difficulty: 3,
    title: 'وسيلة سفر',
    clue: 'تطير في الجو وتنقل المسافرين',
    emoji: '✈️',
    letters: ['ط', 'ا', 'ئ', 'ر', 'ة'],
    answer: 'طائرة',
    hint: 'تبدأ بطاء',
  ),
  const PuzzleLevel(
    id: 'L015',
    world: 4,
    number: 3,
    type: PuzzleType.proverb,
    difficulty: 4,
    title: 'قوة التعاون',
    clue: 'مجموعة من الأشخاص يعملون معًا لتحقيق هدف',
    emoji: '🤝',
    letters: ['ف', 'ر', 'ي', 'ق', 'م'],
    answer: 'فريق',
    hint: 'خمسة أحرف',
  ),
  const PuzzleLevel(
    id: 'L016',
    world: 4,
    number: 4,
    type: PuzzleType.treasure,
    difficulty: 4,
    title: 'كنز الطبيعة',
    clue: 'مورد ثمين لا تستمر الحياة بدونه',
    emoji: '💧',
    letters: ['م', 'ا', 'ء', 'ن', 'و'],
    answer: 'ماء',
    hint: 'ثلاثة أحرف',
  ),
  const PuzzleLevel(
    id: 'L017',
    world: 5,
    number: 1,
    type: PuzzleType.password,
    difficulty: 4,
    title: 'عقل متحرك',
    clue: 'عملية استخدام العقل للوصول إلى نتيجة',
    emoji: '💡',
    letters: ['ت', 'ف', 'ك', 'ي', 'ر'],
    answer: 'تفكير',
    hint: 'تبدأ بتاء',
  ),
  const PuzzleLevel(
    id: 'L018',
    world: 5,
    number: 2,
    type: PuzzleType.letterGrid,
    difficulty: 4,
    title: 'حول العالم',
    clue: 'خطوط طول وعرض تساعدنا على معرفة الأماكن',
    emoji: '🌍',
    letters: ['خ', 'ر', 'ي', 'ط', 'ة'],
    answer: 'خريطة',
    hint: 'خمسة أحرف',
  ),
  const PuzzleLevel(
    id: 'L019',
    world: 5,
    number: 3,
    type: PuzzleType.crossword,
    difficulty: 4,
    title: 'مفتاح المعرفة',
    clue: 'نطرح الأسئلة ونبحث عن الإجابات لاكتسابها',
    emoji: '🔎',
    letters: ['ب', 'ح', 'ث', 'ع', 'ل'],
    answer: 'بحث',
    hint: 'ثلاثة أحرف',
  ),
  const PuzzleLevel(
    id: 'L020',
    world: 5,
    number: 4,
    type: PuzzleType.treasure,
    difficulty: 5,
    title: 'الصندوق الغامض',
    clue: 'شيء لا تراه لكنه يربط الأجهزة بالعالم',
    emoji: '📡',
    letters: ['إ', 'ن', 'ت', 'ر', 'ن', 'ت'],
    answer: 'انترنت',
    hint: 'شبكة عالمية',
  ),
  const PuzzleLevel(
    id: 'L021',
    world: 6,
    number: 1,
    type: PuzzleType.proverb,
    difficulty: 5,
    title: 'قيمة لا تشترى',
    clue: 'صفة تجعل الآخرين يثقون بك ويحترمونك',
    emoji: '🤍',
    letters: ['ص', 'د', 'ق', 'أ', 'م'],
    answer: 'صدق',
    hint: 'ثلاثة أحرف',
  ),
  const PuzzleLevel(
    id: 'L022',
    world: 6,
    number: 2,
    type: PuzzleType.password,
    difficulty: 5,
    title: 'لغز الضوء',
    clue: 'نراه ولا نمسكه، ويختفي في الظلام',
    emoji: '✨',
    letters: ['ض', 'و', 'ء', 'ص', 'و'],
    answer: 'ضوء',
    hint: 'ثلاثة أحرف',
  ),
  const PuzzleLevel(
    id: 'L023',
    world: 6,
    number: 3,
    type: PuzzleType.crossword,
    difficulty: 5,
    title: 'طريق النجاح',
    clue: 'الاستمرار في العمل رغم الصعوبات',
    emoji: '🧗',
    letters: ['م', 'ث', 'ا', 'ب', 'ر', 'ة'],
    answer: 'مثابرة',
    hint: 'خمسة أحرف',
  ),
  const PuzzleLevel(
    id: 'L024',
    world: 6,
    number: 4,
    type: PuzzleType.treasure,
    difficulty: 5,
    title: 'الجوهرة الأخيرة',
    clue: 'قدرة على ابتكار أفكار وحلول جديدة',
    emoji: '💎',
    letters: ['إ', 'ب', 'د', 'ا', 'ع'],
    answer: 'إبداع',
    hint: 'خمسة أحرف',
  ),
  const PuzzleLevel(
    id: 'L025',
    world: 6,
    number: 5,
    type: PuzzleType.logicRiddle,
    difficulty: 3,
    title: 'الحقيبة المفقودة',
    clue: 'وجدت حقيبة في الممر وبداخل جيبها بطاقة تعريف. ما الدليل الأوضح لمعرفة صاحبها؟',
    emoji: '🧳',
    letters: [],
    answer: 'الاسم المكتوب على البطاقة',
    hint: 'ابدأ بالمعلومة التي تحدد شخصاً بعينه.',
    options: ['لون الحقيبة', 'الاسم المكتوب على البطاقة', 'حجم الحقيبة', 'مكان العثور عليها'],
    correctChoice: 1,
  ),
  const PuzzleLevel(
    id: 'L026',
    world: 6,
    number: 6,
    type: PuzzleType.logicRiddle,
    difficulty: 3,
    title: 'لغز الصندوق',
    clue: 'ثلاثة صناديق ألوانها أحمر وأزرق وأخضر. عرفت أن المفتاح ليس في الأحمر ولا الأخضر. أين هو؟',
    emoji: '🗝️',
    letters: [],
    answer: 'الصندوق الأزرق',
    hint: 'استبعد الصندوقين المذكورين في الدليل.',
    options: ["الصندوق الأزرق", "الأحمر", "الأخضر", "لا يمكن تحديده"],
    correctChoice: 0,
  ),
  const PuzzleLevel(
    id: 'L027',
    world: 6,
    number: 7,
    type: PuzzleType.memoryMatch,
    difficulty: 3,
    title: 'اختبر ذاكرتك',
    clue: 'اكشف البطاقات وطابق كل رمز مع مثيله.',
    emoji: '🧠',
    letters: [],
    answer: 'memory',
    hint: 'تذكر أماكن الرموز المتشابهة',
    memoryCards: ['🍎', '⭐', '🍎', '🚀', '⭐', '🚀', '🌙', '🌙'],
  ),
  const PuzzleLevel(
    id: 'L028',
    world: 6,
    number: 8,
    type: PuzzleType.visualPattern,
    difficulty: 4,
    title: 'النمط المختلف',
    clue: 'أي شكل يكمل النمط: دائرة، مربع، دائرة، مربع، ؟',
    emoji: '🔷',
    letters: [],
    answer: 'دائرة',
    hint: 'يتناوب شكلان',
    options: ['مثلث', 'دائرة', 'نجمة', 'مربع'],
    correctChoice: 1,
  ),
  const PuzzleLevel(
    id: 'L029',
    world: 6,
    number: 9,
    type: PuzzleType.quickChoice,
    difficulty: 4,
    title: 'تحدي الملاحظة',
    clue: 'أي كلمة لا تنتمي إلى المجموعة؟ تفاح، موز، عنب، كرسي',
    emoji: '⚡',
    letters: [],
    answer: 'كرسي',
    hint: 'ثلاث كلمات أسماء فواكه',
    options: ['تفاح', 'موز', 'عنب', 'كرسي'],
    correctChoice: 3,
  ),
  const PuzzleLevel(
    id: 'L030',
    world: 6,
    number: 10,
    type: PuzzleType.logicRiddle,
    difficulty: 5,
    title: 'الملاحظة المؤكدة',
    clue: 'دخلت غرفة فوجدت النافذة مفتوحة والستارة تتحرك. أي عبارة تصف شيئاً تراه مباشرة؟',
    emoji: '🪟',
    letters: [],
    answer: 'النافذة مفتوحة',
    hint: 'اختر ما يمكن رؤيته دون افتراض السبب.',
    options: ['النافذة مفتوحة', 'شخص فتح النافذة قبل قليل', 'الهواء قوي خارج المبنى', 'صاحب الغرفة غادر مسرعاً'],
    correctChoice: 0,
  ),
  ...extraLevels,
  ...phase4Levels,
  ...phase6Levels,
  ...generatedCatalogueLevels,
];

List<PuzzleLevel> levelsForWorld(int worldId) =>
    levels.where((level) => level.world == worldId).toList();

PuzzleLevel? levelById(String id) {
  for (final level in levels) {
    if (level.id == id) return level;
  }
  return null;
}

List<String> shuffledLetters(PuzzleLevel level) {
  final result = [...level.letters];
  result.shuffle(Random(level.id.hashCode));
  return result;
}

/// World that must be completed before [worldId] opens, or null if open.
int? prerequisiteWorldId(int worldId) {
  final world = worldById(worldId);
  if (world == null) return null;
  if (world.unlockAfter != null) return world.unlockAfter;
  return worlds.isEmpty || worldId <= worlds.first.id ? null : worldId - 1;
}

/// Crosswords numbered 51..55 are optional mastery challenges within each
/// world. They are available after the original 50 stages but must not revoke
/// an already-unlocked next world or block the main journey after stage 50.
bool isWorldCrosswordBonus(PuzzleLevel level) =>
    level.type == PuzzleType.crossword && level.number >= 51 && level.number <= 55;

/// A world opens after its original 50-stage journey is complete. Optional
/// crossword challenges never relock a world that a player already reached.
bool isWorldUnlocked(int worldId, Set<String> completedIds) {
  final prerequisite = prerequisiteWorldId(worldId);
  if (prerequisite == null) return true;
  final previous = levelsForWorld(prerequisite)
      .where((level) => level.number <= 50)
      .toList();
  return previous.isNotEmpty &&
      previous.every((level) => completedIds.contains(level.id));
}

/// Levels within an open world unlock in sequence. The five crossword bonus
/// levels still unlock in order after stage 50, but remain optional to the
/// main journey's world-to-world progression.
bool isLevelUnlocked(PuzzleLevel level, Set<String> completedIds) {
  if (!isWorldUnlocked(level.world, completedIds)) return false;
  final previous = levels
      .where((item) => item.world == level.world && item.number < level.number)
      .toList()
    ..sort((a, b) => b.number.compareTo(a.number));
  return previous.isEmpty || completedIds.contains(previous.first.id);
}

/// First unfinished main-journey stage. Optional crosswords are surfaced only
/// after all standard stages are complete or when the player opens a world.
PuzzleLevel nextPlayableLevel(Set<String> completedIds) {
  for (final world in worlds) {
    for (final level in levelsForWorld(world.id)) {
      if (isWorldCrosswordBonus(level)) continue;
      if (!completedIds.contains(level.id) &&
          isLevelUnlocked(level, completedIds)) {
        return level;
      }
    }
  }
  // Once the full standard journey is complete, offer the first unfinished
  // optional crossword instead of returning the last (possibly completed) ID.
  for (final world in worlds) {
    for (final level in levelsForWorld(world.id)) {
      if (!isWorldCrosswordBonus(level)) continue;
      if (!completedIds.contains(level.id) &&
          isLevelUnlocked(level, completedIds)) {
        return level;
      }
    }
  }
  if (levels.isNotEmpty) return levels.last;
  return _fallbackLevel;
}

/// Returns the next playable catalogue stage after [currentLevelId].
/// This is used for sequential play and replay/daily-challenge completion so
/// the player never gets sent back to the first unfinished earlier stage.
PuzzleLevel? nextPlayableLevelAfter(
  String currentLevelId,
  Set<String> completedIds,
) {
  final currentIndex = levels.indexWhere((level) => level.id == currentLevelId);
  if (currentIndex < 0) {
    final fallback = nextPlayableLevel(completedIds);
    return fallback.id == currentLevelId ? null : fallback;
  }

  // Use the same branched world order shown on the Journey map, rather than
  // the storage order of the catalogue (which groups worlds by numeric ID).
  final orderedLevels = <PuzzleLevel>[
    for (final world in worlds)
      ...((levelsForWorld(world.id).toList()
        ..sort((a, b) => a.number.compareTo(b.number)))),
  ];
  final orderedCurrentIndex =
      orderedLevels.indexWhere((level) => level.id == currentLevelId);
  final startIndex = orderedCurrentIndex >= 0 ? orderedCurrentIndex : currentIndex;

  final current = orderedLevels[startIndex];
  final continuingOptionalCrossword = isWorldCrosswordBonus(current);
  for (var i = startIndex + 1; i < orderedLevels.length; i++) {
    final candidate = orderedLevels[i];
    if (isWorldCrosswordBonus(candidate)) {
      // Continue the five-stage crossword sequence only when the player
      // explicitly entered it. Do not divert normal stage-50 completion into
      // optional content in the previous world.
      if (!continuingOptionalCrossword || candidate.world != current.world) {
        continue;
      }
    }
    if (!completedIds.contains(candidate.id) &&
        isLevelUnlocked(candidate, completedIds)) {
      return candidate;
    }
  }

  final fallback = nextPlayableLevel(completedIds);
  return fallback.id == currentLevelId ? null : fallback;
}

const fallbackWorld = WorldInfo(
  id: 1,
  name: 'بوابة البدايات',
  subtitle: 'اكتشف قوة ملاحظتك',
  emoji: '🌱',
  color: Color(0xFF5CC9A7),
  levelCount: 50,
);

/// Used only if the catalogue is momentarily empty, so screens never crash.
const _fallbackLevel = PuzzleLevel(
  id: 'L001',
  world: 1,
  number: 1,
  type: PuzzleType.pictureWord,
  difficulty: 1,
  title: 'فاكهة الشمس',
  clue: 'فاكهة صفراء يحبها القرود',
  emoji: '🍌',
  letters: ['م', 'و', 'ز', 'ت', 'ب'],
  answer: 'موز',
  hint: 'تبدأ بحرف الميم',
);

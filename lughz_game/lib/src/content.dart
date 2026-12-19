import 'dart:math';
import 'package:flutter/material.dart';
import 'models.dart';
import 'content_extra.dart';
import 'content_v3.dart';

final _baseWorlds = <WorldInfo>[
  WorldInfo(
      id: 1,
      name: 'بوابة البدايات',
      subtitle: 'اكتشف قوة ملاحظتك',
      emoji: '🌱',
      color: Color(0xFF5CC9A7),
      levelCount: 4),
  WorldInfo(
      id: 2,
      name: 'حديقة الأسرار',
      subtitle: 'كل تفصيلة تقود إلى حل',
      emoji: '🌿',
      color: Color(0xFF83B7A0),
      levelCount: 4),
  WorldInfo(
      id: 3,
      name: 'سوق الحكايات',
      subtitle: 'لغة وأمثال وأشياء',
      emoji: '🏺',
      color: Color(0xFFFFBE69),
      levelCount: 4),
  WorldInfo(
      id: 4,
      name: 'مرصد النجوم',
      subtitle: 'فكر خارج المألوف',
      emoji: '🌌',
      color: Color(0xFF9E9BEE),
      levelCount: 4),
  WorldInfo(
      id: 5,
      name: 'دهليز العباقرة',
      subtitle: 'تحديات مركبة',
      emoji: '🧠',
      color: Color(0xFFFF9186),
      levelCount: 4),
  WorldInfo(
      id: 6,
      name: 'خزنة النور',
      subtitle: 'الاختبار الكبير',
      emoji: '🏆',
      color: Color(0xFFFFD36B),
      levelCount: 10),
  ...extraWorlds,
  ...phase4Worlds,
];

/// Order of the journey map. New worlds branch off earlier ones (see
/// [WorldInfo.unlockAfter]) and are shown next to the world that opens them.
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
  16
];

final worlds = <WorldInfo>[
  for (final id in _worldDisplayOrder)
    _baseWorlds.firstWhere((w) => w.id == id),
];

WorldInfo? worldById(int id) {
  for (final world in worlds) {
    if (world.id == id) return world;
  }
  return null;
}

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
      hint: 'تبدأ بحرف الميم'),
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
      hint: 'ثلاثة أحرف، يبدأ بالكاف'),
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
      hint: 'يوجد في المكتبة'),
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
      hint: 'تلبس في المعصم أو تعلق على الحائط'),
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
      hint: 'ثلاثة أحرف'),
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
      hint: 'يأتي في الشتاء'),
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
      hint: 'معدن ثمين أصفر'),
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
      hint: 'تبدأ بميم وتنتهي بتاء مربوطة'),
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
      hint: 'أربع حروف'),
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
      hint: 'تجدها في الأرض'),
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
      hint: 'كلمتان؟ لا، كلمة من حرفين'),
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
      hint: 'خمسة أحرف'),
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
      hint: 'أربع حروف'),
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
      hint: 'تبدأ بطاء'),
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
      hint: 'خمسة أحرف'),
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
      hint: 'ثلاثة أحرف'),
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
      hint: 'تبدأ بتاء'),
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
      hint: 'خمسة أحرف'),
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
      hint: 'ثلاثة أحرف'),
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
      hint: 'شبكة عالمية'),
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
      hint: 'ثلاثة أحرف'),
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
      hint: 'ثلاثة أحرف'),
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
      hint: 'خمسة أحرف'),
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
      hint: 'خمسة أحرف'),
  const PuzzleLevel(
      id: 'L025',
      world: 6,
      number: 5,
      type: PuzzleType.numberPattern,
      difficulty: 3,
      title: 'أكمل التسلسل',
      clue: 'ما الرقم الذي يكمل النمط: 2، 4، 6، 8، ؟',
      emoji: '🔢',
      letters: [],
      answer: '10',
      hint: 'أضف 2 في كل مرة',
      options: ['9', '10', '12', '14'],
      correctChoice: 1),
  const PuzzleLevel(
      id: 'L026',
      world: 6,
      number: 6,
      type: PuzzleType.mathChallenge,
      difficulty: 3,
      title: 'حساب ذهني',
      clue: 'إذا كان معك 3 صناديق، في كل صندوق 4 كرات، فكم كرة لديك؟',
      emoji: '🧮',
      letters: [],
      answer: '12',
      hint: 'اضرب عدد الصناديق في عدد الكرات',
      options: ['7', '10', '12', '16'],
      correctChoice: 2),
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
      memoryCards: ['🍎', '⭐', '🍎', '🚀', '⭐', '🚀']),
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
      correctChoice: 1),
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
      correctChoice: 3),
  const PuzzleLevel(
      id: 'L030',
      world: 6,
      number: 10,
      type: PuzzleType.numberPattern,
      difficulty: 5,
      title: 'لغز الأعداد',
      clue: 'ما العدد التالي: 1، 1، 2، 3، 5، ؟',
      emoji: '🧩',
      letters: [],
      answer: '8',
      hint: 'اجمع العددين السابقين',
      options: ['6', '7', '8', '9'],
      correctChoice: 2),
  ...extraLevels,
  ...phase4Levels,
];

List<PuzzleLevel> levelsForWorld(int worldId) =>
    levels.where((e) => e.world == worldId).toList();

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

/// World that must be completed before [worldId] opens, or null when the world
/// is open from the start.
int? prerequisiteWorldId(int worldId) {
  final world = worldById(worldId);
  if (world == null) return null;
  if (world.unlockAfter != null) return world.unlockAfter;
  return worldId <= worlds.first.id ? null : worldId - 1;
}

/// A world opens only after every level in its prerequisite world is completed.
bool isWorldUnlocked(int worldId, Set<String> completedIds) {
  final prerequisite = prerequisiteWorldId(worldId);
  if (prerequisite == null) return true;
  final previous = levelsForWorld(prerequisite);
  return previous.isNotEmpty &&
      previous.every((level) => completedIds.contains(level.id));
}

/// Levels within an open world are unlocked in sequence.
bool isLevelUnlocked(PuzzleLevel level, Set<String> completedIds) {
  if (!isWorldUnlocked(level.world, completedIds)) return false;
  if (level.number <= 1) return true;
  final previous = levels.where(
      (item) => item.world == level.world && item.number == level.number - 1);
  return previous.isNotEmpty && completedIds.contains(previous.first.id);
}

/// First level that is not completed yet and can be played right now.
/// Falls back to the last level when everything is complete.
PuzzleLevel nextPlayableLevel(Set<String> completedIds) {
  for (final world in worlds) {
    for (final level in levelsForWorld(world.id)) {
      if (!completedIds.contains(level.id) &&
          isLevelUnlocked(level, completedIds)) {
        return level;
      }
    }
  }
  return levels.last;
}

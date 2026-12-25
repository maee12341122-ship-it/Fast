import 'package:flutter/material.dart';

enum PuzzleType {
  pictureWord,
  letterGrid,
  proverb,
  crossword,
  treasure,
  password,
  numberPattern,
  mathChallenge,
  memoryMatch,
  visualPattern,
  quickChoice,
  logicRiddle,
  mazePath,
  oddOneOut,
  sequenceChallenge,
  pictureLogic,
  connectPairs,
  commonLink,
  multiSelect,
  sequenceOrder,
}

/// Puzzle engines allowed in the current catalogue. The retired
/// numberPattern, sequenceChallenge and mathChallenge enum values remain only
/// for decoding older stored records; they are not offered for new stages.
const Set<PuzzleType> activePuzzleTypes = {
  PuzzleType.pictureWord,
  PuzzleType.letterGrid,
  PuzzleType.proverb,
  PuzzleType.crossword,
  PuzzleType.treasure,
  PuzzleType.password,
  PuzzleType.memoryMatch,
  PuzzleType.visualPattern,
  PuzzleType.quickChoice,
  PuzzleType.logicRiddle,
  PuzzleType.mazePath,
  PuzzleType.oddOneOut,
  PuzzleType.pictureLogic,
  PuzzleType.connectPairs,
  PuzzleType.commonLink,
  PuzzleType.multiSelect,
  PuzzleType.sequenceOrder,
};

extension PuzzleTypeLabel on PuzzleType {
  String get label => switch (this) {
        PuzzleType.pictureWord => 'صورة وكلمة',
        PuzzleType.letterGrid => 'شبكة الحروف',
        PuzzleType.proverb => 'أمثال وحكم',
        PuzzleType.crossword => 'كلمات متقاطعة',
        PuzzleType.treasure => 'مهمة الكنز',
        PuzzleType.password => 'كلمة السر',
        PuzzleType.numberPattern => 'تسلسل منطقي',
        PuzzleType.mathChallenge => 'تحدي رياضي',
        PuzzleType.memoryMatch => 'اختبار الذاكرة',
        PuzzleType.visualPattern => 'نمط بصري',
        PuzzleType.quickChoice => 'تحدي سريع',
        PuzzleType.logicRiddle => 'لغز استنتاج',
        PuzzleType.mazePath => 'متاهة المسار',
        PuzzleType.oddOneOut => 'اكتشف المختلف',
        PuzzleType.sequenceChallenge => 'أكمل التسلسل',
        PuzzleType.pictureLogic => 'منطق الصور',
        PuzzleType.connectPairs => 'توصيل العلاقات',
        PuzzleType.commonLink => 'الرابط المشترك',
        PuzzleType.multiSelect => 'اختر كل ما ينتمي',
        PuzzleType.sequenceOrder => 'رتّب بالتسلسل',
      };

  String get icon => switch (this) {
        PuzzleType.pictureWord => '🖼️',
        PuzzleType.letterGrid => '🔤',
        PuzzleType.proverb => '📜',
        PuzzleType.crossword => '🧩',
        PuzzleType.treasure => '🗝️',
        PuzzleType.password => '🔐',
        PuzzleType.numberPattern => '🔢',
        PuzzleType.mathChallenge => '➗',
        PuzzleType.memoryMatch => '🧠',
        PuzzleType.visualPattern => '🔷',
        PuzzleType.quickChoice => '⚡',
        PuzzleType.logicRiddle => '🕵️',
        PuzzleType.mazePath => '🧭',
        PuzzleType.oddOneOut => '👀',
        PuzzleType.sequenceChallenge => '🔁',
        PuzzleType.pictureLogic => '🧩',
        PuzzleType.connectPairs => '🌉',
        PuzzleType.commonLink => '🔗',
        PuzzleType.multiSelect => '✅',
        PuzzleType.sequenceOrder => '📶',
      };

  /// Value stored in `public.levels.game_type` on the server.
  String get dbName => switch (this) {
        PuzzleType.pictureWord => 'picture_word',
        PuzzleType.letterGrid => 'letter_grid',
        PuzzleType.proverb => 'proverb',
        PuzzleType.crossword => 'crossword',
        PuzzleType.treasure => 'treasure',
        PuzzleType.password => 'password',
        PuzzleType.numberPattern => 'number_pattern',
        PuzzleType.mathChallenge => 'math_challenge',
        PuzzleType.memoryMatch => 'memory_match',
        PuzzleType.visualPattern => 'visual_pattern',
        PuzzleType.quickChoice => 'quick_choice',
        PuzzleType.logicRiddle => 'logic_riddle',
        PuzzleType.mazePath => 'maze_path',
        PuzzleType.oddOneOut => 'odd_one_out',
        PuzzleType.sequenceChallenge => 'sequence_challenge',
        PuzzleType.pictureLogic => 'picture_logic',
        PuzzleType.connectPairs => 'connect_pairs',
        PuzzleType.commonLink => 'common_link',
        PuzzleType.multiSelect => 'multi_select',
        PuzzleType.sequenceOrder => 'sequence_order',
      };
}

/// One relation for a connect-pairs level: [left] belongs with [right].
class PairItem {
  const PairItem(this.left, this.right);
  final String left;
  final String right;
}

class PuzzleLevel {
  const PuzzleLevel({
    required this.id,
    required this.world,
    required this.number,
    required this.type,
    required this.difficulty,
    required this.title,
    required this.clue,
    required this.emoji,
    required this.letters,
    required this.answer,
    required this.hint,
    this.options = const [],
    this.correctChoice = 0,
    this.memoryCards = const [],
    this.mazeRows = 3,
    this.mazeCols = 3,
    this.mazeBlocked = const [],
    this.mazeStart = 0,
    this.mazeEnd = 8,
    this.pairs = const [],
    this.groupItems = const [],
    this.correctIndexes = const [],
    this.isRemote = false,
    this.secondHintText,
    this.imageUrl = '',
    this.answerLength = 0,
  });

  final String id;
  final int world;
  final int number;
  final PuzzleType type;
  final int difficulty;
  final String title;
  final String clue;
  final String emoji;
  final List<String> letters;
  final String answer;
  final String hint;
  final List<String> options;
  final int correctChoice;
  final List<String> memoryCards;
  final int mazeRows;
  final int mazeCols;
  final List<int> mazeBlocked;
  final int mazeStart;
  final int mazeEnd;

  /// connectPairs: the correct relations, in definition order.
  final List<PairItem> pairs;

  /// commonLink / multiSelect: the items shown to the player.
  /// sequenceOrder: the items listed in their CORRECT order (the screen shuffles them).
  final List<String> groupItems;

  /// multiSelect: indexes inside [groupItems] that belong to the answer set.
  final List<int> correctIndexes;
  final bool isRemote;
  final String? secondHintText;
  /// Public HTTPS image used by image-and-question stages.
  final String imageUrl;
  /// Public answer length for server-validated stages; the answer itself stays private.
  final int answerLength;
  int get solutionLength => answerLength > 0 ? answerLength : answer.runes.length;

  /// A second, stronger hint for the rewarded-hint slot. It narrows the
  /// reasoning path without directly exposing the answer. Content authors can
  /// later override this with a stage-specific hint when the catalogue moves
  /// to the versioned content format.
  String get secondHint => secondHintText?.trim().isNotEmpty == true
      ? secondHintText!.trim()
      : switch (type) {
        PuzzleType.pictureWord ||
        PuzzleType.letterGrid ||
        PuzzleType.proverb ||
        PuzzleType.crossword ||
        PuzzleType.treasure ||
        PuzzleType.password =>
          'جرّب تكوين الإجابة على مراحل، واستبعد الحروف التي لا تحتاجها. انتبه إلى ترتيب الحروف لا إلى وجودها فقط.',
        PuzzleType.numberPattern ||
        PuzzleType.mathChallenge ||
        PuzzleType.sequenceChallenge =>
          'اكتب العلاقة بين كل حدّين متتاليين، ثم اختبر هل تتكرر العملية نفسها أم تتغير وفق قاعدة ثابتة.',
        PuzzleType.memoryMatch =>
          'قسّم اللوحة ذهنياً إلى مناطق صغيرة، واحتفظ بموقع كل رمز رأيته قبل الانتقال إلى بطاقة جديدة.',
        PuzzleType.mazePath =>
          'تتبّع المسارات الممكنة من النهاية إلى البداية، وتجنب الممر الذي يجبرك على الرجوع إلى نقطة سبق أن زرتها.',
        PuzzleType.connectPairs =>
          'ابدأ بالعلاقات التي لا تحتمل أكثر من تفسير، ثم أكمل بقية الأزواج باستخدام الاستبعاد.',
        PuzzleType.commonLink =>
          'اختبر كل خيار على العناصر الأربعة جميعاً؛ يجب أن يفسّر الرابط كل عنصر دون استثناء.',
        PuzzleType.multiSelect =>
          'قيّم كل عنصر على حدة وفق التعريف، ولا تعتمد على التشابه الظاهري أو الانطباع الأول.',
        PuzzleType.sequenceOrder =>
          'حدّد معيار الترتيب أولاً، ثم قارن كل عنصر بالذي يسبقه والذي يليه قبل تثبيت التسلسل.',
        PuzzleType.visualPattern ||
        PuzzleType.pictureLogic ||
        PuzzleType.oddOneOut =>
          'راقب خاصية واحدة في كل مرة: الشكل أو الاتجاه أو العدد أو اللون، ثم قارن النمط كاملاً.',
        PuzzleType.quickChoice || PuzzleType.logicRiddle =>
          'حوّل كل معلومة في السؤال إلى شرط، ثم احذف الخيارات التي تخالف شرطاً واحداً على الأقل.',
      };
}

class WorldInfo {
  const WorldInfo({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.emoji,
    required this.color,
    required this.levelCount,
    this.unlockAfter,
    this.countryCode,
    this.countryName,
    this.themeColorHex,
    this.sortOrder,
    this.isRemote = false,
  });

  final int id;
  final String name;
  final String subtitle;
  final String emoji;
  final Color color;
  final int levelCount;

  /// World that must be fully completed first. When null the world follows
  /// the world whose id is `id - 1` (the original linear progression).
  final int? unlockAfter;
  final String? countryCode;
  final String? countryName;
  final String? themeColorHex;
  final int? sortOrder;
  final bool isRemote;
}


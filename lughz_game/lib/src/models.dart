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

enum CrosswordDirection { across, down }

/// One playable word in an intersecting picture-crossword board.
/// Column zero is the right-most column (Arabic reading direction).
class CrosswordEntry {
  const CrosswordEntry({
    required this.id,
    required this.row,
    required this.column,
    required this.direction,
    required this.answer,
    required this.clue,
  });

  final String id;
  final int row;
  final int column;
  final CrosswordDirection direction;
  final String answer;
  final String clue;

  int get length => answer.runes.length;

  CrosswordCellPosition cellAt(int index) => direction == CrosswordDirection.across
      ? CrosswordCellPosition(row, column + index)
      : CrosswordCellPosition(row + index, column);
}

class CrosswordCellPosition {
  const CrosswordCellPosition(this.row, this.column);
  final int row;
  final int column;

  @override
  bool operator ==(Object other) =>
      other is CrosswordCellPosition &&
      row == other.row && column == other.column;

  @override
  int get hashCode => Object.hash(row, column);
}

/// Layout and reusable letter bank for a complete, intersecting crossword.
/// Answers are part of bundled offline stages; CMS stages should publish only
/// geometry/clues and keep accepted answers in private.level_answers.
class CrosswordLayout {
  const CrosswordLayout({
    required this.rows,
    required this.columns,
    required this.entries,
    required this.letterBank,
  });

  final int rows;
  final int columns;
  final List<CrosswordEntry> entries;
  final List<String> letterBank;

  String get canonicalAnswer => entries.map((entry) => entry.answer).join();

  /// Validates the complete board before it is shown to a player.
  /// Every answer must fit inside the grid, share matching letters at every
  /// crossing, be connected to the other entries, and be formable from the
  /// reusable letter bank. This catches content-authoring mistakes early.
  bool get hasValidDimensions {
    if (rows <= 0 || rows > 12 || columns <= 0 || columns > 12 ||
        entries.length < 2 || letterBank.isEmpty) {
      return false;
    }

    final ids = <String>{};
    final cellLetters = <CrosswordCellPosition, String>{};
    final cellOwners = <CrosswordCellPosition, Set<String>>{};
    final graph = <String, Set<String>>{};
    final available = <String, int>{};
    for (final letter in letterBank) {
      available.update(letter, (count) => count + 1, ifAbsent: () => 1);
    }

    for (final entry in entries) {
      if (entry.id.trim().isEmpty || !ids.add(entry.id) ||
          entry.clue.trim().isEmpty || entry.length < 2) {
        return false;
      }
      graph[entry.id] = <String>{};
      final needed = <String, int>{};
      final runes = entry.answer.runes.toList();
      for (var index = 0; index < runes.length; index++) {
        final position = entry.cellAt(index);
        if (position.row < 0 || position.row >= rows ||
            position.column < 0 || position.column >= columns) {
          return false;
        }
        final letter = String.fromCharCode(runes[index]);
        final oldLetter = cellLetters[position];
        if (oldLetter != null && oldLetter != letter) return false;
        cellLetters[position] = letter;
        final owners = cellOwners.putIfAbsent(position, () => <String>{});
        for (final owner in owners) {
          graph[entry.id]!.add(owner);
          graph[owner]!.add(entry.id);
        }
        owners.add(entry.id);
        needed.update(letter, (count) => count + 1, ifAbsent: () => 1);
      }
      for (final item in needed.entries) {
        if ((available[item.key] ?? 0) < item.value) return false;
      }
    }

    // Every word must cross at least one other word, and no disconnected
    // group of slots may masquerade as one crossword board.
    if (graph.values.any((neighbours) => neighbours.isEmpty)) return false;
    final reached = <String>{entries.first.id};
    final pending = <String>[entries.first.id];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      for (final neighbour in graph[current] ?? const <String>{}) {
        if (reached.add(neighbour)) pending.add(neighbour);
      }
    }
    return reached.length == entries.length;
  }

  Map<CrosswordCellPosition, String> get answerGrid {
    final cells = <CrosswordCellPosition, String>{};
    for (final entry in entries) {
      final runes = entry.answer.runes.toList();
      for (var index = 0; index < runes.length; index++) {
        cells[entry.cellAt(index)] = String.fromCharCode(runes[index]);
      }
    }
    return cells;
  }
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
    this.crosswordLayout,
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
  final CrosswordLayout? crosswordLayout;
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


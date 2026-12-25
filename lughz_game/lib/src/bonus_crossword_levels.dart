import 'models.dart';

/// Small additive offline extension. The original 1,000 bundled catalogue
/// remains unchanged; these stages are installed by RemoteContentService after
/// its immutable 1,000-stage snapshot has been captured.
const bundledPictureCrosswordLevels = <PuzzleLevel>[
  PuzzleLevel(
    id: 'W20X01',
    world: 20,
    number: 51,
    type: PuzzleType.crossword,
    difficulty: 3,
    title: 'فن على أطراف الأصابع',
    clue: 'ما اسم فن الرقص الذي ترتبط به هذه الأحذية؟',
    emoji: '🩰',
    letters: ['ب', 'ا', 'ل', 'ي', 'ه', 'ر', 'م', 'ن', 'س', 'ت'],
    answer: 'باليه',
    hint: 'فكّر في العرض الفني الذي يعتمد على الوقوف على أطراف الأصابع.',
    secondHintText: 'الكلمة من خمسة أحرف وتبدأ بحرف الباء.',
    imageUrl: 'assets/images/crossword_ballet.png',
  ),
  PuzzleLevel(
    id: 'W20X02',
    world: 20,
    number: 52,
    type: PuzzleType.crossword,
    difficulty: 2,
    title: 'أثر أسود',
    clue: 'ما المادة التي تركت هذا الأثر الأسود؟',
    emoji: '🖋️',
    letters: ['ح', 'ب', 'ر', 'م', 'ل', 'ا', 'ن', 'ت'],
    answer: 'حبر',
    hint: 'تُستخدم هذه المادة في الأقلام والطباعة.',
    secondHintText: 'الإجابة من ثلاثة أحرف وتبدأ بحرف الحاء.',
    imageUrl: 'assets/images/crossword_ink.png',
  ),
  PuzzleLevel(
    id: 'W20X03',
    world: 20,
    number: 53,
    type: PuzzleType.crossword,
    difficulty: 3,
    title: 'صاحب المختبر',
    clue: 'ما المهنة التي يمثلها هذا الشخص؟',
    emoji: '🔬',
    letters: ['ع', 'ا', 'ل', 'م', 'ط', 'ب', 'ي', 'ر', 'س', 'ن'],
    answer: 'عالم',
    hint: 'يفحص الظواهر ويجري التجارب للوصول إلى معرفة جديدة.',
    secondHintText: 'الإجابة كلمة من أربعة أحرف تبدأ بحرف العين.',
    imageUrl: 'assets/images/crossword_scientist.png',
  ),
];

const bundledCrosswordStageIds = <String>{'W20X01', 'W20X02', 'W20X03'};

import 'models.dart';

String _phase6Id(int world, int number) => 'L${world * 100 + number}';

PuzzleLevel _choice({
  required int world,
  required int number,
  required PuzzleType type,
  required int difficulty,
  required String title,
  required String clue,
  required String emoji,
  required String hint,
  required List<String> options,
  required String answer,
}) => PuzzleLevel(
      id: _phase6Id(world, number),
      world: world,
      number: number,
      type: type,
      difficulty: difficulty,
      title: title,
      clue: clue,
      emoji: emoji,
      letters: const [],
      answer: answer,
      hint: hint,
      options: options,
      correctChoice: options.indexOf(answer),
    );

PuzzleLevel _select({
  required int world,
  required int number,
  required int difficulty,
  required String title,
  required String clue,
  required String emoji,
  required String hint,
  required List<String> items,
  required List<int> correct,
}) => PuzzleLevel(
      id: _phase6Id(world, number),
      world: world,
      number: number,
      type: PuzzleType.multiSelect,
      difficulty: difficulty,
      title: title,
      clue: clue,
      emoji: emoji,
      letters: const [],
      answer: correct.map((i) => items[i]).join('|'),
      hint: hint,
      groupItems: items,
      correctIndexes: correct,
    );

PuzzleLevel _ordered({
  required int world,
  required int number,
  required int difficulty,
  required String title,
  required String clue,
  required String emoji,
  required String hint,
  required List<String> items,
}) => PuzzleLevel(
      id: _phase6Id(world, number),
      world: world,
      number: number,
      type: PuzzleType.sequenceOrder,
      difficulty: difficulty,
      title: title,
      clue: clue,
      emoji: emoji,
      letters: const [],
      answer: items.join('|'),
      hint: hint,
      groupItems: items,
    );

/// Additional side routes make each specialist world a mixed-mode destination.
/// The original level IDs and their completion history are preserved.
final phase6Levels = <PuzzleLevel>[
  // World 8 — maze remains its signature mode, with logic and visual detours.
  _choice(world: 8, number: 11, type: PuzzleType.quickChoice, difficulty: 3,
      title: 'المخرج الآمن', clue: 'أمامك ثلاثة ممرات: الأول ينتهي بجدار مسدود، والثاني مغلق ببوابة، والثالث يصل إلى المخرج. أي ممر تختار؟',
      emoji: '🚪', hint: 'اختر الممر الوحيد الذي لا يعترضه حاجز.', options: ['الممر الأول','الممر الثاني','الممر الثالث','لا يمكن التحديد'], answer: 'الممر الثالث'),
  _choice(world: 8, number: 12, type: PuzzleType.visualPattern, difficulty: 4,
      title: 'انعكاس الاتجاه', clue: 'إذا انعكس السهم ↑ حول محور أفقي، إلى أين يشير؟',
      emoji: '↕️', hint: 'الانعكاس الأفقي يبدّل الأعلى بالأسفل.', options: ['↑','↓','←','→'], answer: '↓'),
  _choice(world: 8, number: 13, type: PuzzleType.logicRiddle, difficulty: 4,
      title: 'ثلاثة أبواب', clue: 'بابان يؤديان إلى طريق مسدود، وباب واحد إلى المخرج. على كل باب عبارة، وعبارة واحدة فقط صادقة. ما المعلومة التي تحتاجها قبل الاختيار؟',
      emoji: '🗝️', hint: 'لا توجد إجابة محددة دون معرفة العبارات المكتوبة على الأبواب.', options: ['لون الأبواب','نص العبارات','حجم المفاتيح','شكل الطريق'], answer: 'نص العبارات'),

  // World 11 — relations plus fast reasoning and classification.
  _choice(world: 11, number: 7, type: PuzzleType.quickChoice, difficulty: 3,
      title: 'صلة السبب والنتيجة', clue: 'أي علاقة تشبه: المطر ← نمو النبات؟', emoji: '🌱',
      hint: 'ابحث عن سبب يؤدي عادةً إلى نتيجة.', options: ['النار ← حرارة','كتاب ← رف','قلم ← حقيبة','باب ← نافذة'], answer: 'النار ← حرارة'),
  _choice(world: 11, number: 8, type: PuzzleType.logicRiddle, difficulty: 4,
      title: 'بطاقة الدخول', clue: 'كل من يحمل بطاقة زرقاء مدعو إلى قاعة القراءة. سارة تحمل بطاقة زرقاء. إلى أين يمكنها الدخول؟', emoji: '🎟️',
      hint: 'استخدم القاعدة المذكورة على الشخص الذي يحمل البطاقة.', options: ['قاعة القراءة','المطبخ','غرفة الصيانة','موقف السيارات'], answer: 'قاعة القراءة'),
  _choice(world: 11, number: 9, type: PuzzleType.oddOneOut, difficulty: 4,
      title: 'علاقة غير منتمية', clue: 'أي زوج لا ينتمي إلى المجموعة؟', emoji: '🔗',
      hint: 'ثلاثة أزواج تربطها علاقة الجزء بالكل.', options: ['عجلة — سيارة','صفحة — كتاب','الكتاب — قراءة','غصن — شجرة'], answer: 'الكتاب — قراءة'),

  // World 12 — linking, deduction, multiple selection.
  _choice(world: 12, number: 10, type: PuzzleType.logicRiddle, difficulty: 4,
      title: 'رابط الدليل', clue: 'وجدت آثار أقدام مبللة تبدأ عند الباب وتنتهي قرب النافذة. ما الملاحظة المباشرة؟', emoji: '👣',
      hint: 'اختر ما تصفه الآثار نفسها دون تخمين هوية صاحبها.', options: ['آثار أقدام مبللة قرب النافذة','دخل لص إلى الغرفة','صاحب الأثر كان خائفاً','الشخص يحمل حقيبة'], answer: 'آثار أقدام مبللة قرب النافذة'),
  _choice(world: 12, number: 11, type: PuzzleType.logicRiddle, difficulty: 5,
      title: 'حدود الاستنتاج', clue: 'كل الورود نباتات. بعض النباتات سامة. هل يلزم أن بعض الورود سامة؟', emoji: '🌹',
      hint: 'كلمة «بعض» لا تحدد أن المجموعة المقصودة هي الورود.', options: ['نعم بالضرورة','لا يمكن الجزم','كل الورود سامة','لا توجد نباتات سامة'], answer: 'لا يمكن الجزم'),
  _select(world: 12, number: 12, difficulty: 4, title: 'أدوات الملاحة', clue: 'اختر الأدوات التي تساعد على معرفة الطريق أو تحديد الاتجاه.', emoji: '🧭',
      hint: 'اختر ما يقدم إرشاداً مكانياً أو يوضح الوجهة.', items: ['البوصلة','الخريطة','المنظار','المظلة','المنارة'], correct: [0,1,2,4]),

  // World 13 — temporal order mixed with reasoning.
  _choice(world: 13, number: 7, type: PuzzleType.logicRiddle, difficulty: 3,
      title: 'ترتيب الرسالة', clue: 'في تعليمات رحلة: «استلم التذكرة، ثم اصعد الحافلة، ثم اجلس في المقعد». ما الخطوة التي تأتي بعد استلام التذكرة؟', emoji: '🚌',
      hint: 'اتبع ترتيب الخطوات كما ورد.', options: ["الصعود إلى الحافلة", "الجلوس في المقعد", "النزول من الحافلة", "شراء حقيبة"], answer: 'الصعود إلى الحافلة'),
  _ordered(world: 13, number: 8, difficulty: 4, title: 'مراحل نمو النبات', clue: 'رتّب المراحل من البداية إلى النهاية.', emoji: '🌿',
      hint: 'ابدأ بالبذرة ثم الإنبات فالنمو فالإزهار.', items: ['بذرة','إنبات','نبتة','إزهار']),
  _choice(world: 13, number: 9, type: PuzzleType.quickChoice, difficulty: 4,
      title: 'الأسبق تاريخياً', clue: 'أي حدث وقع أولاً؟', emoji: '📜',
      hint: 'قارن العصور لا أسماء الشخصيات.', options: ['اختراع الطباعة الحديثة','بناء الأهرامات','اختراع الهاتف','إطلاق أول قمر صناعي'], answer: 'بناء الأهرامات'),

  // World 14 — maze plus memory and visual observation.
  PuzzleLevel(id: 'L1407', world: 14, number: 7, type: PuzzleType.memoryMatch, difficulty: 4,
      title: 'ذاكرة الممرات', clue: 'اكشف البطاقات وطابق كل رمز مع نسخته.', emoji: '🧠', letters: const [], answer: 'memory',
      hint: 'قسّم اللوحة إلى صفوف واحفظ موقع كل رمز.', memoryCards: const ['🧭','🔑','🌙','🧭','🌙','🔑','🧩','🧩']),
  _choice(world: 14, number: 8, type: PuzzleType.visualPattern, difficulty: 4,
      title: 'تتابع الأشكال', clue: 'دائرة، مثلث، دائرة، مثلث، دائرة... ما الشكل التالي؟', emoji: '🔳',
      hint: 'يتناوب شكلان بالترتيب نفسه.', options: ['دائرة','مثلث','مربع','نجمة'], answer: 'مثلث'),
  _choice(world: 14, number: 9, type: PuzzleType.logicRiddle, difficulty: 5,
      title: 'اتجاه العودة', clue: 'وجدت علامة تشير إلى الشرق، وأنت تريد العودة إلى نقطة تقع غربك. في أي اتجاه تتحرك؟', emoji: '🧭',
      hint: 'تحرك عكس اتجاه الشرق.', options: ["الغرب", "الشمال", "الجنوب", "الشرق"], answer: 'الغرب'),

  // World 15 — language remains central, with logic and categorisation.
  _choice(world: 15, number: 9, type: PuzzleType.logicRiddle, difficulty: 3,
      title: 'معنى في السياق', clue: 'في عبارة «أضاءت الفكرة عقله»، ما المقصود بالإضاءة؟', emoji: '💡',
      hint: 'المعنى هنا مجازي وليس حسياً.', options: ['أشعل مصباحاً','فهم أمراً بوضوح','رأى الشمس','فتح النافذة'], answer: 'فهم أمراً بوضوح'),
  _choice(world: 15, number: 10, type: PuzzleType.oddOneOut, difficulty: 4,
      title: 'دخيل لغوي', clue: 'اختر الكلمة المختلفة من حيث نوعها.', emoji: '🔤',
      hint: 'ثلاث كلمات أسماء والرابعة فعل.', options: ['نافذة','حديقة','يكتب','قنديل'], answer: 'يكتب'),
  _choice(world: 15, number: 11, type: PuzzleType.quickChoice, difficulty: 4,
      title: 'مرادف دقيق', clue: 'أي كلمة أقرب إلى معنى «متأنٍ»؟', emoji: '📚',
      hint: 'المتأني لا يتعجل في قراره.', options: ['مندفع','متريث','متردد','غافل'], answer: 'متريث'),
];

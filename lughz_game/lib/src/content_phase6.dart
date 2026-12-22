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
      title: 'المخرج الأقصر', clue: 'أمامك ثلاثة ممرات: 4 خطوات، 6 خطوات، و4 خطوات مع بوابة مغلقة. أي ممر يصل بأقل عدد خطوات فعلية؟',
      emoji: '🚪', hint: 'لا تحسب الطريق الذي ينتهي عند بوابة مغلقة.', options: ['الممر الأول','الممر الثاني','الممر الثالث','كلها متساوية'], answer: 'الممر الأول'),
  _choice(world: 8, number: 12, type: PuzzleType.visualPattern, difficulty: 4,
      title: 'انعكاس الاتجاه', clue: 'إذا انعكس السهم ↑ حول محور أفقي، إلى أين يشير؟',
      emoji: '↕️', hint: 'الانعكاس الأفقي يبدّل الأعلى بالأسفل.', options: ['↑','↓','←','→'], answer: '↓'),
  _choice(world: 8, number: 13, type: PuzzleType.logicRiddle, difficulty: 4,
      title: 'ثلاثة أبواب', clue: 'بابان يؤديان إلى طريق مسدود، وباب واحد إلى المخرج. على كل باب عبارة، وعبارة واحدة فقط صادقة. ما المعلومة التي تحتاجها قبل الاختيار؟',
      emoji: '🗝️', hint: 'لا توجد إجابة محددة دون معرفة العبارات المكتوبة على الأبواب.', options: ['لون الأبواب','نص العبارات','حجم المفاتيح','عدد الخطوات'], answer: 'نص العبارات'),

  // World 11 — relations plus fast reasoning, numbers and classification.
  _choice(world: 11, number: 7, type: PuzzleType.quickChoice, difficulty: 3,
      title: 'صلة السبب والنتيجة', clue: 'أي علاقة تشبه: المطر ← نمو النبات؟', emoji: '🌱',
      hint: 'ابحث عن سبب يؤدي عادةً إلى نتيجة.', options: ['النار ← حرارة','كتاب ← رف','قلم ← حقيبة','باب ← نافذة'], answer: 'النار ← حرارة'),
  _choice(world: 11, number: 8, type: PuzzleType.logicRiddle, difficulty: 4,
      title: 'تقاطع الاهتمامات', clue: 'سألنا مجموعة عن هوايتين. أي معلومة نحتاجها لمعرفة من يمارس هواية واحدة على الأقل؟', emoji: '🧩',
      hint: 'تجنب عدّ الشخص نفسه مرتين.', options: ["أسماء من يمارس كل هواية دون تكرار", "لون ملابسهم", "أعمارهم فقط", "مكان جلوسهم"], answer: 'أسماء من يمارس كل هواية دون تكرار'),
  _choice(world: 11, number: 9, type: PuzzleType.oddOneOut, difficulty: 4,
      title: 'علاقة غير منتمية', clue: 'أي زوج لا ينتمي إلى المجموعة؟', emoji: '🔗',
      hint: 'ثلاثة أزواج تربطها علاقة الجزء بالكل.', options: ['عجلة — سيارة','صفحة — كتاب','الكتاب — قراءة','غصن — شجرة'], answer: 'الكتاب — قراءة'),

  // World 12 — linking, deduction, multiple selection.
  _choice(world: 12, number: 10, type: PuzzleType.numberPattern, difficulty: 4,
      title: 'رابط الأعداد', clue: '4، 9، 19، 39، ؟', emoji: '🔢',
      hint: 'ضاعف العدد ثم أضف واحداً.', options: ['69','77','79','81'], answer: '79'),
  _choice(world: 12, number: 11, type: PuzzleType.logicRiddle, difficulty: 5,
      title: 'استنتاج محسوب', clue: 'كل الورود نباتات. بعض النباتات سامة. هل يلزم أن بعض الورود سامة؟', emoji: '🌹',
      hint: 'كلمة «بعض» لا تحدد أن المجموعة المقصودة هي الورود.', options: ['نعم بالضرورة','لا يمكن الجزم','كل الورود سامة','لا توجد نباتات سامة'], answer: 'لا يمكن الجزم'),
  _select(world: 12, number: 12, difficulty: 4, title: 'مجموعة قابلة للقياس', clue: 'اختر وحدات قياس الزمن فقط.', emoji: '⏱️',
      hint: 'استبعد وحدات الطول والكتلة.', items: ['الثانية','الكيلومتر','الدقيقة','الغرام','الساعة'], correct: [0,2,4]),

  // World 13 — temporal order mixed with calculation and logic.
  _choice(world: 13, number: 7, type: PuzzleType.logicRiddle, difficulty: 3,
      title: 'ترتيب الرسالة', clue: 'في تعليمات رحلة: «استلم التذكرة، ثم اصعد الحافلة، ثم اجلس في المقعد». ما الخطوة التي تأتي بعد استلام التذكرة؟', emoji: '🚌',
      hint: 'اتبع ترتيب الخطوات كما ورد.', options: ["الصعود إلى الحافلة", "الجلوس في المقعد", "النزول من الحافلة", "شراء حقيبة"], answer: 'الصعود إلى الحافلة'),
  _ordered(world: 13, number: 8, difficulty: 4, title: 'مراحل نمو النبات', clue: 'رتّب المراحل من البداية إلى النهاية.', emoji: '🌿',
      hint: 'ابدأ بالبذرة ثم الإنبات فالنمو فالإزهار.', items: ['بذرة','إنبات','نبتة','إزهار']),
  _choice(world: 13, number: 9, type: PuzzleType.quickChoice, difficulty: 4,
      title: 'الأسبق تاريخياً', clue: 'أي حدث وقع أولاً؟', emoji: '📜',
      hint: 'قارن العصور لا أسماء الشخصيات.', options: ['اختراع الطباعة الحديثة','بناء الأهرامات','اختراع الهاتف','إطلاق أول قمر صناعي'], answer: 'بناء الأهرامات'),

  // World 14 — maze plus memory, observation and numerical reasoning.
  PuzzleLevel(id: 'L1407', world: 14, number: 7, type: PuzzleType.memoryMatch, difficulty: 4,
      title: 'ذاكرة الممرات', clue: 'اكشف البطاقات وطابق كل رمز مع نسخته.', emoji: '🧠', letters: const [], answer: 'memory',
      hint: 'قسّم اللوحة إلى صفوف واحفظ موقع كل رمز.', memoryCards: const ['🧭','🔑','🌙','🧭','🌙','🔑','🧩','🧩']),
  _choice(world: 14, number: 8, type: PuzzleType.visualPattern, difficulty: 4,
      title: 'خطوات متتابعة', clue: '1، 4، 9، 16، ؟', emoji: '🔳',
      hint: 'هذه مربعات أعداد صحيحة متتالية.', options: ['20','24','25','36'], answer: '25'),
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

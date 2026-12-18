import 'package:flutter/material.dart';
import 'models.dart';

const extraWorlds = <WorldInfo>[
  WorldInfo(id: 7, name: 'مختبر المنطق', subtitle: 'حلّل الأدلة واربط النتائج', emoji: '🔬', color: Color(0xFF55B8E8), levelCount: 10),
  WorldInfo(id: 8, name: 'متاهة المسارات', subtitle: 'خطط طريقك وتجاوز العقبات', emoji: '🧭', color: Color(0xFF9B85F5), levelCount: 10),
  WorldInfo(id: 9, name: 'معرض الصور', subtitle: 'العين تلاحظ والعقل يفسّر', emoji: '🖼️', color: Color(0xFFFF8EAA), levelCount: 10),
  WorldInfo(id: 10, name: 'قمة العباقرة', subtitle: 'تحديات مركبة لأصحاب العقول', emoji: '🏔️', color: Color(0xFFFFC857), levelCount: 10),
  WorldInfo(id: 11, name: 'جسر العلاقات', subtitle: 'اربط كل فكرة بما يكملها', emoji: '🔗', color: Color(0xFF55C7B0), levelCount: 6),
];

PuzzleLevel _choice({
  required int world, required int number, required PuzzleType type,
  required int difficulty, required String title, required String clue,
  required String emoji, required String hint, required List<String> options,
  required String answer,
}) => PuzzleLevel(
  id: 'L${(world * 100 + number).toString().padLeft(3, '0')}',
  world: world, number: number, type: type, difficulty: difficulty,
  title: title, clue: clue, emoji: emoji, letters: const [], answer: answer,
  hint: hint, options: options, correctChoice: options.indexOf(answer),
);

PuzzleLevel _maze(int number, String title, String clue, List<int> blocked) => PuzzleLevel(
  id: 'L${(800 + number).toString().padLeft(3, '0')}', world: 8, number: number,
  type: PuzzleType.mazePath, difficulty: 3 + (number ~/ 4), title: title,
  clue: clue, emoji: '🧭', letters: const [], answer: 'maze',
  hint: 'ابدأ من الخانة الخضراء، وتحرك خانة واحدة كل مرة حتى تصل للنهاية.',
  mazeRows: 3, mazeCols: 3, mazeBlocked: blocked, mazeStart: 0, mazeEnd: 8,
);

final extraLevels = <PuzzleLevel>[
  // World 7: reasoning, sequences and mathematics.
  _choice(world:7,number:1,type:PuzzleType.logicRiddle,difficulty:3,title:'أعمار متقاربة',clue:'أحمد أكبر من سامي، وسامي أكبر من مازن. من الأصغر؟',emoji:'🕵️',hint:'رتّب الأعمار من الأكبر إلى الأصغر.',options:['أحمد','سامي','مازن','لا يمكن التحديد'],answer:'مازن'),
  _choice(world:7,number:2,type:PuzzleType.sequenceChallenge,difficulty:3,title:'نمط متزايد',clue:'أكمل: 3، 6، 12، 24، ؟',emoji:'🔁',hint:'كل عدد يساوي ضعف السابق.',options:['30','36','48','54'],answer:'48'),
  _choice(world:7,number:3,type:PuzzleType.mathChallenge,difficulty:3,title:'تقسيم متساوٍ',clue:'24 قطعة وُزعت بالتساوي على 6 أشخاص. كم قطعة لكل شخص؟',emoji:'➗',hint:'اقسم 24 على 6.',options:['3','4','5','6'],answer:'4'),
  _choice(world:7,number:4,type:PuzzleType.oddOneOut,difficulty:3,title:'عنصر غريب',clue:'أي عدد مختلف عن البقية؟',emoji:'👀',hint:'ثلاثة أعداد تقبل القسمة على 2.',options:['14','18','21','26'],answer:'21'),
  _choice(world:7,number:5,type:PuzzleType.logicRiddle,difficulty:4,title:'الصناديق الثلاثة',clue:'صندوق أحمر وصندوق أزرق وصندوق أخضر. المفتاح ليس في الأحمر ولا الأخضر. أين المفتاح؟',emoji:'🗝️',hint:'استبعد الصندوقين المذكورين.',options:['الأحمر','الأزرق','الأخضر','خارج الصناديق'],answer:'الأزرق'),
  _choice(world:7,number:6,type:PuzzleType.numberPattern,difficulty:4,title:'مربعات الأعداد',clue:'1، 4، 9، 16، ؟',emoji:'🔢',hint:'هذه مربعات الأعداد 1 و2 و3 و4.',options:['20','24','25','30'],answer:'25'),
  _choice(world:7,number:7,type:PuzzleType.pictureLogic,difficulty:4,title:'قيمة الرموز',clue:'إذا كانت ⭐=2 و 🔺=3، فما قيمة ⭐ + 🔺 × 2؟',emoji:'⭐',hint:'نفّذ الضرب قبل الجمع.',options:['8','10','12','7'],answer:'8'),
  _choice(world:7,number:8,type:PuzzleType.sequenceChallenge,difficulty:4,title:'تسلسل الحروف',clue:'أ، ج، هـ، ز، ؟ ما الحرف التالي عند تخطي حرف كل مرة؟',emoji:'🔠',hint:'بعد ز تخطَّ حرفاً واحداً.',options:['ح','ط','ي','ك'],answer:'ط'),
  _choice(world:7,number:9,type:PuzzleType.mathChallenge,difficulty:5,title:'الوقت المتبقي',clue:'بدأ نشاط الساعة 10:20 واستمر 50 دقيقة. متى انتهى؟',emoji:'⏱️',hint:'أضف 40 دقيقة لتصل إلى 11:00 ثم 10 دقائق.',options:['11:00','11:10','11:20','12:10'],answer:'11:10'),
  _choice(world:7,number:10,type:PuzzleType.logicRiddle,difficulty:5,title:'استنتاج دقيق',clue:'كل الورود نباتات، وبعض النباتات سامة. هل نستطيع الجزم أن بعض الورود سامة؟',emoji:'🧠',hint:'المعلومة عن بعض النباتات لا تحدد أنها ورود.',options:['نعم دائماً','لا، لا يمكن الجزم','كل الورود سامة','كل النباتات ورود'],answer:'لا، لا يمكن الجزم'),

  // World 8: interactive path-finding mazes.
  _maze(1,'الممر الأول','اعثر على طريق متصل من البداية إلى بوابة الخروج.',[1,2,6,7]),
  _maze(2,'طريق الالتفاف','تجنب الخانات المحظورة واستخدم المسار المفتوح.',[3,6,7]),
  _maze(3,'بوابة الوسط','مر عبر الوسط للوصول إلى النهاية.',[2,3,6]),
  _maze(4,'ممر ضيق','لا تلمس الخانات الداكنة.',[1,2,6,7]),
  _maze(5,'طريق متعرج','خطط عدة حركات قبل أن تبدأ.',[3,6,7]),
  _maze(6,'الممر الأزرق','وصل البداية بالنهاية دون المرور بعائق.',[2,3,6]),
  _maze(7,'مفترق الطرق','اختر الطريق المفتوح واتبع الخانات المتجاورة.',[1,2,6,7]),
  _maze(8,'الممر الأخير','تحتاج إلى مسار متصل من خمس خطوات أو أكثر.',[3,6,7]),
  _maze(9,'اختبار الملاحة','ابحث عن أي مسار صحيح يصل إلى البوابة.',[2,3,6]),
  _maze(10,'خروج العباقرة','أكمل الطريق دون لمس أي عائق.',[1,2,6,7]),

  // World 9: visual reasoning and picture-based choice challenges.
  _choice(world:9,number:1,type:PuzzleType.visualPattern,difficulty:3,title:'تتابع الأشكال',clue:'🔴 🔵 🔴 🔵 🔴 ... ما الرمز التالي؟',emoji:'🔴',hint:'يتكرر لونان بالتناوب.',options:['🔴','🔵','🟢','🟡'],answer:'🔵'),
  _choice(world:9,number:2,type:PuzzleType.oddOneOut,difficulty:3,title:'من لا ينتمي؟',clue:'أي عنصر ليس وسيلة نقل؟',emoji:'🚗',hint:'ثلاثة عناصر تنقل الأشخاص.',options:['🚲','🚗','✈️','🍎'],answer:'🍎'),
  _choice(world:9,number:3,type:PuzzleType.pictureLogic,difficulty:3,title:'ظلّ الشيء',clue:'أي جسم يصنع ظلاً دائرياً عند النظر إليه من الأعلى؟',emoji:'⚽',hint:'اختر الجسم الكروي.',options:['📦','⚽','📏','📘'],answer:'⚽'),
  _choice(world:9,number:4,type:PuzzleType.visualPattern,difficulty:4,title:'عدد الزوايا',clue:'مثلث، مربع، خماسي، ؟ ما الشكل الذي له 6 زوايا؟',emoji:'🔷',hint:'يزداد عدد الزوايا واحدة كل مرة.',options:['مثلث','مربع','سداسي','دائرة'],answer:'سداسي'),
  PuzzleLevel(id:'L905',world:9,number:5,type:PuzzleType.memoryMatch,difficulty:4,title:'ذاكرة الرموز',clue:'اكشف البطاقات وطابق كل رمز مع نسخته.',emoji:'🧠',letters:const [],answer:'memory',hint:'ركز على مواقع الرموز المتشابهة.',memoryCards:const ['🌙','🍀','🌙','🎈','🍀','🎈']),
  _choice(world:9,number:6,type:PuzzleType.oddOneOut,difficulty:4,title:'ألوان الطبيعة',clue:'أي لون لا يظهر في قوس قزح التقليدي؟',emoji:'🌈',hint:'قوس قزح يتكون من ألوان الطيف.',options:['أحمر','أخضر','وردي','أزرق'],answer:'وردي'),
  _choice(world:9,number:7,type:PuzzleType.visualPattern,difficulty:4,title:'اتجاه السهم',clue:'↑ ثم → ثم ↓ ثم ← ثم ؟',emoji:'🧭',hint:'يدور السهم ربع دورة كل مرة.',options:['↑','→','↓','←'],answer:'↑'),
  _choice(world:9,number:8,type:PuzzleType.pictureLogic,difficulty:5,title:'علاقة متشابهة',clue:'القفاز لليد مثل الحذاء لـ...؟',emoji:'🧤',hint:'ما الجزء الذي نلبس فيه الحذاء؟',options:['الرأس','القدم','الكتف','اليد'],answer:'القدم'),
  _choice(world:9,number:9,type:PuzzleType.oddOneOut,difficulty:5,title:'مجموعة مختلفة',clue:'أي كلمة ليست من أسماء الكواكب؟',emoji:'🪐',hint:'الشمس نجم وليست كوكباً.',options:['المريخ','الزهرة','الشمس','زحل'],answer:'الشمس'),
  _choice(world:9,number:10,type:PuzzleType.visualPattern,difficulty:5,title:'نمط متداخل',clue:'2، 3، 5، 8، 12، ؟',emoji:'🧩',hint:'الفروق هي 1 ثم 2 ثم 3 ثم 4.',options:['15','16','17','18'],answer:'17'),

  // World 10: advanced mixed challenges.
  _choice(world:10,number:1,type:PuzzleType.logicRiddle,difficulty:4,title:'ثلاثة مفاتيح',clue:'لديك ثلاثة مفاتيح وواحد فقط يفتح الباب. ما أقل عدد تجارب مضمون لمعرفة المفتاح الصحيح؟',emoji:'🔑',hint:'جرّب مفتاحين؛ إن لم يفتح أي منهما فالثالث هو الصحيح.',options:['1','2','3','4'],answer:'2'),
  _choice(world:10,number:2,type:PuzzleType.sequenceChallenge,difficulty:4,title:'نمط مركب',clue:'2، 6، 12، 20، 30، ؟',emoji:'🔢',hint:'الأعداد ناتجة عن n × (n+1).',options:['36','40','42','44'],answer:'42'),
  _choice(world:10,number:3,type:PuzzleType.mathChallenge,difficulty:4,title:'سعر بعد الخصم',clue:'سعر كتاب 200، حصلت على خصم 25%. كم تدفع؟',emoji:'💰',hint:'ربع 200 يساوي 50.',options:['125','150','160','175'],answer:'150'),
  _choice(world:10,number:4,type:PuzzleType.logicRiddle,difficulty:5,title:'صدق وكذب',clue:'قال شخص: «أنا أكذب الآن». ما الوصف المنطقي الأقرب لهذه العبارة؟',emoji:'🎭',hint:'تأمل التناقض الناتج عن صدق العبارة أو كذبها.',options:['صحيحة دائماً','خاطئة دائماً','مفارقة منطقية','حقيقة حسابية'],answer:'مفارقة منطقية'),
  _choice(world:10,number:5,type:PuzzleType.numberPattern,difficulty:5,title:'فروق متتابعة',clue:'1، 2، 4، 7، 11، ؟',emoji:'📈',hint:'أضف 1 ثم 2 ثم 3 ثم 4 ثم 5.',options:['15','16','17','18'],answer:'16'),
  _choice(world:10,number:6,type:PuzzleType.mathChallenge,difficulty:5,title:'مسألة إنتاج',clue:'5 آلات تصنع 5 قطع في 5 دقائق. كم دقيقة تحتاج 100 آلة لصنع 100 قطعة؟',emoji:'⚙️',hint:'كل آلة تصنع قطعة في خمس دقائق.',options:['5 دقائق','20 دقيقة','100 دقيقة','500 دقيقة'],answer:'5 دقائق'),
  _choice(world:10,number:7,type:PuzzleType.oddOneOut,difficulty:5,title:'تصنيف الأعداد',clue:'أي عدد ليس أولياً؟',emoji:'🧮',hint:'العدد الأولي له قاسمان موجبان فقط.',options:['11','13','17','21'],answer:'21'),
  _choice(world:10,number:8,type:PuzzleType.pictureLogic,difficulty:5,title:'ساعة متقدمة',clue:'إذا كانت الساعة 3:15، فما الزاوية الأصغر تقريباً بين عقربي الساعة؟',emoji:'🕒',hint:'عقرب الدقائق عند 90 درجة، وعقرب الساعات بعد 90 بقليل.',options:['0°','7.5°','15°','30°'],answer:'7.5°'),
  PuzzleLevel(id:'L1009',world:10,number:9,type:PuzzleType.memoryMatch,difficulty:5,title:'ذاكرة النخبة',clue:'طابق الرموز المتشابهة بأقل عدد من المحاولات.',emoji:'🧠',letters:const [],answer:'memory',hint:'لاحظ أماكن الرموز ولا تتسرع.',memoryCards:const ['♟️','💎','🚀','♟️','🚀','💎','🌟','🌟']),
  _choice(world:10,number:10,type:PuzzleType.logicRiddle,difficulty:5,title:'تحدي الخاتمة',clue:'إذا كان كل الناجحين مجتهدين، وبعض المجتهدين مبدعين، فهل كل الناجحين مبدعون؟',emoji:'🏆',hint:'لا يمكن تعميم صفة بعض المجتهدين على الجميع.',options:['نعم بالضرورة','لا يمكن الجزم','لا أحد مبدع','كل المبدعين ناجحون'],answer:'لا يمكن الجزم'),

  // World 11: genuine drag-free pair-linking challenges.
  PuzzleLevel(id:'L1101',world:11,number:1,type:PuzzleType.connectPairs,difficulty:2,title:'علاقات يومية',clue:'صل كل شيء بما يرتبط به.',emoji:'🔗',letters:const [],answer:'pairs',hint:'فكر في الاستخدام الطبيعي لكل عنصر.',options:const ['قلم::كتابة','مفتاح::قفل','فرشاة::أسنان','ملعقة::طعام']),
  PuzzleLevel(id:'L1102',world:11,number:2,type:PuzzleType.connectPairs,difficulty:3,title:'عواصم عربية',clue:'اربط الدولة بعاصمتها.',emoji:'🌍',letters:const [],answer:'pairs',hint:'تذكر عواصم الدول العربية.',options:const ['اليمن::صنعاء','مصر::القاهرة','عُمان::مسقط','الأردن::عمّان']),
  PuzzleLevel(id:'L1103',world:11,number:3,type:PuzzleType.connectPairs,difficulty:3,title:'علوم وطبيعة',clue:'صل المفهوم بما يصفه.',emoji:'🔬',letters:const [],answer:'pairs',hint:'فكر في وظيفة كل مفهوم أو تعريفه.',options:const ['الجاذبية::جذب الأجسام','التبخر::تحول السائل إلى غاز','الجذر::امتصاص الماء','القلب::ضخ الدم']),
  PuzzleLevel(id:'L1104',world:11,number:4,type:PuzzleType.connectPairs,difficulty:4,title:'أدوات ووظائف',clue:'لكل أداة وظيفة محددة. اكتشف الروابط.',emoji:'🧰',letters:const [],answer:'pairs',hint:'تخيل كيف تستخدم كل أداة.',options:const ['ميزان::قياس الوزن','بوصلة::تحديد الاتجاه','مجهر::تكبير الأشياء الدقيقة','مقياس حرارة::قياس الحرارة']),
  PuzzleLevel(id:'L1105',world:11,number:5,type:PuzzleType.connectPairs,difficulty:4,title:'مفاهيم متقابلة',clue:'صل كل كلمة بمقابلها الصحيح.',emoji:'⚖️',letters:const [],answer:'pairs',hint:'ابحث عن التضاد في المعنى.',options:const ['ليل::نهار','قديم::حديث','صعود::هبوط','اتساع::ضيق']),
  PuzzleLevel(id:'L1106',world:11,number:6,type:PuzzleType.connectPairs,difficulty:5,title:'اختبار الروابط',clue:'اربط كل مجال بالمعلومة المناسبة بدقة.',emoji:'🏆',letters:const [],answer:'pairs',hint:'استبعد الروابط غير المنطقية واحدة تلو الأخرى.',options:const ['الفلك::دراسة الأجرام السماوية','النحو::قواعد اللغة','الهندسة::الأشكال والقياسات','الأحياء::الكائنات الحية']),
];

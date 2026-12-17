-- LUGHZ expanded game systems and secure online progress.
-- Apply after 001_lughz_core.sql and 002_live_ops.sql in the new LUGHZ Supabase project.

alter table public.levels drop constraint if exists levels_game_type_check;
alter table public.levels add constraint levels_game_type_check check (game_type in (
  'picture_word','letter_grid','proverb','crossword','treasure','password',
  'number_pattern','math_challenge','memory_match','visual_pattern','quick_choice',
  'logic_riddle','maze_path','odd_one_out','sequence_challenge','picture_logic'
));


insert into public.worlds(id,title,subtitle,sort_order,is_published) values (1,'بوابة البدايات','اكتشف قوة ملاحظتك',1,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (2,'حديقة الأسرار','كل تفصيلة تقود إلى حل',2,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (3,'سوق الحكايات','لغة وأمثال وأشياء',3,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (4,'مرصد النجوم','فكر خارج المألوف',4,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (5,'دهليز العباقرة','تحديات مركبة',5,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (6,'خزنة النور','الاختبار الكبير',6,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (7,'مختبر المنطق','حلّل الأدلة واربط النتائج',7,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (8,'متاهة المسارات','خطط طريقك وتجاوز العقبات',8,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (9,'معرض الصور','العين تلاحظ والعقل يفسّر',9,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;
insert into public.worlds(id,title,subtitle,sort_order,is_published) values (10,'قمة العباقرة','تحديات مركبة لأصحاب العقول',10,true) on conflict (id) do update set title=excluded.title,subtitle=excluded.subtitle,sort_order=excluded.sort_order,is_published=true;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L001',1,1,'picture_word',1,'فاكهة الشمس','فاكهة صفراء يحبها القرود','{"emoji":"🍌","letters":["م","و","ز","ت","ب"]}'::jsonb,6,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L001',array['موز']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L002',1,2,'picture_word',1,'رفيق وفي','حيوان أليف يحرس البيت','{"emoji":"🐕","letters":["ك","ل","ب","س","م"]}'::jsonb,6,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L002',array['كلب']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L003',1,3,'letter_grid',1,'شيء نقرأه','نجمع الحروف لنصل إلى شيء نقرأه','{"emoji":"📖","letters":["ك","ت","ا","ب","ر"]}'::jsonb,6,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L003',array['كتاب']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L004',1,4,'password',2,'سر الوقت','له عقارب ولا يجرح، ويخبرك بالوقت','{"emoji":"⏰","letters":["س","ا","ع","ة","ب"]}'::jsonb,7,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L004',array['ساعة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L005',2,1,'picture_word',1,'ملك الغابة','حيوان قوي له لبدة','{"emoji":"🦁","letters":["أ","س","د","ر","ن"]}'::jsonb,6,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L005',array['أسد']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L006',2,2,'letter_grid',2,'طقس جميل','ينزل من السحاب ويروي الأرض','{"emoji":"🌧️","letters":["م","ط","ر","س","ب"]}'::jsonb,7,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L006',array['مطر']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L007',2,3,'proverb',2,'حكمة معروفة','أكمل المعنى: الوقت كـ ...','{"emoji":"⌛","letters":["ذ","ه","ب","ف","ض"]}'::jsonb,7,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L007',array['ذهب']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L008',2,4,'crossword',2,'مكان المعرفة','مكان مليء بالكتب والقراءة','{"emoji":"🏛️","letters":["م","ك","ت","ب","ة"]}'::jsonb,7,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L008',array['مكتبة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L009',3,1,'picture_word',2,'ضيف الصباح','مشروب ساخن يبدأ به كثيرون يومهم','{"emoji":"☕","letters":["ق","ه","و","ة","ش"]}'::jsonb,7,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L009',array['قهوة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L010',3,2,'proverb',3,'مثل مشهور','ما الشيء الذي يزداد كلما أخذت منه؟','{"emoji":"🕳️","letters":["ح","ف","ر","ة","ب"]}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L010',array['حفرة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L011',3,3,'password',3,'لغة بلا صوت','تتحدث بها الألوان والخطوط والرسوم','{"emoji":"🎨","letters":["ف","ن","ل","غ","ة"]}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L011',array['فن']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L012',3,4,'treasure',3,'مفتاح الخزنة','شيء نستخدمه لفتح الباب، وقد يكون معدنيًا','{"emoji":"🗝️","letters":["م","ف","ت","ا","ح"]}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L012',array['مفتاح']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L013',4,1,'letter_grid',3,'فوقنا دائمًا','فضاء نرى فيه الشمس والنجوم','{"emoji":"🌌","letters":["س","م","ا","ء","ر"]}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L013',array['سماء']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L014',4,2,'crossword',3,'وسيلة سفر','تطير في الجو وتنقل المسافرين','{"emoji":"✈️","letters":["ط","ا","ئ","ر","ة"]}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L014',array['طائرة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L015',4,3,'proverb',4,'قوة التعاون','مجموعة من الأشخاص يعملون معًا لتحقيق هدف','{"emoji":"🤝","letters":["ف","ر","ي","ق","م"]}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L015',array['فريق']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L016',4,4,'treasure',4,'كنز الطبيعة','مورد ثمين لا تستمر الحياة بدونه','{"emoji":"💧","letters":["م","ا","ء","ن","و"]}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L016',array['ماء']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L017',5,1,'password',4,'عقل متحرك','عملية استخدام العقل للوصول إلى نتيجة','{"emoji":"💡","letters":["ت","ف","ك","ي","ر"]}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L017',array['تفكير']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L018',5,2,'letter_grid',4,'حول العالم','خطوط طول وعرض تساعدنا على معرفة الأماكن','{"emoji":"🌍","letters":["خ","ر","ي","ط","ة"]}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L018',array['خريطة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L019',5,3,'crossword',4,'مفتاح المعرفة','نطرح الأسئلة ونبحث عن الإجابات لاكتسابها','{"emoji":"🔎","letters":["ب","ح","ث","ع","ل"]}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L019',array['بحث']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L020',5,4,'treasure',5,'الصندوق الغامض','شيء لا تراه لكنه يربط الأجهزة بالعالم','{"emoji":"📡","letters":["إ","ن","ت","ر","ن","ت"]}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L020',array['انترنت']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L021',6,1,'proverb',5,'قيمة لا تشترى','صفة تجعل الآخرين يثقون بك ويحترمونك','{"emoji":"🤍","letters":["ص","د","ق","أ","م"]}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L021',array['صدق']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L022',6,2,'password',5,'لغز الضوء','نراه ولا نمسكه، ويختفي في الظلام','{"emoji":"✨","letters":["ض","و","ء","ص","و"]}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L022',array['ضوء']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L023',6,3,'crossword',5,'طريق النجاح','الاستمرار في العمل رغم الصعوبات','{"emoji":"🧗","letters":["م","ث","ا","ب","ر","ة"]}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L023',array['مثابرة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L024',6,4,'treasure',5,'الجوهرة الأخيرة','قدرة على ابتكار أفكار وحلول جديدة','{"emoji":"💎","letters":["إ","ب","د","ا","ع"]}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L024',array['إبداع']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L025',6,5,'number_pattern',3,'أكمل التسلسل','ما الرقم الذي يكمل النمط: 2، 4، 6، 8، ؟','{"emoji":"🔢","letters":[],"options":["9","10","12","14"],"correctChoice":1}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L025',array['10']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L026',6,6,'math_challenge',3,'حساب ذهني','إذا كان معك 3 صناديق، في كل صندوق 4 كرات، فكم كرة لديك؟','{"emoji":"🧮","letters":[],"options":["7","10","12","16"],"correctChoice":2}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L026',array['12']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L027',6,7,'memory_match',3,'اختبر ذاكرتك','اكشف البطاقات وطابق كل رمز مع مثيله.','{"emoji":"🧠","letters":[],"memoryCards":["🍎","⭐","🍎","🚀","⭐","🚀"]}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L027',array['memory']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L028',6,8,'visual_pattern',4,'النمط المختلف','أي شكل يكمل النمط: دائرة، مربع، دائرة، مربع، ؟','{"emoji":"🔷","letters":[],"options":["مثلث","دائرة","نجمة","مربع"],"correctChoice":1}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L028',array['دائرة']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L029',6,9,'quick_choice',4,'تحدي الملاحظة','أي كلمة لا تنتمي إلى المجموعة؟ تفاح، موز، عنب، كرسي','{"emoji":"⚡","letters":[],"options":["تفاح","موز","عنب","كرسي"],"correctChoice":3}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L029',array['كرسي']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L030',6,10,'number_pattern',5,'لغز الأعداد','ما العدد التالي: 1، 1، 2، 3، 5، ؟','{"emoji":"🧩","letters":[],"options":["6","7","8","9"],"correctChoice":2}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L030',array['8']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L701',7,1,'logic_riddle',3,'أعمار متقاربة','أحمد أكبر من سامي، وسامي أكبر من مازن. من الأصغر؟','{"emoji":"🕵️","options":["أحمد","سامي","مازن","لا يمكن التحديد"],"correctChoice":2}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L701',array['مازن']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L702',7,2,'sequence_challenge',3,'نمط متزايد','أكمل: 3، 6، 12، 24، ؟','{"emoji":"🔁","options":["30","36","48","54"],"correctChoice":2}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L702',array['48']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L703',7,3,'math_challenge',3,'تقسيم متساوٍ','24 قطعة وُزعت بالتساوي على 6 أشخاص. كم قطعة لكل شخص؟','{"emoji":"➗","options":["3","4","5","6"],"correctChoice":1}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L703',array['4']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L704',7,4,'odd_one_out',3,'عنصر غريب','أي عدد مختلف عن البقية؟','{"emoji":"👀","options":["14","18","21","26"],"correctChoice":2}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L704',array['21']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L705',7,5,'logic_riddle',4,'الصناديق الثلاثة','صندوق أحمر وصندوق أزرق وصندوق أخضر. المفتاح ليس في الأحمر ولا الأخضر. أين المفتاح؟','{"emoji":"🗝️","options":["الأحمر","الأزرق","الأخضر","خارج الصناديق"],"correctChoice":1}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L705',array['الأزرق']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L706',7,6,'number_pattern',4,'مربعات الأعداد','1، 4، 9، 16، ؟','{"emoji":"🔢","options":["20","24","25","30"],"correctChoice":2}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L706',array['25']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L707',7,7,'picture_logic',4,'قيمة الرموز','إذا كانت ⭐=2 و 🔺=3، فما قيمة ⭐ + 🔺 × 2؟','{"emoji":"⭐","options":["8","10","12","7"],"correctChoice":0}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L707',array['8']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L708',7,8,'sequence_challenge',4,'تسلسل الحروف','أ، ج، هـ، ز، ؟ ما الحرف التالي عند تخطي حرف كل مرة؟','{"emoji":"🔠","options":["ح","ط","ي","ك"],"correctChoice":1}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L708',array['ط']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L709',7,9,'math_challenge',5,'الوقت المتبقي','بدأ نشاط الساعة 10:20 واستمر 50 دقيقة. متى انتهى؟','{"emoji":"⏱️","options":["11:00","11:10","11:20","12:10"],"correctChoice":1}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L709',array['11:10']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L710',7,10,'logic_riddle',5,'استنتاج دقيق','كل الورود نباتات، وبعض النباتات سامة. هل نستطيع الجزم أن بعض الورود سامة؟','{"emoji":"🧠","options":["نعم دائماً","لا، لا يمكن الجزم","كل الورود سامة","كل النباتات ورود"],"correctChoice":1}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L710',array['لا، لا يمكن الجزم']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L801',8,1,'maze_path',3,'الممر الأول','اعثر على طريق متصل من البداية إلى بوابة الخروج.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[1,2,6,7],"mazeStart":0,"mazeEnd":8}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L801',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L802',8,2,'maze_path',3,'طريق الالتفاف','تجنب الخانات المحظورة واستخدم المسار المفتوح.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[3,6,7],"mazeStart":0,"mazeEnd":8}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L802',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L803',8,3,'maze_path',3,'بوابة الوسط','مر عبر الوسط للوصول إلى النهاية.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[2,3,6],"mazeStart":0,"mazeEnd":8}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L803',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L804',8,4,'maze_path',4,'ممر ضيق','لا تلمس الخانات الداكنة.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[1,2,6,7],"mazeStart":0,"mazeEnd":8}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L804',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L805',8,5,'maze_path',4,'طريق متعرج','خطط عدة حركات قبل أن تبدأ.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[3,6,7],"mazeStart":0,"mazeEnd":8}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L805',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L806',8,6,'maze_path',4,'الممر الأزرق','وصل البداية بالنهاية دون المرور بعائق.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[2,3,6],"mazeStart":0,"mazeEnd":8}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L806',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L807',8,7,'maze_path',4,'مفترق الطرق','اختر الطريق المفتوح واتبع الخانات المتجاورة.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[1,2,6,7],"mazeStart":0,"mazeEnd":8}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L807',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L808',8,8,'maze_path',5,'الممر الأخير','تحتاج إلى مسار متصل من خمس خطوات أو أكثر.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[3,6,7],"mazeStart":0,"mazeEnd":8}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L808',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L809',8,9,'maze_path',5,'اختبار الملاحة','ابحث عن أي مسار صحيح يصل إلى البوابة.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[2,3,6],"mazeStart":0,"mazeEnd":8}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L809',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L810',8,10,'maze_path',5,'خروج العباقرة','أكمل الطريق دون لمس أي عائق.','{"emoji":"🧭","mazeRows":3,"mazeCols":3,"mazeBlocked":[1,2,6,7],"mazeStart":0,"mazeEnd":8}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L810',array['maze']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L901',9,1,'visual_pattern',3,'تتابع الأشكال','🔴 🔵 🔴 🔵 🔴 ... ما الرمز التالي؟','{"emoji":"🔴","options":["🔴","🔵","🟢","🟡"],"correctChoice":1}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L901',array['🔵']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L902',9,2,'odd_one_out',3,'من لا ينتمي؟','أي عنصر ليس وسيلة نقل؟','{"emoji":"🚗","options":["🚲","🚗","✈️","🍎"],"correctChoice":3}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L902',array['🍎']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L903',9,3,'picture_logic',3,'ظلّ الشيء','أي جسم يصنع ظلاً دائرياً عند النظر إليه من الأعلى؟','{"emoji":"⚽","options":["📦","⚽","📏","📘"],"correctChoice":1}'::jsonb,8,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L903',array['⚽']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L904',9,4,'visual_pattern',4,'عدد الزوايا','مثلث، مربع، خماسي، ؟ ما الشكل الذي له 6 زوايا؟','{"emoji":"🔷","options":["مثلث","مربع","سداسي","دائرة"],"correctChoice":2}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L904',array['سداسي']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L905',9,5,'memory_match',4,'ذاكرة الرموز','اكشف البطاقات وطابق كل رمز مع نسخته.','{"emoji":"🧠","memoryCards":["🌙","🍀","🌙","🎈","🍀","🎈"]}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L905',array['memory']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L906',9,6,'odd_one_out',4,'ألوان الطبيعة','أي لون لا يظهر في قوس قزح التقليدي؟','{"emoji":"🌈","options":["أحمر","أخضر","وردي","أزرق"],"correctChoice":2}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L906',array['وردي']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L907',9,7,'visual_pattern',4,'اتجاه السهم','↑ ثم → ثم ↓ ثم ← ثم ؟','{"emoji":"🧭","options":["↑","→","↓","←"],"correctChoice":0}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L907',array['↑']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L908',9,8,'picture_logic',5,'علاقة متشابهة','القفاز لليد مثل الحذاء لـ...؟','{"emoji":"🧤","options":["الرأس","القدم","الكتف","اليد"],"correctChoice":1}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L908',array['القدم']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L909',9,9,'odd_one_out',5,'مجموعة مختلفة','أي كلمة ليست من أسماء الكواكب؟','{"emoji":"🪐","options":["المريخ","الزهرة","الشمس","زحل"],"correctChoice":2}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L909',array['الشمس']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L910',9,10,'visual_pattern',5,'نمط متداخل','2، 3، 5، 8، 12، ؟','{"emoji":"🧩","options":["15","16","17","18"],"correctChoice":2}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L910',array['17']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1001',10,1,'logic_riddle',4,'ثلاثة مفاتيح','لديك ثلاثة مفاتيح وواحد فقط يفتح الباب. ما أقل عدد تجارب مضمون لمعرفة المفتاح الصحيح؟','{"emoji":"🔑","options":["1","2","3","4"],"correctChoice":1}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1001',array['2']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1002',10,2,'sequence_challenge',4,'نمط مركب','2، 6، 12، 20، 30، ؟','{"emoji":"🔢","options":["36","40","42","44"],"correctChoice":2}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1002',array['42']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1003',10,3,'math_challenge',4,'سعر بعد الخصم','سعر كتاب 200، حصلت على خصم 25%. كم تدفع؟','{"emoji":"💰","options":["125","150","160","175"],"correctChoice":1}'::jsonb,9,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1003',array['150']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1004',10,4,'logic_riddle',5,'صدق وكذب','قال شخص: «أنا أكذب الآن». ما الوصف المنطقي الأقرب لهذه العبارة؟','{"emoji":"🎭","options":["صحيحة دائماً","خاطئة دائماً","مفارقة منطقية","حقيقة حسابية"],"correctChoice":2}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1004',array['مفارقة منطقية']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1005',10,5,'number_pattern',5,'فروق متتابعة','1، 2، 4، 7، 11، ؟','{"emoji":"📈","options":["15","16","17","18"],"correctChoice":1}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1005',array['16']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1006',10,6,'math_challenge',5,'مسألة إنتاج','5 آلات تصنع 5 قطع في 5 دقائق. كم دقيقة تحتاج 100 آلة لصنع 100 قطعة؟','{"emoji":"⚙️","options":["5 دقائق","20 دقيقة","100 دقيقة","500 دقيقة"],"correctChoice":0}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1006',array['5 دقائق']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1007',10,7,'odd_one_out',5,'تصنيف الأعداد','أي عدد ليس أولياً؟','{"emoji":"🧮","options":["11","13","17","21"],"correctChoice":3}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1007',array['21']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1008',10,8,'picture_logic',5,'ساعة متقدمة','إذا كانت الساعة 3:15، فما الزاوية الأصغر تقريباً بين عقربي الساعة؟','{"emoji":"🕒","options":["0°","7.5°","15°","30°"],"correctChoice":1}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1008',array['7.5°']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1009',10,9,'memory_match',5,'ذاكرة النخبة','طابق الرموز المتشابهة بأقل عدد من المحاولات.','{"emoji":"🧠","memoryCards":["♟️","💎","🚀","♟️","🚀","💎","🌟","🌟"]}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1009',array['memory']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values ('L1010',10,10,'logic_riddle',5,'تحدي الخاتمة','إذا كان كل الناجحين مجتهدين، وبعض المجتهدين مبدعين، فهل كل الناجحين مبدعون؟','{"emoji":"🏆","options":["نعم بالضرورة","لا يمكن الجزم","لا أحد مبدع","كل المبدعين ناجحون"],"correctChoice":1}'::jsonb,10,true) on conflict (id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=true;
insert into private.level_answers(level_id,accepted_answers) values ('L1010',array['لا يمكن الجزم']::text[]) on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;


-- Player statistics are only writable through the secure completion function.
-- Memory and maze wins are currently device-local; do not expose a constant
-- placeholder answer to the server-side reward endpoint.
delete from private.level_answers a
using public.levels l
where l.id = a.level_id and l.game_type in ('memory_match','maze_path');

create table if not exists public.player_stats (
  player_id uuid primary key references auth.users(id) on delete cascade,
  xp bigint not null default 0 check (xp >= 0),
  completed_levels integer not null default 0 check (completed_levels >= 0),
  total_stars integer not null default 0 check (total_stars >= 0),
  updated_at timestamptz not null default now()
);
alter table public.player_stats enable row level security;
drop policy if exists "stats visible to everyone" on public.player_stats;
create policy "stats visible to everyone" on public.player_stats for select to anon, authenticated using (true);

create table if not exists public.player_daily_activity (
  player_id uuid not null references auth.users(id) on delete cascade,
  activity_date date not null,
  solved integer not null default 0 check (solved >= 0),
  solved_without_hint integer not null default 0 check (solved_without_hint >= 0),
  coins_earned integer not null default 0 check (coins_earned >= 0),
  primary key(player_id, activity_date)
);
create table if not exists public.player_daily_claims (
  player_id uuid not null references auth.users(id) on delete cascade,
  activity_date date not null,
  mission_code text not null,
  reward_coins integer not null check (reward_coins > 0),
  claimed_at timestamptz not null default now(),
  primary key(player_id, activity_date, mission_code)
);
alter table public.player_daily_activity enable row level security;
alter table public.player_daily_claims enable row level security;
drop policy if exists "own daily activity visible" on public.player_daily_activity;
create policy "own daily activity visible" on public.player_daily_activity for select to authenticated using (player_id = auth.uid());
drop policy if exists "own daily claims visible" on public.player_daily_claims;
create policy "own daily claims visible" on public.player_daily_claims for select to authenticated using (player_id = auth.uid());

create table if not exists public.player_achievements (
  player_id uuid not null references auth.users(id) on delete cascade,
  achievement_code text not null,
  unlocked_at timestamptz not null default now(),
  primary key(player_id, achievement_code)
);
alter table public.player_achievements enable row level security;
drop policy if exists "own achievements visible" on public.player_achievements;
create policy "own achievements visible" on public.player_achievements for select to authenticated using (player_id = auth.uid());

create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users(id) on delete cascade,
  addressee_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','blocked')),
  created_at timestamptz not null default now(),
  unique(requester_id, addressee_id),
  check(requester_id <> addressee_id)
);
alter table public.friendships enable row level security;
drop policy if exists "participants view friendships" on public.friendships;
create policy "participants view friendships" on public.friendships for select to authenticated using (requester_id = auth.uid() or addressee_id = auth.uid());
drop policy if exists "users create friend requests" on public.friendships;
create policy "users create friend requests" on public.friendships for insert to authenticated with check (requester_id = auth.uid());
drop policy if exists "recipients update friend requests" on public.friendships;
create policy "recipients update friend requests" on public.friendships for update to authenticated using (addressee_id = auth.uid()) with check (addressee_id = auth.uid());

create table if not exists public.player_challenges (
  id uuid primary key default gen_random_uuid(),
  challenger_id uuid not null references auth.users(id) on delete cascade,
  opponent_id uuid not null references auth.users(id) on delete cascade,
  level_id text references public.levels(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','accepted','completed','declined','expired')),
  challenger_score integer not null default 0 check (challenger_score >= 0),
  opponent_score integer not null default 0 check (opponent_score >= 0),
  created_at timestamptz not null default now(),
  ends_at timestamptz,
  check(challenger_id <> opponent_id)
);
alter table public.player_challenges enable row level security;
drop policy if exists "challenge participants read" on public.player_challenges;
create policy "challenge participants read" on public.player_challenges for select to authenticated using (challenger_id = auth.uid() or opponent_id = auth.uid());
drop policy if exists "challenge participants create" on public.player_challenges;
create policy "challenge participants create" on public.player_challenges for insert to authenticated with check (challenger_id = auth.uid());
-- Challenge state changes are handled by a narrowly-scoped SECURITY DEFINER RPC below.

create table if not exists public.seasons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  title text not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  is_published boolean not null default false,
  check(ends_at > starts_at)
);
create table if not exists public.season_rewards (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons(id) on delete cascade,
  reward_code text not null,
  title text not null,
  xp_required bigint not null default 0 check (xp_required >= 0),
  reward_payload jsonb not null default '{}'::jsonb,
  unique(season_id,reward_code)
);
alter table public.seasons enable row level security;
alter table public.season_rewards enable row level security;
drop policy if exists "published seasons visible" on public.seasons;
create policy "published seasons visible" on public.seasons for select to anon, authenticated using (is_published and now() < ends_at);
drop policy if exists "season rewards visible" on public.season_rewards;
create policy "season rewards visible" on public.season_rewards for select to authenticated using (exists(select 1 from public.seasons s where s.id = season_id and s.is_published));

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;
drop policy if exists "admins see own admin record" on public.admin_users;
create policy "admins see own admin record" on public.admin_users for select to authenticated using (user_id = auth.uid());

insert into public.player_stats(player_id)
select id from auth.users
on conflict(player_id) do nothing;
create or replace function public.on_lughz_user_created_stats()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.player_stats(player_id) values (new.id) on conflict(player_id) do nothing;
  return new;
end;
$$;
drop trigger if exists lughz_player_stats_created on auth.users;
create trigger lughz_player_stats_created after insert on auth.users for each row execute function public.on_lughz_user_created_stats();

create or replace function private.normalize_answer(p_text text)
returns text language sql immutable set search_path = '' as $$
  select regexp_replace(
    regexp_replace(
      translate(lower(coalesce(p_text,'')), 'أإآٱىـ', 'ااااي'),
      '[ًٌٍَُِّْٰ]', '', 'g'
    ),
    '[[:space:][:punct:]،؛؟]+', '', 'g'
  );
$$;
revoke all on function private.normalize_answer(text) from public, anon, authenticated;

drop function if exists public.complete_level_secure(text,text);
drop function if exists public.complete_level_secure(text,text,boolean);
drop function if exists public.complete_level_secure(text,text,boolean,integer);
create or replace function public.complete_level_secure(p_level_id text, p_answer text, p_used_hint boolean default false, p_stars integer default 3)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_reward integer;
  v_difficulty integer;
  v_coins bigint;
  v_xp integer;
  v_stars smallint := greatest(1, least(coalesce(p_stars, 3), 3));
  v_old_stars smallint;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;

  select reward_coins, difficulty into v_reward, v_difficulty
  from public.levels where id = p_level_id and is_published = true;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'level_not_found');
  end if;

  if not exists (
    select 1 from private.level_answers a
    cross join lateral unnest(a.accepted_answers) as answers(value)
    where a.level_id = p_level_id
      and private.normalize_answer(answers.value) = private.normalize_answer(p_answer)
  ) then
    return jsonb_build_object('ok', false, 'code', 'wrong_answer');
  end if;

  -- Insert-or-transition is idempotent even when two requests arrive simultaneously.
  insert into public.player_progress(player_id, level_id, is_completed, stars, completed_at)
  values (v_player, p_level_id, true, v_stars, now())
  on conflict(player_id,level_id) do nothing;
  get diagnostics v_xp = row_count;
  if v_xp = 0 then
    update public.player_progress
    set is_completed = true, stars = greatest(stars, v_stars), completed_at = coalesce(completed_at, now())
    where player_id = v_player and level_id = p_level_id and is_completed = false;
    get diagnostics v_xp = row_count;
  end if;
  if v_xp = 0 then
    select stars into v_old_stars from public.player_progress
      where player_id = v_player and level_id = p_level_id and is_completed = true for update;
    if found and v_stars > v_old_stars then
      update public.player_progress set stars = v_stars
        where player_id = v_player and level_id = p_level_id;
      update public.player_stats set total_stars = total_stars + (v_stars - v_old_stars), updated_at = now()
        where player_id = v_player;
    end if;
    select coins into v_coins from public.wallets where player_id = v_player;
    return jsonb_build_object('ok', true, 'already_completed', true, 'coins', coalesce(v_coins,0));
  end if;

  insert into public.wallets(player_id, coins) values (v_player, 30)
  on conflict(player_id) do nothing;

  update public.wallets set coins = coins + v_reward where player_id = v_player returning coins into v_coins;
  insert into public.wallet_ledger(player_id, amount, reason, reference_id)
  values (v_player, v_reward, 'level_completion', p_level_id);

  v_xp := (v_reward * 2) + (v_difficulty * 2) + (v_stars * 2);
  insert into public.player_stats(player_id, xp, completed_levels, total_stars, updated_at)
  values (v_player, v_xp, 1, v_stars, now())
  on conflict(player_id) do update set
    xp = public.player_stats.xp + excluded.xp,
    completed_levels = public.player_stats.completed_levels + 1,
    total_stars = public.player_stats.total_stars + excluded.total_stars,
    updated_at = now();

  insert into public.player_daily_activity(player_id, activity_date, solved, solved_without_hint, coins_earned)
  values (v_player, timezone('Asia/Aden', now())::date, 1, case when coalesce(p_used_hint,false) then 0 else 1 end, v_reward)
  on conflict(player_id,activity_date) do update set
    solved = public.player_daily_activity.solved + 1,
    solved_without_hint = public.player_daily_activity.solved_without_hint + case when coalesce(p_used_hint,false) then 0 else 1 end,
    coins_earned = public.player_daily_activity.coins_earned + v_reward;

  return jsonb_build_object('ok', true, 'already_completed', false, 'reward', v_reward, 'coins', v_coins, 'xp', v_xp);
end;
$$;
revoke all on function public.complete_level_secure(text,text,boolean,integer) from public, anon;
grant execute on function public.complete_level_secure(text,text,boolean,integer) to authenticated;

create or replace function public.claim_daily_mission_secure(p_code text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_player uuid := auth.uid();
  v_day date := timezone('Asia/Aden', now())::date;
  v_solved integer := 0;
  v_without_hint integer := 0;
  v_coins_earned integer := 0;
  v_reward integer;
  v_eligible boolean := false;
  v_rows integer;
begin
  if v_player is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  select solved, solved_without_hint, coins_earned
    into v_solved, v_without_hint, v_coins_earned
    from public.player_daily_activity
    where player_id = v_player and activity_date = v_day;
  v_solved := coalesce(v_solved,0);
  v_without_hint := coalesce(v_without_hint,0);
  v_coins_earned := coalesce(v_coins_earned,0);

  case p_code
    when 'solve_three' then v_eligible := v_solved >= 3; v_reward := 15;
    when 'no_hint' then v_eligible := v_without_hint >= 1; v_reward := 10;
    when 'earn_coins' then v_eligible := v_coins_earned >= 10; v_reward := 10;
    else return jsonb_build_object('ok',false,'code','unknown_mission');
  end case;
  if not v_eligible then return jsonb_build_object('ok',false,'code','not_eligible'); end if;

  insert into public.player_daily_claims(player_id, activity_date, mission_code, reward_coins)
  values (v_player, v_day, p_code, v_reward)
  on conflict(player_id,activity_date,mission_code) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then return jsonb_build_object('ok',true,'already_claimed',true); end if;

  insert into public.wallets(player_id, coins) values (v_player,30) on conflict(player_id) do nothing;
  update public.wallets set coins = coins + v_reward where player_id = v_player;
  insert into public.wallet_ledger(player_id,amount,reason,reference_id)
  values (v_player,v_reward,'daily_mission',p_code);
  insert into public.player_stats(player_id,xp) values (v_player,v_reward * 2)
  on conflict(player_id) do update set xp = public.player_stats.xp + excluded.xp, updated_at = now();
  return jsonb_build_object('ok',true,'reward',v_reward);
end;
$$;
revoke all on function public.claim_daily_mission_secure(text) from public, anon;
grant execute on function public.claim_daily_mission_secure(text) to authenticated;

create or replace view public.leaderboard_global as
select p.id as player_id, p.display_name, s.xp, s.completed_levels, s.total_stars
from public.player_stats s
join public.profiles p on p.id = s.player_id
order by s.xp desc, s.completed_levels desc, s.total_stars desc;
grant select on public.leaderboard_global to anon, authenticated;

-- No client-side INSERT/UPDATE policies are granted for wallet, stats, progress, or event scores.

-- Friend/challenge decisions must go through scoped RPCs, not arbitrary row updates.
alter table public.friendships drop constraint if exists friendships_status_check;
alter table public.friendships add constraint friendships_status_check
  check (status in ('pending','accepted','declined','blocked'));
drop policy if exists "recipients update friend requests" on public.friendships;

create or replace function public.respond_to_friend_request(p_request_id uuid, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_count integer;
begin
  if auth.uid() is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  update public.friendships
  set status = case when p_accept then 'accepted' else 'declined' end
  where id = p_request_id and addressee_id = auth.uid() and status = 'pending';
  get diagnostics v_count = row_count;
  if v_count = 0 then return jsonb_build_object('ok',false,'code','request_not_found'); end if;
  return jsonb_build_object('ok',true);
end;
$$;
revoke all on function public.respond_to_friend_request(uuid,boolean) from public, anon;
grant execute on function public.respond_to_friend_request(uuid,boolean) to authenticated;

create or replace function public.respond_to_challenge(p_challenge_id uuid, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_count integer;
begin
  if auth.uid() is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  update public.player_challenges
  set status = case when p_accept then 'accepted' else 'declined' end
  where id = p_challenge_id and opponent_id = auth.uid() and status = 'pending';
  get diagnostics v_count = row_count;
  if v_count = 0 then return jsonb_build_object('ok',false,'code','challenge_not_found'); end if;
  return jsonb_build_object('ok',true);
end;
$$;
revoke all on function public.respond_to_challenge(uuid,boolean) from public, anon;
grant execute on function public.respond_to_challenge(uuid,boolean) to authenticated;

-- Narrow admin content publishing functions. Only manually provisioned admins can call them.
create or replace function public.admin_create_season(
  p_code text, p_title text, p_starts_at timestamptz, p_ends_at timestamptz
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if auth.uid() is null or not exists(select 1 from public.admin_users a where a.user_id = auth.uid()) then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  if length(trim(coalesce(p_code,''))) < 2 or length(trim(coalesce(p_title,''))) < 3 or p_ends_at <= p_starts_at then
    return jsonb_build_object('ok',false,'code','invalid_input');
  end if;
  insert into public.seasons(code,title,starts_at,ends_at,is_published)
  values (trim(p_code),trim(p_title),p_starts_at,p_ends_at,true)
  returning id into v_id;
  return jsonb_build_object('ok',true,'id',v_id);
exception when unique_violation then
  return jsonb_build_object('ok',false,'code','duplicate_code');
end;
$$;
revoke all on function public.admin_create_season(text,text,timestamptz,timestamptz) from public, anon;
grant execute on function public.admin_create_season(text,text,timestamptz,timestamptz) to authenticated;

create or replace function public.admin_create_event(
  p_code text, p_title text, p_description text, p_starts_at timestamptz,
  p_ends_at timestamptz, p_event_type text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if auth.uid() is null or not exists(select 1 from public.admin_users a where a.user_id = auth.uid()) then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  if length(trim(coalesce(p_code,''))) < 2 or length(trim(coalesce(p_title,''))) < 3 or
     p_ends_at <= p_starts_at or length(trim(coalesce(p_event_type,''))) < 2 then
    return jsonb_build_object('ok',false,'code','invalid_input');
  end if;
  insert into public.game_events(code,title,description,starts_at,ends_at,event_type,is_published)
  values (trim(p_code),trim(p_title),coalesce(p_description,''),p_starts_at,p_ends_at,trim(p_event_type),true)
  returning id into v_id;
  return jsonb_build_object('ok',true,'id',v_id);
exception when unique_violation then
  return jsonb_build_object('ok',false,'code','duplicate_code');
end;
$$;
revoke all on function public.admin_create_event(text,text,text,timestamptz,timestamptz,text) from public, anon;
grant execute on function public.admin_create_event(text,text,text,timestamptz,timestamptz,text) to authenticated;

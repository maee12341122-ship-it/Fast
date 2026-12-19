-- LUGHZ Phase 6: mixed-mode side routes for previously single-mode worlds.
-- Apply after 005_live_content_cms.sql. Safe to re-run; stable IDs preserve progress.
begin;

-- Keep world card counts aligned with the bundled client catalogue.
update public.worlds set title='متاهة المسارات', subtitle='متاهات وتفكير بصري واستنتاج', sort_order=12 where id=8;
update public.worlds set subtitle='العلاقات والاختيارات والحساب', sort_order=3 where id=11;
update public.worlds set subtitle='روابط خفية واستنتاج واختيار متعدد', sort_order=7 where id=12;
update public.worlds set subtitle='تسلسل زمني وحساب ومنطق', sort_order=9 where id=13;
update public.worlds set subtitle='متاهات وذاكرة وملاحظة', sort_order=13 where id=14;
update public.worlds set subtitle='مفردات واستنتاج وتصنيف', sort_order=5 where id=15;

-- World 8: quick choice, visual pattern and deductive reasoning.
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L811',8,11,'quick_choice',3,'المخرج الأقصر','أمامك ثلاثة ممرات: 4 خطوات، 6 خطوات، و4 خطوات مع بوابة مغلقة. أي ممر يصل بأقل عدد خطوات فعلية؟','{"emoji":"🚪","options":["الممر الأول","الممر الثاني","الممر الثالث","كلها متساوية"]}'::jsonb,8,true,'لا تحسب الطريق الذي ينتهي عند بوابة مغلقة.','قارن عدد الخطوات في الممرات المفتوحة فقط.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L811',array['الممر الأول']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L812',8,12,'visual_pattern',4,'انعكاس الاتجاه','إذا انعكس السهم ↑ حول محور أفقي، إلى أين يشير؟','{"emoji":"↕️","options":["↑","↓","←","→"]}'::jsonb,9,true,'الانعكاس الأفقي يبدّل الأعلى بالأسفل.','تخيّل خطاً أفقياً يمر وسط السهم؛ الطرف العلوي ينتقل إلى الأسفل.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L812',array['↓']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L813',8,13,'logic_riddle',4,'ثلاثة أبواب','بابان يؤديان إلى طريق مسدود، وباب واحد إلى المخرج. على كل باب عبارة، وعبارة واحدة فقط صادقة. ما المعلومة التي تحتاجها قبل الاختيار؟','{"emoji":"🗝️","options":["لون الأبواب","نص العبارات","حجم المفاتيح","عدد الخطوات"]}'::jsonb,9,true,'لا توجد إجابة محددة دون معرفة العبارات المكتوبة على الأبواب.','لا يمكن استنتاج الباب الصحيح من عدد الأبواب أو شكلها.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L813',array['نص العبارات']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

-- World 11: relations gain causal, quantitative and classification modes.
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1107',11,7,'quick_choice',3,'صلة السبب والنتيجة','أي علاقة تشبه: المطر ← نمو النبات؟','{"emoji":"🌱","options":["النار ← حرارة","كتاب ← رف","قلم ← حقيبة","باب ← نافذة"]}'::jsonb,8,true,'ابحث عن سبب يؤدي عادةً إلى نتيجة.','العلاقة الصحيحة فيها تأثير مباشر لا مجرد اقتران مكاني.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1107',array['النار ← حرارة']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1108',11,8,'math_challenge',4,'تقاطع العلاقات','في مجموعة من 30 شخصاً، يحب 18 الشطرنج و16 الألغاز، ويحب 8 النشاطين. كم شخصاً يحب واحداً على الأقل؟','{"emoji":"♟️","options":["24","26","30","34"]}'::jsonb,9,true,'اجمع المجموعتين ثم اطرح من حسبته مرتين.','استخدم مبدأ الشمول والاستبعاد: 18 + 16 - 8.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1108',array['26']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1109',11,9,'odd_one_out',4,'علاقة غير منتمية','أي زوج لا ينتمي إلى المجموعة؟','{"emoji":"🔗","options":["عجلة — سيارة","صفحة — كتاب","الكتاب — قراءة","غصن — شجرة"]}'::jsonb,9,true,'ثلاثة أزواج تربطها علاقة الجزء بالكل.','العنصر الدخيل علاقة وظيفية وليست جزءاً مادياً من الكل.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1109',array['الكتاب — قراءة']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

-- World 12: patterns, formal deduction and multi-select.
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1210',12,10,'number_pattern',4,'رابط الأعداد','4، 9، 19، 39، ؟','{"emoji":"🔢","options":["69","77","79","81"]}'::jsonb,9,true,'ضاعف العدد ثم أضف واحداً.','طبّق العملية نفسها على 39.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1210',array['79']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1211',12,11,'logic_riddle',5,'استنتاج محسوب','كل الورود نباتات. بعض النباتات سامة. هل يلزم أن بعض الورود سامة؟','{"emoji":"🌹","options":["نعم بالضرورة","لا يمكن الجزم","كل الورود سامة","لا توجد نباتات سامة"]}'::jsonb,10,true,'كلمة «بعض» لا تحدد أن المجموعة المقصودة هي الورود.','المعطيات تتحدث عن نباتات عموماً ولا تخص الورود تحديداً.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1211',array['لا يمكن الجزم']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1212',12,12,'multi_select',4,'مجموعة قابلة للقياس','اختر وحدات قياس الزمن فقط.','{"emoji":"⏱️","items":["الثانية","الكيلومتر","الدقيقة","الغرام","الساعة"]}'::jsonb,9,true,'استبعد وحدات الطول والكتلة.','تبقى وحدات تقيس مرور الوقت فقط.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1212',array['الثانية|الدقيقة|الساعة']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

-- World 13: event order plus calculation and quick factual reasoning.
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1307',13,7,'math_challenge',3,'ترتيب الرحلة','انطلقت الحافلة 08:35 واستغرقت الرحلة ساعة و45 دقيقة. متى وصلت؟','{"emoji":"🚌","options":["10:10","10:20","10:30","10:45"]}'::jsonb,8,true,'أضف ساعة أولاً ثم 45 دقيقة.','08:35 + 01:45 = 10:20.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1307',array['10:20']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1308',13,8,'sequence_order',4,'مراحل نمو النبات','رتّب المراحل من البداية إلى النهاية.','{"emoji":"🌿","items":["بذرة","إنبات","نبتة","إزهار"]}'::jsonb,9,true,'ابدأ بالبذرة ثم الإنبات فالنمو فالإزهار.','رتّبها وفق تطور النبات الطبيعي.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1308',array['بذرة|إنبات|نبتة|إزهار']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1309',13,9,'quick_choice',4,'الأسبق تاريخياً','أي حدث وقع أولاً؟','{"emoji":"📜","options":["اختراع الطباعة الحديثة","بناء الأهرامات","اختراع الهاتف","إطلاق أول قمر صناعي"]}'::jsonb,9,true,'قارن العصور لا أسماء الشخصيات.','الأهرامات شُيدت قبل الأحداث التقنية الحديثة بآلاف السنين.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1309',array['بناء الأهرامات']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

-- World 14: memory, visual pattern and geometry complement its maze routes.
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1407',14,7,'memory_match',4,'ذاكرة الممرات','اكشف البطاقات وطابق كل رمز مع نسخته.','{"emoji":"🧠","memoryCards":["🧭","🔑","🌙","🧭","🌙","🔑","🧩","🧩"]}'::jsonb,9,true,'قسّم اللوحة إلى صفوف واحفظ موقع كل رمز.','ركز على البطاقات التي ظهرت في موضعين مختلفين.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
-- The memory UI submits a canonical symbol-to-card-position proof.
insert into private.level_answers(level_id,accepted_answers) values ('L1407',array['🧭=0,3|🔑=1,5|🌙=2,4|🧩=6,7']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1408',14,8,'visual_pattern',4,'خطوات متتابعة','1، 4، 9، 16، ؟','{"emoji":"🔳","options":["20","24","25","36"]}'::jsonb,9,true,'هذه مربعات أعداد صحيحة متتالية.','الحد التالي هو مربع العدد الصحيح التالي بعد 4.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1408',array['25']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1409',14,9,'math_challenge',5,'زمن العودة','يمشي مستكشف 3 كم شرقاً ثم 4 كم شمالاً. كم يبعد عن نقطة البداية بخط مستقيم؟','{"emoji":"🧭","options":["5 كم","6 كم","7 كم","12 كم"]}'::jsonb,10,true,'استخدم مثلثاً قائماً ضلعا قائمته 3 و4.','المسافة المباشرة هي وتر مثلث 3-4-5.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1409',array['5 كم']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

-- World 15: language and vocabulary gains logic, grammar and word precision.
insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1509',15,9,'logic_riddle',3,'معنى في السياق','في عبارة «أضاءت الفكرة عقله»، ما المقصود بالإضاءة؟','{"emoji":"💡","options":["أشعل مصباحاً","فهم أمراً بوضوح","رأى الشمس","فتح النافذة"]}'::jsonb,8,true,'المعنى هنا مجازي وليس حسياً.','الفكرة لا تنتج ضوءاً مادياً؛ المقصود الوضوح والفهم.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1509',array['فهم أمراً بوضوح']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1510',15,10,'odd_one_out',4,'دخيل لغوي','اختر الكلمة المختلفة من حيث نوعها.','{"emoji":"🔤","options":["نافذة","حديقة","يكتب","قنديل"]}'::jsonb,9,true,'ثلاث كلمات أسماء والرابعة فعل.','ابحث عن الكلمة التي تدل على حدث مرتبط بزمن.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1510',array['يكتب']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second)
values ('L1511',15,11,'quick_choice',4,'مرادف دقيق','أي كلمة أقرب إلى معنى «متأنٍ»؟','{"emoji":"📚","options":["مندفع","متريث","متردد","غافل"]}'::jsonb,9,true,'المتأني لا يتعجل في قراره.','المطلوب كلمة تعني التمهل لا الخوف أو الحيرة.')
on conflict(id) do update set world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,is_published=excluded.is_published,hint_first=excluded.hint_first,hint_second=excluded.hint_second;
insert into private.level_answers(level_id,accepted_answers) values ('L1511',array['متريث']) on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

commit;

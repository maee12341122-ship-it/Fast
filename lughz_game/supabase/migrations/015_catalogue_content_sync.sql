-- LUGHZ catalogue content corrections after migration 014.
-- Corrects the bundled app catalogue; safe to re-run.
-- Keeps the original stage IDs and existing player progress.
begin;

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second,sort_order,is_live_managed)
values ('W01L08',1,8,'logic_riddle',1,'لغز المفاتيح','ثلاثة مفاتيح لثلاثة أبواب. الفضي للأزرق، والذهبي لا يفتح الأحمر. أي مفتاح يبقى للأحمر؟','{"emoji":"🗝️","hint":"استبعد المفتاحين اللذين عرفت وجهتهما أو استبعدت علاقتهما بالباب الأحمر.","options":["لا يمكن تحديده","المفتاح النحاسي","المفتاح الذهبي","المفتاح الفضي"]}'::jsonb,6,true,'استبعد المفتاحين اللذين عرفت وجهتهما أو استبعدت علاقتهما بالباب الأحمر.','المفتاح الفضي للباب الأزرق، والذهبي لا يفتح الأحمر؛ يتبقى النحاسي.',8,false)
on conflict (id) do update set
  world_id=excluded.world_id, level_number=excluded.level_number, game_type=excluded.game_type,
  difficulty=excluded.difficulty, title=excluded.title, clue=excluded.clue,
  public_payload=excluded.public_payload, reward_coins=excluded.reward_coins,
  is_published=excluded.is_published, hint_first=excluded.hint_first,
  hint_second=excluded.hint_second, sort_order=excluded.sort_order
where public.levels.is_live_managed=false;

insert into private.level_answers(level_id,accepted_answers)
select 'W01L08', array['المفتاح النحاسي']::text[]
where exists (select 1 from public.levels l where l.id='W01L08' and l.is_live_managed=false)
on conflict (level_id) do update set accepted_answers=excluded.accepted_answers
where exists (select 1 from public.levels l where l.id=excluded.level_id and l.is_live_managed=false);

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second,sort_order,is_live_managed)
values ('W02L48',2,48,'logic_riddle',5,'صندوق الملصق الخاطئ','ثلاثة صناديق ملصقاتها تفاح وبرتقال ومختلط، وكل الملصقات خاطئة. من أي صندوق تسحب ثمرة واحدة لكشف محتوياتها؟','{"emoji":"📦","hint":"ابدأ بالصندوق الذي لا يمكن أن يكون مختلطاً وفق ملصقه الخاطئ.","options":["البرتقال","أي صندوق","المختلط","التفاح"]}'::jsonb,10,true,'ابدأ بالصندوق الذي لا يمكن أن يكون مختلطاً وفق ملصقه الخاطئ.','صندوق «مختلط» لا يمكن أن يكون مختلطاً، فثمرة واحدة تكشف محتواه.',48,false)
on conflict (id) do update set
  world_id=excluded.world_id, level_number=excluded.level_number, game_type=excluded.game_type,
  difficulty=excluded.difficulty, title=excluded.title, clue=excluded.clue,
  public_payload=excluded.public_payload, reward_coins=excluded.reward_coins,
  is_published=excluded.is_published, hint_first=excluded.hint_first,
  hint_second=excluded.hint_second, sort_order=excluded.sort_order
where public.levels.is_live_managed=false;

insert into private.level_answers(level_id,accepted_answers)
select 'W02L48', array['المختلط']::text[]
where exists (select 1 from public.levels l where l.id='W02L48' and l.is_live_managed=false)
on conflict (level_id) do update set accepted_answers=excluded.accepted_answers
where exists (select 1 from public.levels l where l.id=excluded.level_id and l.is_live_managed=false);

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second,sort_order,is_live_managed)
values ('L1609',16,9,'logic_riddle',5,'ترتيب المقاعد','في صف من ثلاثة مقاعد، يجلس فهد في الوسط وراشد على يساره. من يشغل المقعد الأيمن؟','{"emoji":"🪑","hint":"ثبّت فهد في الوسط ثم ضع راشد على يساره.","options":["فهد","راشد","الشخص الثالث","لا أحد"]}'::jsonb,10,true,'ثبّت فهد في الوسط ثم ضع راشد على يساره.','بعد تحديد المقعدين الأوسط والأيسر، يبقى المقعد الأيمن للشخص الثالث.',9,false)
on conflict (id) do update set
  world_id=excluded.world_id, level_number=excluded.level_number, game_type=excluded.game_type,
  difficulty=excluded.difficulty, title=excluded.title, clue=excluded.clue,
  public_payload=excluded.public_payload, reward_coins=excluded.reward_coins,
  is_published=excluded.is_published, hint_first=excluded.hint_first,
  hint_second=excluded.hint_second, sort_order=excluded.sort_order
where public.levels.is_live_managed=false;

insert into private.level_answers(level_id,accepted_answers)
select 'L1609', array['الشخص الثالث']::text[]
where exists (select 1 from public.levels l where l.id='L1609' and l.is_live_managed=false)
on conflict (level_id) do update set accepted_answers=excluded.accepted_answers
where exists (select 1 from public.levels l where l.id=excluded.level_id and l.is_live_managed=false);

insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published,hint_first,hint_second,sort_order,is_live_managed)
values ('L1610',16,10,'odd_one_out',5,'أدوات الاتجاه','بوصلة، خريطة، لافتة اتجاه، وميزان حرارة: أي أداة لا تساعد مباشرة على معرفة الاتجاه؟','{"emoji":"🧭","hint":"ثلاث أدوات تساعد على تحديد الموقع أو المسار.","options":["بوصلة","خريطة","ميزان الحرارة","لافتة اتجاه"]}'::jsonb,10,true,'ثلاث أدوات تساعد على تحديد الموقع أو المسار.','ميّز بين أداة قياس درجة الحرارة والأدوات المرتبطة بالملاحة.',10,false)
on conflict (id) do update set
  world_id=excluded.world_id, level_number=excluded.level_number, game_type=excluded.game_type,
  difficulty=excluded.difficulty, title=excluded.title, clue=excluded.clue,
  public_payload=excluded.public_payload, reward_coins=excluded.reward_coins,
  is_published=excluded.is_published, hint_first=excluded.hint_first,
  hint_second=excluded.hint_second, sort_order=excluded.sort_order
where public.levels.is_live_managed=false;

insert into private.level_answers(level_id,accepted_answers)
select 'L1610', array['ميزان الحرارة']::text[]
where exists (select 1 from public.levels l where l.id='L1610' and l.is_live_managed=false)
on conflict (level_id) do update set accepted_answers=excluded.accepted_answers
where exists (select 1 from public.levels l where l.id=excluded.level_id and l.is_live_managed=false);

commit;

-- LUGHZ 022: three original picture-assisted crossword stages.
-- Additive content only; all existing 1,000 stage IDs and records remain untouched.
-- Apply after 021. The images are bundled in assets/images for offline play.

begin;

insert into public.levels (
  id, world_id, level_number, game_type, difficulty, title, clue,
  public_payload, reward_coins, is_published, hint_first, hint_second, is_live_managed
) values
(
  'W20X01', 20, 51, 'crossword', 3,
  'فن على أطراف الأصابع',
  'ما اسم فن الرقص الذي ترتبط به هذه الأحذية؟',
  jsonb_build_object(
    'emoji', '🩰',
    'imageUrl', 'assets/images/crossword_ballet.png',
    'letters', jsonb_build_array('ب','ا','ل','ي','ه','ر','م','ن','س','ت'),
    'letterBoardStyle', 'picture_crossword',
    'answerLength', 5
  ),
  6, true,
  'فكّر في العرض الفني الذي يعتمد على الوقوف على أطراف الأصابع.',
  'الكلمة من خمسة أحرف وتبدأ بحرف الباء.',
  true
),
(
  'W20X02', 20, 52, 'crossword', 2,
  'أثر أسود',
  'ما المادة التي تركت هذا الأثر الأسود؟',
  jsonb_build_object(
    'emoji', '🖋️',
    'imageUrl', 'assets/images/crossword_ink.png',
    'letters', jsonb_build_array('ح','ب','ر','م','ل','ا','ن','ت'),
    'letterBoardStyle', 'picture_crossword',
    'answerLength', 3
  ),
  5, true,
  'تُستخدم هذه المادة في الأقلام والطباعة.',
  'الإجابة من ثلاثة أحرف وتبدأ بحرف الحاء.',
  true
),
(
  'W20X03', 20, 53, 'crossword', 3,
  'صاحب المختبر',
  'ما المهنة التي يمثلها هذا الشخص؟',
  jsonb_build_object(
    'emoji', '🔬',
    'imageUrl', 'assets/images/crossword_scientist.png',
    'letters', jsonb_build_array('ع','ا','ل','م','ط','ب','ي','ر','س','ن'),
    'letterBoardStyle', 'picture_crossword',
    'answerLength', 4
  ),
  6, true,
  'يفحص الظواهر ويجري التجارب للوصول إلى معرفة جديدة.',
  'الإجابة كلمة من أربعة أحرف تبدأ بحرف العين.',
  true
)
on conflict (id) do update set
  world_id = excluded.world_id,
  level_number = excluded.level_number,
  game_type = excluded.game_type,
  difficulty = excluded.difficulty,
  title = excluded.title,
  clue = excluded.clue,
  public_payload = excluded.public_payload,
  reward_coins = excluded.reward_coins,
  is_published = excluded.is_published,
  hint_first = excluded.hint_first,
  hint_second = excluded.hint_second,
  is_live_managed = true;

insert into private.level_answers(level_id, accepted_answers) values
  ('W20X01', array['باليه']),
  ('W20X02', array['حبر','الحبر']),
  ('W20X03', array['عالم','عالِم'])
on conflict (level_id) do update set accepted_answers = excluded.accepted_answers;

commit;

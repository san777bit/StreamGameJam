# Camp life: friends, rest, diaries, jaw reactions

Rules are in English, all in-game text is in Russian. No voice acting. Clips: Idle, Chair_Sit_Idle_M/F, walking.
Index = vanish order: 0 professor (red), 1 Dina (yellow), 2 Gena (blue); name colour = lobby.gd FRIEND_COLORS.
Who can be present: professor for teeth 1-3 (4-5 only with the bag), Dina 1-6 (7-8 with the bag), Gena 1-9.

## 1. Friends in camp (state machine)
Spots, computed in lobby.gd from existing positions (no markers in the glb needed):
- `Seat_i`: the 3 log seats (existing `_seat_spots`), facing the fire. The only spot where they sit.
- `Jaw_0..2`: arc 2.2 m in front of the jaw frame, 1.2 m apart, facing the frame.
- `Table`: 1.6 m in front of the equipment table, facing it.
- `TentDoor_i`: 1.8 m in front of tent i's door slit (+Z local), facing the camp.
- `CaveWatch`: 4 m in front of the cave mouth, facing the cave (Gena only, after the first vanish).
- `Hub`: 3.5 m from the fire towards the camp centre, used as a waypoint.
Paths: a straight line. At start, raycast every spot pair at 0.5 m height; if blocked, go spot -> Hub -> spot.
No navmesh. Friends have no collision; if the player is within 0.8 m of a walking friend, the friend idles until clear.

States: SIT (Chair_Sit_Idle at a Seat) | STAND (Idle at a spot, facing it) | WALK (walking, 1.2 m/s, turn 6 rad/s,
crossfade 0.25 s; arrival snaps to the spot transform, crossfade 0.3 s into SIT or STAND) | GONE (hidden, processing off).
Triggers:
- Wander tick: every 20-35 s (random) while the player is in the lobby, not resting, not reading and nobody walks:
  one random present friend (not the greeter) walks to a new spot drawn from his weight table.
  | friend | Seat | Jaw | Table | TentDoor | CaveWatch |
  |---|---|---|---|---|---|
  | Professor | 30 | 50 | 0 | 20 | 0 |
  | Dina (prof present) | 30 | 10 | 40 | 20 | 0 |
  | Dina (prof gone) | 50 | 0 | 30 | 20 | 0 |
  | Gena (nobody gone) | 50 | 0 | 20 | 30 | 0 |
  | Gena (1+ gone) | 40 | 0 | 10 | 20 | 30 |
- Player returns from the cave: present friends snap (off screen) to their Seats. If the player carries >= 1 tooth,
  pick the greeter: professor if present, else a random present friend. The greeter stands up and walks to Jaw_1
  while the player watches (first beat on return).
- Deposit (E at the jaw): the greeter turns to the player and says a jaw line (section 4). 6 s later he walks back to his Seat.
- Rest starts: under the fade, all present friends snap to SIT on their Seats.
- Friend vanishes (on cave entry, GameState.friend_vanished): set GONE, free his spots. His Seat stays empty for the rest of the run.

## 2. Rest at the campfire
- `needs_rest` = false at game start. Set to true on every return from the cave (normal exit or fail respawn).
- Cave mouth while `needs_rest`: no teleport, push the player back 1 m, message "Ноги гудят. Сначала отдохни у костра."
- Fire zone: radius 3.0 m from the fire centre. Prompt only while `needs_rest`: "Удерживай E: отдохнуть у костра".
- Hold E 0.6 s (radial fill on the prompt) -> fade to 70 % dark + warm vignette in 0.4 s, camera snaps to a free spot
  on the stump facing the fire, fire crackle +6 dB.
- Dialogue: up to 2 lines, ~2.2 s each (2.0 + 0.04 s per character, max 4 s). E/LMB skips a line after 0.8 s.
  Fade back 0.4 s. Total 3-5.5 s. One line if only one friend is present; one ambient caption if nobody is.
- Effect: `needs_rest` = false, dynamo flashlight charge = 100 %. Player keeps carried items.
- Line choice per rest:
  1. If a friend is doomed (pending_vanish > 0, he is next in order): he says his "last words" line first.
  2. Else if this rest follows a fail: a random present friend says a fail line.
  3. Else if this is the first rest since a vanish: the stage's line marked (first).
  Then fill to 2 lines from the stage pool, a different present speaker for line 2.
  Stage = friends_vanished (R0..R3). No repeats in a run (shuffle bag per friend per stage); when a pool is empty,
  use an ambient caption; when those are empty, allow the least recently used line.

## 3. Diaries
- Tents `Prop_Tent_1..4` (each already has a book on its table): 1 = professor (the lit one), 2 = Dina, 3 = Gena,
  4 = the player's tent with the 1961 field journal. Check the mapping on `lobby_tent_out_N.png`.
- Book: Area3D sphere r 1.5 m. Locked prompt (owner present): "Тетрадь <имени>. Без спроса не читают."
  Unlocked (owner GONE): "E: читать дневник <имени>". The 1961 journal is open from the start.
- On the first return to camp after a vanish, message once: "Тетрадь <имени> осталась в его/её палатке."
- UI: CanvasLayer, 50 % black dim, centred paper panel (~55 % screen height, aspect 3:4, colour #E8DFC8 with a light
  blue squared grid = school notebook), ink text #1F2A5A ~26 px at 1080p, header = owner + date, footer
  "1/4   A/D: листать   Esc: закрыть". E or D = next page, A = previous, E on the last page or Esc closes.
  Paper rustle on open and every flip (procedural, sfx.gd). Player movement and look are frozen while reading.
- Reading is optional and never required for progress.

## 4. Jaw reactions
- One line per deposit action (the bag deposits all carried teeth at once). Stage from the new total:
  A = 1-3, B = 4-6, C = 7-9. New total 10 = no line, the ending plays.
- Speaker = the greeter; if none (picked up teeth in a no-greeter state) a random present friend; nobody present = silence.
- Per friend per stage: shuffle bag, no repeats.

## 5. Subtitles
- Bottom centre, black 60 % plate, "Имя: текст", name in the friend's colour, text white. Ambient captions: grey italic,
  no name. Queue of 1 (new line replaces the old). Soft tick sound on show. Names: Профессор, Дина, Гена.
- Clear all subtitles on cave entry, on fail, on the ending.

## 6. Edge cases
- Vanish happens only on cave entry, so no friend vanishes mid-line in the lobby; the subtitle queue is cleared on entry.
- Greeter mid-walk when the player re-enters the cave: ignored, everyone snaps on the next return.
- All friends gone: no greeter, no wander ticks, rest = 1 ambient caption (3 s), diaries all unlocked.
- Bag with 3 teeth crossing a threshold (e.g. 5 -> 8): one line from the stage of 8; the doomed friend's last words come at the next rest.
- Fail with teeth in the bag: teeth return to mounds (existing), rest uses a fail line.
- Player inside the fire zone while reading or with the pause menu: no rest prompt.
- Player stands on a Seat spot: friend walking there stops 0.8 m away and idles until clear.
- Clips live in separate glbs per character: copy the walking animation into the idle_sit AnimationPlayer
  (same rig per character) or the WALK state has nothing to play.

---

# Texts (Russian)

## Prompts and messages
- Пещера закрыта: "Ноги гудят. Сначала отдохни у костра."
- Отдых: "Удерживай E: отдохнуть у костра"
- Дневник закрыт: "Тетрадь профессора. Без спроса не читают." / "Тетрадь Дины. Без спроса не читают." / "Тетрадь Гены. Без спроса не читают."
- Дневник открыт: "E: читать дневник профессора" / "E: читать дневник Дины" / "E: читать журнал Гены" / "E: читать журнал 1961 года"
- После исчезновения: "Тетрадь профессора осталась в его палатке." / "Тетрадь Дины осталась в её палатке." / "Журнал Гены остался в его палатке."

## Diaries

### Журнал 1961 года (палатка игрока, открыт с начала)
Header: "Полевой журнал. Мангышлакский отряд, 1961. Нач. отряда Г. Н. Соловьёв"
1. "Нас пятнадцать, считая лаборанта Рахимова. Профессор велел тебе переснять этот журнал для архива. Снимай всё."
   (header note by the professor, in red ink, page 1 only; the rest is Solovyov's hand)
2. "14.07.61. Нашли пещеру и в ней челюсть. Огромная. Рабочие спускаться отказались."
3. "Старик из аула пришёл к лагерю. Сказал одно: зуб за жизнь. Я записал для отчёта."
4. "Вставили девятый. Утром не досчитались Бекова. Каска в пещере, фонарь ещё горит."
5. "Четырнадцатый. Нас двое. Мальчишку Рахимова отправляю в Шевченко. Остальное доделаю сам." (дальше страницы вырваны)

### Дневник профессора Рахимова (палатка 1)
Header: "М. А. Рахимов. Август 1987"
1. "03.08.87. Мы на месте. Рама стоит, где её оставили. Четырнадцать зубов, и ни пылинки."
2. "Коллеги молоды и полны скепсиса. Дина считает меня одержимым. Возможно, она права."
3. "Геннадий шутит, чтобы не бояться. Фотограф молчит и снимает. Из него выйдет толк."
4. "Я был здесь в шестьдесят первом, лаборантом. Соловьёв велел никому не рассказывать, что стало с остальными."
5. "Зуб за жизнь. Я не суеверен. Но если я не вернусь, не ищите. Закончите её."

### Дневник Дины Сагимбаевой (палатка 2)
Header: "Д. Сагимбаева, КазГУ, геофак. Практика"
1. "Практика, «уникальный шанс». Ага. Жара, тушёнка и профессор, который разговаривает с костями."
2. "Рама какая-то не такая. Зубы как вчера вставлены, а их двадцать шесть лет никто не трогал."
3. "Профессора нет. Генка всё шутит. Ему тоже страшно, я вижу."
4. "Нашла у профессора список шестьдесят первого. Пятнадцать фамилий, четырнадцать зачёркнуты. Не зачёркнут один: М. Рахимов."
5. "Считаю: три зуба, профессор. Ещё три, следующий. Фотограф, если читаешь это, бросай и уезжай."

### Журнал Гены Пасечника (палатка 3)
Header: "Аппаратный журнал. Позывной «База»"
1. "Связь с Шевченко каждый вечер в 20:00. Слышимость три балла. Все живы, все при деле."
2. "Ахметыча нет. Ночью на 3,5 мегагерца кто-то назвал мою фамилию. Его голосом."
3. "Дина пропала. Шевченко не отвечает третьи сутки. Стучу в пустой эфир, как салага."
4. "Фотограф упрямый. Это хорошо. У нас на флоте говорили: последний на борту гасит свет."
5. "Если услышишь в эфире меня, не отвечай. Это уже не я. Конец связи."

## Jaw reactions

### Профессор
A (1-3):
- "Великолепно, коллега! Посмотрите на зазубрины. Ни единого скола."
- "Ещё один. Она будто сама его принимает, голубчик."
- "Позвольте... Встал как влитой. Словно ждал именно его."
B (4-5, только с сумкой):
- "Сразу несколько! Голубчик, вы обогнали Соловьёва."
- "Тише... Слышите? Рама будто вздохнула."
- "Почти половина, коллега. Я ждал этого двадцать шесть лет."

### Дина
A (1-3):
- "Ого. Сидит как родной. Клёво."
- "Записываю: зуб номер... Ладно, профессор сам посчитает."
- "Красивый. Только холодный какой-то. В такую жару."
B (4-6):
- "Профессор бы сейчас плясал. А мне что-то не пляшется."
- "Стоп. Он сам в паз защёлкнулся. Ты видел?"
- "Ещё один. Фотограф, давай не торопиться, а?"
C (7-8, только с сумкой):
- "Хватит! Ты считать умеешь? Нас всё меньше!"
- "Я к ней не подойду. Ставь сам."
- "Гена, скажи ему! ...Ладно. Молчу."

### Гена
A (1-3):
- "Есть контакт! База фиксирует: зуб на месте."
- "Полундра. Челюсть растёт, а тушёнка кончается."
- "Красавец. На флоте за такое давали внеочередной компот."
B (4-6):
- "Принял. Только ты, Фотограф, по одному не ходи, ладно?"
- "База докладывает: зуб на месте. Ахметыча нет. Хороший обмен?"
- "Как в кубрике перед штормом: тихо и неуютно."
C (7-9):
- "Ставь. Чего уж теперь. Раз начали, надо довести."
- "Слышишь, как рама скрипит? Это не ветер."
- "Если что, рация на частоте Шевченко. Позывной помнишь."

## Lines by the fire

### Последние слова (обречённый друг, первая реплика отдыха)
- Профессор: "Знаете, коллега, я спокоен. Впервые за двадцать шесть лет."
- Дина: "Фотограф, мою тетрадь не читай. Хотя... читай. Потом."
- Гена: "Завтра заступаю на вахту у пещеры. Не скучай, Фотограф."

### После провала (первая реплика, если отдых после поимки)
- Профессор: "Вы бледны, голубчик. Что вы там видели?"
- Профессор: "Зубы подождут. Главное, что вы вернулись."
- Дина: "Ты чего белый такой? Будто привидение увидел."
- Дина: "Опять пустой? Ладно. Живой, и то хорошо."
- Гена: "Фотограф, ты как из торпедного аппарата вылетел. Дыши."
- Гена: "Что бы там ни плавало, к костру оно не сунется."

### R0 (все на месте)
Профессор:
- "Отдыхайте, коллега. Пещера никуда не денется, а вы можете."
- "В шестьдесят первом костёр жгли на этом же месте. Камни те же."
- "Голубчик, не слушайте Геннадия. Никаких голосов в пещере нет."
- "Наука требует жертв, коллега. Это я, разумеется, образно."
Дина:
- "Профессор, можно хоть один ужин без лекции про зубы?"
- "Фотограф, сними меня у костра. Предкам покажу, что живая."
- "Гена, ещё одна байка про подлодку, и копаешь сам."
- "Тушёнка, сухари, чай с дымом. Мама бы в обморок упала."
Гена:
- "База на связи. Шевченко передаёт: погода ясная, нервы крепкие."
- "Правило костра: кто последний пришёл, тот чайник ставит."
- "У нас на флоте кок тоже зубы собирал. Свои."
- "В пещере эфир шуршит. Будто кто-то дышит в микрофон."

### R1 (профессора нет)
Дина:
- (first) "Его каска... Лампа горела. Он её никогда не забывал."
- "Его бревно никто не занимает. Даже Гена."
- "Он ведь знал, да? Он знал, что так будет."
- "Не смотри на раму. Просто посиди со мной."
Гена:
- (first) "Ахметыча нет. Весь эфир прочесал. Тишина, как в Баренцевом."
- "Ничего, Дина. Найдётся профессор. Старики, они упрямые."
- "Вахту несём втроём. Нормально. Бывало и хуже... вроде бы."
- "Ночью опять шорох в эфире. Свою фамилию слышал, честное слово."

### R2 (остался Гена)
- (first) "Дина... Каску не принёс? И правильно. Пусть там светит."
- "Два бревна пустые. Я на них не смотрю. И ты не смотри."
- "Шевченко молчит третьи сутки. База вызывает Базу. Смешно, да?"
- "Ты главное возвращайся. Мне тут чай пить не с кем."
- "Если меня не будет, рация на столе. Не выключай её."

### R3 и запасные (никого нет / пул пуст), серый курсив без имени
- "Костёр трещит. Три пустых места."
- "Рация на столе шипит. В шипении иногда слышно: «Фотограф...»"
- "Чайник Гены ещё тёплый."
- "Рама в темноте блестит. Кажется, она смотрит на огонь."

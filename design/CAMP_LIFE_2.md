# Camp life 2: activities, proximity barks, fire scenes, camp props

Extends `design/CAMP_LIFE.md` (still valid unless replaced here). Rules in English, in-game text in Russian.
Index: 0 professor, 1 Dina, 2 Gena. Stage S = friends_vanished (0, 1, 2; 3 = nobody, ambient only).
"Doomed" = pending_vanish > 0 and this friend is next in order (after deposit 3 / 6 / 9, until the next cave entry).
Scope for the deadline: P1 = ship with existing clips (Idle, Chair_Sit_Idle, walk) + "must" props. P2 = bought clips. P3 = dressing.

## 1. Activities

### 1.1 Rules
- An activity = spot + clip + optional prop + bark pool. Replaces the spot weight table of CAMP_LIFE 1.
- On arrival roll `stay` from the activity's duration range. A friend is eligible for the wander tick (20-35 s, one walker
  at a time, unchanged) only after `stay` has passed. The tick picks a random eligible friend, then a new activity from
  his stage table (never the same activity twice in a row, never a spot that is occupied or targeted).
- Clip: play `clip_buy` if it exists in the friend's AnimationPlayer, else `clip_now`. Code never needs to change when
  clips are bought, only the mapping table.
- Sit spots (Radio stool, Kettle stump, professor's tent stool) must have the SAME seat height as the log seats, or
  Chair_Sit_Idle floats/sinks. Snap to the spot transform exactly like Seat_i.
- New spots are computed in lobby.gd from the new props (same as CAMP_LIFE 1). Spot = 0.7-1.6 m in front of the prop,
  facing it. Place new props BEFORE the path raycasts run; keep every spot >= 0.6 m from any collision box.
- Rest start, greeter, vanish: unchanged (snap to Seats, greeter walks to Jaw_1, GONE frees spots).
- Busy cues (P3, cheap): Gena at Radio = radio dial lamp on + 3D static at -18 dB; Gena at Kettle = steam particles;
  Dina at Sieve = soft rattle loop 3D. Cue stops when the friend leaves.

### 1.2 New spots
| spot | where | facing |
|---|---|---|
| `Radio` | radio crate 1.5 m to the side of Gena's tent door (tent 3) | the radio (stool behind it) |
| `Kettle` | second low stump 1.4 m from the fire centre, OPPOSITE the player's rest stump | the fire |
| `Sieve` | sorting table on trestles, 2.5 m from the equipment table, away from the cave | the table |
| `Wash` | water barrel + basin on a stand, next to Dina's tent (tent 2) | the basin |
| `Fence` | camp edge on the side away from the cave, theodolite tripod 1 m in front | outward, to the steppe hills |
| `Car` | 1.5 m in front of the UAZ bonnet (only if the UAZ prop is in) | the bonnet |
| `TentStool_0` | folding stool 1.2 m in front of the professor's tent door | the camp |

### 1.3 Activity list
Clips to buy (generic names, map to library ids): `stand_work` (working at a table, standing), `sit_type`
(typing/working at a table, sitting), `sit_drink` (drinking while sitting), `sit_read` (reading while sitting),
`kneel_work` (kneeling and working on the ground), `look_around` (looking around), `arms_crossed` (arms crossed idle).
Buy order if credits are short: stand_work, sit_type, look_around, arms_crossed (they cover 9 of 12 activities).

| id | who | spot | stay (s) | clip_now | clip_buy | prop | ships now? |
|---|---|---|---|---|---|---|---|
| `fire_sit` | all | own Seat | 25-45 | Chair_Sit_Idle | sit_drink | mug (hand, optional) | yes |
| `prof_jaw` | professor | Jaw_0..2 | 20-35 | Idle | stand_work | none | yes |
| `prof_read` | professor | TentStool_0 | 30-50 | Chair_Sit_Idle | sit_read | folding stool | yes |
| `fence_look` | professor (S0), Dina (S1) | Fence | 20-30 | Idle | look_around | theodolite | yes |
| `dina_sieve` | Dina | Sieve | 25-40 | Idle | stand_work | sorting table (waist height, so Idle reads) | yes |
| `dina_table` | Dina | Table | 20-30 | Idle | stand_work | existing table | yes |
| `dina_wash` | Dina | Wash | 15-25 | Idle | stand_work | barrel + basin on stand | yes |
| `dina_tent` | Dina | TentDoor_1 | 20-30 | Idle | arms_crossed | bags pile (optional) | yes |
| `gena_radio` | Gena | Radio | 30-60 | Chair_Sit_Idle | sit_type | radio on crate + stool | yes (best one) |
| `gena_kettle` | Gena | Kettle | 20-30 | Chair_Sit_Idle | sit_drink | kettle on tripod, stump | yes |
| `gena_uaz` | Gena | Car | 20-35 | Idle | stand_work | UAZ | needs UAZ prop |
| `gena_watch` | Gena | CaveWatch | 30-50 | Idle | arms_crossed / look_around | none | yes |
(`kneel_work` is optional: Dina at Sieve may use it if the sieve is placed on the ground instead of trestles.)

### 1.4 Weights per stage (0 = never)
| friend / stage | fire_sit | prof_jaw | prof_read | fence_look | dina_sieve | dina_table | dina_wash | dina_tent | gena_radio | gena_kettle | gena_uaz | gena_watch |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Professor S0 | 20 | 40 | 20 | 20 | | | | | | | | |
| Professor doomed | 10 | 70 | 10 | 10 | | | | | | | | |
| Dina S0 | 15 | | | 0 | 30 | 25 | 15 | 15 | | | | |
| Dina S1 | 25 | | | 25 | 15 | 20 | 0 | 15 | | | | |
| Dina doomed | 20 | | | 50 | 10 | 10 | 0 | 10 | | | | |
| Gena S0 | 15 | | | | | | | | 35 | 25 | 25 | 0 |
| Gena S1 | 15 | | | | | | | | 40 | 15 | 0 | 30 |
| Gena S2 | 0 | | | | | | | | 45 | 15 | 0 | 40 |
| Gena doomed | 0 | | | | | | | | 30 | 10 | 0 | 60 |
Without the UAZ prop, move gena_uaz weight to gena_radio. Professor is only present for teeth 0-3, so prof_jaw
(polishing the teeth) naturally exists only while teeth < 4. Dina never goes to the jaw from S1 on.

## 2. Proximity barks
- Trigger: player enters 3.0 m of a friend in STAND or SIT (not WALK, not GONE). Edge trigger: the player must leave
  4.0 m before the same friend can trigger again. Distance check at 5 Hz is enough.
- Cooldowns: per friend 40 s, global 12 s. Max 3 barks per friend per lobby visit (resets on cave entry).
- Blocked while: resting, reading, pause, ending, the greeter's jaw line (6 s window), any subtitle on screen
  (skip, do not queue). A jaw line or rest scene replaces a bark on screen.
- Pool choice: doomed friend -> his `doomed` pool first (each line once), then normal. Else 65 % the current
  activity's pool for the stage, 35 % `generic` for the stage. Fall back: activity pool for any stage -> generic.
- Shuffle bag per pool, no repeat until the pool is exhausted; then reshuffle, never the last 2 used.
- Same subtitle plate. Duration 1.4 + 0.045 s/char, clamp 2.0-3.5 s.
- P3: in Idle-based activities the friend turns his body to the player (2 rad/s) for the line, then back.

## 3. Rest scenes
- Replaces the "1-2 lines" of CAMP_LIFE 1 section 2. Fade, effect, stump camera: unchanged. Fade back after the
  last line.
- Line duration 1.4 + 0.045 s/char, clamp 2.2-4.5 s, gap 0.15 s. Scene <= 25 s (all scenes below fit).
  E/LMB skips the current line after 0.6 s. Hold E 0.8 s skips the rest of the scene. Rest effect applies anyway.
- Speaker `—` = ambient caption (grey italic, no name).
- Choice per rest (first match):
  1. A doomed friend present -> his `lw_*` scene.
  2. Rest after a fail -> unused fail scene for the stage.
  3. The stage's `first` scene not yet played (stays pending until played, so a fail cannot eat it).
  4. Unused pool scene of the stage with `min_teeth` <= teeth set, lowest `order` first, ties random.
     Order makes the mystery escalate: hints first, reveals later.
  5. Fallback: old REST_POOL lines (CAMP_LIFE 1 rules), then AMBIENT.
- No scene repeats in a run (played set reset only on a new run).
- Fail scenes for S0 exist only as a reserve: per GDD the shark spawns after the first vanish, so S0 has no fails.
- Data shape suggestion: `{id, stage, kind: first|pool|fail|last, order, min_teeth, lines: [[speaker_idx, text]]}`,
  speaker_idx -1 = ambient.

## 4. Meshy props
Style for every prompt: "low-poly, flat colors, 1987 Soviet field expedition, worn and dusty, no text, no logos".
Thin parts (antennas, wires, ropes) are made in Godot as primitives, not in Meshy. Collision = one box per prop.

| # | prop | size (m) | where | priority | used by |
|---|---|---|---|---|---|
| 1 | Portable field radio (khaki box, dials, handset) on a wooden ammo crate; antenna = Godot cylinder 1.5 m | crate 0.6x0.4x0.45, radio 0.45x0.3x0.25 | Radio | must | gena_radio |
| 2 | Folding canvas stool, wooden legs (x2 instances) | 0.4x0.4x0.42 | Radio, TentStool_0 | must | gena_radio, prof_read |
| 3 | Sooty tea kettle hanging on an iron tripod over the fire + 3 enamel mugs on a stone | tripod 1.0 h, kettle 0.25 | fire / Kettle | must | gena_kettle, fire_sit |
| 4 | Sorting table on trestles: wooden sieve, tray with grey fossils and shark teeth, brush | 1.2x0.6x0.85 | Sieve | must | dina_sieve |
| 5 | Low stump (duplicate the existing stump, no Meshy) | 0.45 h | Kettle | must | gena_kettle |
| 6 | Water barrel (blue painted steel) + white enamel basin on a wooden stand | barrel 0.6x0.9, stand 0.8 h | Wash | should | dina_wash |
| 7 | Theodolite on a wooden tripod | 1.5 h | Fence | should | fence_look |
| 8 | Boxy 1980s Soviet off-road 4x4 van, khaki, bonnet open, no logos, 4-6k tris | 4.0x1.8x2.0 | camp edge, blocks no path | should | gena_uaz, landmark |
| 9 | Rack with 2 pickaxes and 3 shovels | 1.0x0.4x1.4 | next to the equipment table | should | dressing |
| 10 | Pile of canvas bags and a rolled sleeping bag (x3) | 0.9x0.6x0.5 | at tent doors 1-3 | should | dina_tent |
| 11 | Open wooden box with 15 white enamel mugs | 0.5x0.35x0.25 | by the fire, next to the Kettle stump | nice | scene s0_mugs (text works without it) |
| 12 | Metal water jerrycans (x2) | 0.35x0.17x0.47 | by the UAZ / Wash | nice | dressing |
| 13 | Small petrol generator on a frame | 0.6x0.45x0.5 | 2 m behind the Radio crate | nice | dressing, radio hum source |
| 14 | Laundry line: 2 poles, rope (Godot), telnyashka and a khaki shirt | 3.5 long, 1.9 h | between tents 2 and 3, above head, no collision on cloth | nice | dressing |
| 15 | Fence segment: 3 wooden posts + wire (wire in Godot) | 3.0x0.1x1.1 | Fence | nice | fence_look |

---

# Texts (Russian)

## Barks

### Профессор (только S0)
generic:
- "Коллега, не стойте на солнце. Мангышлак не прощает непокрытых голов."
- "Голубчик, вы снимаете? Снимайте всё. Потом будет поздно."
- "Carcharodon megalodon, коллега. Запомните, как звучит. Музыка, правда?"
- "Здешний ветер я помню... То есть читал о нём. Много читал."
- "Дина опять ворчит? Это у неё научный метод такой."

prof_jaw:
- "Не мешайте, голубчик. Протираю резцы. Им нужна чистота."
- "Видите паз? Четырнадцатый ставили в спешке. Чувствуется."
- "Ни пылинки за двадцать шесть лет. Это противоречит всему, коллега."
- "Она тёплая. Камень на солнце, разумеется. Разумеется."
- "Ещё немного, моя хорошая. Ещё немного."

prof_read:
- "Соловьёв писал скверным почерком. Но честно. Почти всегда."
- "Отчёт шестьдесят первого. Сухо. Слишком сухо для того лета."
- "Тише, коллега. Тут как раз про пещеру. Не хочу сбиться."
- "Вы журнал Соловьёва полистайте. Он у вас в палатке, голубчик."

fence_look:
- "Там, за холмом, был аул. Интересно, жив ли кто-нибудь."
- "Теодолит не врёт, коллега. Рама стоит ровно там, где стояла."
- "Степь не меняется. Люди меняются. Я, например, постарел."
- "Увидите всадника на холме, голубчик, не машите ему."

doomed:
- "Я всё записал, голубчик. Тетрадь в палатке. Это на всякий случай."
- "Вы хорошо работаете. Соловьёв бы вас взял. Он брал лучших."

### Дина
generic S0:
- "Фотограф, плёнка есть ещё? Сними, как я тут загибаюсь."
- "Профессор опять с челюстью шепчется. Я одна это вижу?"
- "Жара отпад. В общаге сейчас дождь. Как я скучаю по дождю."
- "Генка обещал довезти до Шевченко. Врёт, конечно. Но клёво врёт."
- "Чего встал? Иди копай. Практика сама себя не пройдёт."

generic S1:
- "Не ходи к раме один. Вообще не ходи. Ладно?"
- "Его кружку не трогай. Пусть стоит."
- "Я не плачу. Это песок. Тут везде песок."
- "Фотограф, ты же всё через объектив видишь. Скажи, что это сон."
- "Генка шутит вдвое больше. Значит, ему вдвое страшнее."

dina_sieve S0:
- "Просеиваю отвал. Одни ракушки. Никакого мегалодона, одна тоска."
- "Смотри, позвонок акулий. Маленький. Хоть кто-то тут нормального размера."
- "Профессор велел трясти сито с любовью. Трясу с ненавистью. Работает."
- "Не стой над душой. Пыль на объектив сядет, будешь ныть."

dina_sieve S1:
- "Сею песок, чтобы руки занять. Голова пусть отдыхает."
- "Тут в отвале пуговица. Латунная, старая. Шестьдесят первый, наверное."
- "Профессор бы сказал: «Аккуратнее, голубчик». Теперь некому."

dina_table S0:
- "Каски на складе старые, с номерами. Пятнадцать штук. Нас четверо."
- "Батарейки сели, тушёнка вздулась. Ведомость не сходится. Как всегда."
- "Сумку берёшь? Распишись. Тут всё казённое, даже я."
- "Бери радар, не бери радар. Мне в лом спорить, я записываю."

dina_table S1:
- "Его каску он взял сам. Я проверяла по ведомости."
- "Список снаряжения на четверых. Вычёркивать не буду. Не дождётесь."

dina_wash:
- "Не смотри. Умываюсь. Вода тёплая, как чай, и такая же мутная."
- "Генка опять бочку не долил. Флот, называется."
- "В Алма-Ате сейчас яблоки. А тут песок даже в ушах."
- "Вода в бочке кругами пошла. Сама. Ветра нет. Ну и ладно."

dina_tent:
- "Вытряхиваю спальник. Там полпустыни. И скорпион, кажется. Шучу. Наверное."
- "Мне переодеться можно? Фотограф, кругом марш."
- "Пишу предкам. Вру, что всё клёво. Поверят."
- "В палатке душно, снаружи жарко. Выбираю меньшее из зол."

fence_look (S1):
- "Он тут стоял каждый вечер. Смотрел на холм. Теперь я смотрю."
- "На холме был всадник. Мигнула, и нет его. Генке не говори."
- "Отсюда пещеру не видно. Поэтому я здесь."
- "Аул за холмом пустой. Я в бинокль смотрела. Совсем пустой."

doomed:
- "Фотограф... Если что, тетрадь мою возьми. Там всё. Не смейся."
- "Меня ночью рама звала. По имени. Генке ни слова."

### Гена
generic S0:
- "Фотограф, приём! Как слышишь? Кивни, если слышишь."
- "У нас на флоте молчунов уважали. Ты бы до мичмана дослужился."
- "Профессор с рамой разговаривает, я с рацией. Каждому своё."
- "Береги каску, Фотограф. Каска казённая, а голова своя."
- "Полундра, обед! Ну, почти. Тушёнка на солнце греется."

generic S1:
- "Держись ближе к костру, Фотограф. Вахта теперь усиленная."
- "Без «голубчика» непривычно. Ахметыч бы сейчас уже лекцию читал."
- "Дину одну надолго не оставляй. Я тоже не оставляю."
- "Шучу, шучу. А что делать, плакать? Не по уставу."
- "Лампа на его каске горела? Значит, батарейки наши. Хорошие."

generic S2:
- "Ну что, экипаж из двух человек. Ты капитан, я кок."
- "Не стой так тихо. Я начинаю думать, что тебя тоже нет."
- "Всё нормально, Фотограф. Всё по уставу. Почти всё."
- "Говорят, последний на борту гасит свет. Я свет не гашу."
- "Иди, иди. Я тут. База на месте."

gena_radio S0:
- "База на приёме. Шевченко, как слышите? Три балла, нормально."
- "Тише, Фотограф. Сводку принимаю. Ясно, жарко, тушёнка."
- "Эфир сегодня шумный. Будто кто-то на нашей волне дышит."
- "Рация как мичман: пока не стукнешь, не заговорит."

gena_radio S1:
- "Шевченко молчит. Все частоты прочесал. Тишина, как в Баренцевом."
- "На три с половиной кто-то назвал мою фамилию. Его голосом."
- "Не мешай, Фотограф. Если это он, хочу расслышать."
- "Слышимость ноль баллов. Зато помехи разговорчивые."

gena_radio S2:
- "База вызывает Шевченко. Тишина. База вызывает Базу. Смешно."
- "Там Дина. Говорит, ей холодно. Я не отвечаю. Правильно?"
- "Если меня услышишь в эфире, ты молчи. Ты это умеешь."
- "Ахметыч передаёт привет. Через помехи. Я ему не верю."

gena_kettle S0:
- "Чайник на флоте закон. Кто не ставит, тот на камбузе не ест."
- "Чай с дымком, по-флотски. Сахар не дам, сахар стратегический."
- "Профессор без сахара, Дина с тремя. Ты пей, что дают."
- "Кружки старые, с номерами. Тебе девятая досталась. Не спрашивай."

gena_kettle S1-S2:
- "Чайник ставлю на всех. Привычка. Потом лишнее выливаю."
- "Попей горячего. Внутри холодно, даже когда снаружи сорок."
- "Сахар кончился. Заварка кончается. Шутки пока есть."

gena_uaz (S0):
- "Карбюратор чищу. УАЗик как подлодка: заглох, и все молчат."
- "Не заводится. Свечи в порядке, бензин есть. Просто не хочет."
- "Довезу до Шевченко за полдня. Если степь колёса не съест."
- "Фотограф, подай ключ на тринадцать. А, у тебя камера. Отставить."

gena_watch S1:
- "Стою на вахте. Если что выплывет, свистну. Громко."
- "Отсюда лампу его каски видно. Горит. Вторые сутки горит."
- "Пещера дышит. Вдох на закате, выдох утром. Я засёк."
- "Не ходи пока, Фотограф. Ну... или ходи. Я посмотрю."

gena_watch S2:
- "Вахта у пещеры. Одна смена, без подмены. Как в дальнем походе."
- "Там две лампы теперь. Я посчитал. Не люблю считать."
- "Если я сюда приду и не вернусь, ты не виноват. Понял?"
- "Иди. Я постою. Кто-то же должен ждать на берегу."

doomed:
- "Фотограф, рация на частоте. Позывной «База». Запомни на всякий."
- "Странно. Совсем не страшно. Как перед дембелем."

## Rest scenes

### S0 (все трое)
`s0_tea` (pool, order 1):
- Гена: Правило костра: кто последний пришёл, тот чайник ставит. Фотограф, это намёк.
- Дина: Он только из пещеры, Гена. Имей совесть.
- Гена: Совесть есть. Заварки нет.
- Профессор: Заварка в ящике с надписью «Formalinum», Геннадий. Не перепутайте ящики.
- Гена: ...Понял. Пью воду.

`s0_why` (pool, order 2):
- Дина: Профессор, а почему Мангышлак? Есть же Каратау, там хоть тень бывает.
- Профессор: Потому что она здесь, Дина. Она всегда была здесь.
- Дина: «Она». Вы о челюсти как о родственнице говорите.
- Профессор: Родственники у меня были мягче, голубчик. Ешьте тушёнку.

`s0_air` (pool, order 2):
- Гена: В пещере эфир шуршит. Будто кто-то дышит в микрофон.
- Профессор: Геннадий. Никаких голосов в пещере нет.
- Дина: А про голоса никто и не говорил.
- Профессор: ...Пейте чай. Все пейте чай.

`s0_mugs` (pool, order 3, min_teeth 1):
- Гена: Профессор, кружки в ящике с номерами. Пятнадцать штук. На кого брали?
- Профессор: Это не наши. От прошлой экспедиции остались.
- Дина: Двадцать шесть лет в степи, и ни одной ржавой?
- Профессор: Хорошая советская эмаль, коллеги. Фотограф, вам девятая.

`s0_rider` (pool, order 4, min_teeth 2):
- Дина: На холме весь вечер всадник стоял. Старик. На нас смотрел.
- Профессор: Старик? В белом тюрбане? С посохом поперёк седла?
- Дина: Ну да. Вы его знаете?
- Профессор: Нет. Нет, голубчик. Тот бы уже не сел на коня.
- Гена: Фотограф, запиши: профессор знает всех стариков Мангышлака.

### S1 (Дина и Гена)
`s1_helmet` (first):
- Дина: Его каска... Лампа горела. Он её никогда не забывал.
- Гена: Весь эфир прочесал. Тишина, как в Баренцевом.
- Дина: Фотограф, ты же был там. Ты его видел? Хоть что-нибудь?
- Гена: Не дави, Дин. Видел бы, кивнул бы. Он у нас такой.

`s1_morse` (pool, order 1):
- Гена: Дин, давай морзянке научу. Точка, тире. В жизни пригодится.
- — Дина стучит ложкой по кружке. Коротко, зло.
- Гена: «От-ста-нь». Отлично! Талант. Фотограф, слышал? Талант.
- Дина: Я и подлиннее могу простучать. Тебе не понравится.

`s1_voice` (pool, order 2):
- Гена: Ночью на три с половиной кто-то назвал мою фамилию.
- Дина: Гена, не смешно.
- Гена: А я не смеюсь. Голос его был. «Голубчик», говорит.
- Дина: Выключи рацию на ночь.
- Гена: Не могу. Вдруг это правда он.

`s1_list` (pool, order 3, min_teeth 4):
- Дина: Я нашла у него список шестьдесят первого. Пятнадцать фамилий.
- Гена: И?
- Дина: Четырнадцать зачёркнуты. Один нет. «Рахимов М., лаборант».
- Гена: Так он тут уже был. И двадцать шесть лет молчал.
- Дина: Фотограф, ты журнал переснимал. Ты знал?

`s1_count` (pool, order 4, min_teeth 5):
- Дина: Я посчитала. Три зуба, профессор. Ещё три, и следующий.
- Гена: По алфавиту я раньше. Гена, потом Дина. Так что не спорь.
- Дина: Это не алфавит, Гена. Это очередь.
- Гена: Тогда я встану перед тобой. Флот своих не сдаёт.

### S2 (Гена один, говорит игроку)
`s2_first` (first):
- Гена: Дина... Каску не принёс? И правильно. Пусть там светит.
- Гена: Я её бревно пледом накрыл. Чтоб не так пусто.
- Гена: Ничего. Экипаж из двух человек. Тоже экипаж.

`s2_navy` (pool, order 1):
- Гена: На лодке боцман говорил: страшно всем, просто он громче.
- Гена: Я теперь за боцмана. Громко у меня выходит?
- Гена: Ладно, не отвечай. По глазам вижу, что громко.

`s2_air` (pool, order 2):
- Гена: Вчера Дина вышла в эфир. Сказала: «База, холодно».
- Гена: Я не ответил. Сидел и слушал, как она зовёт.
- Гена: Ты бы ответил? ...Вот и я не знаю.

`s2_callsign` (pool, order 3, min_teeth 7):
- Гена: Знаешь, почему ты Фотограф? Ахметыч сам придумал. Ещё в Алма-Ате.
- Гена: Говорил: в экспедиции должен быть тот, кто всё снимет. И вернётся.
- Гена: Как он сам тогда, в шестьдесят первом. Понимаешь теперь?

### После провала
S0 (резерв, в текущих правилах недостижимо):
`f0_a`:
- Профессор: Вы бледны, голубчик. Что вы там видели?
- Гена: Отставить расспросы. Человеку чаю.

`f0_b`:
- Профессор: Зубы подождут. Главное, что вы вернулись.
- Дина: Вот. Профессор сказал. Гена, запиши в вахтенный журнал.

S1:
`f1_a`:
- Гена: Фотограф, ты как из торпедного аппарата вылетел. Дыши.
- Дина: Что там было? Ты белый, как известь.
- Гена: Что бы там ни плавало, к костру оно не сунется. Правда, Дин?

`f1_b`:
- Дина: Опять пустой? Ладно. Живой, и то хорошо.
- Гена: Зубы обратно закопались? Пусть. Они упрямые, а мы упрямее.

S2:
`f2_a`:
- Гена: Живой! Фотограф, живой. Я уже рацию слушать начал.
- Гена: Садись. Чай горячий. Руки трясутся? У меня тоже.

`f2_b`:
- Гена: Оно тебя видело, да? Ничего. Значит, ты ему нужен целым.
- Гена: Ещё раз так вылетишь, привяжу тебя к УАЗику. За ремень.

### Последние слова (обречённый друг)
`lw_prof` (S0, после 3-го зуба):
- Профессор: Знаете, коллеги, я спокоен. Впервые за двадцать шесть лет.
- Дина: Двадцать шесть? Вы же говорили, что здесь впервые.
- Профессор: Я много чего говорил, голубчик. Фотограф, журнал у вас. Берегите.
- Гена: Ахметыч, вы как на проводах говорите. Не пугайте молодёжь.

`lw_dina` (S1, после 6-го зуба):
- Дина: Фотограф, мою тетрадь не читай. Хотя... читай. Потом.
- Гена: Какое «потом», Дин? Завтра вместе пойдём.
- Дина: Гена, расскажи про подлодку. Ту, длинную. Я не буду перебивать.
- Гена: ...Ну, слушай. Было это в Баренцевом море...

`lw_gena` (S2, после 9-го зуба):
- Гена: Завтра заступаю на вахту у пещеры. Не скучай, Фотограф.
- Гена: Странно. Совсем не страшно. Как перед дембелем.
- — Рация на столе щёлкает. Тихо, на три с половиной: «База... приём...»
- Гена: Слышу, Ахметыч. Слышу. Завтра.

### Новые ambient (S3 и запас)
- "Кружки в ящике. Пятнадцать. Одна ещё тёплая."
- "Над костром качается пустой чайник. Ветра нет."

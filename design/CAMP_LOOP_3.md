# Camp loop 3: fire -> sleep -> morning -> equip -> cave; tool viewmodels

Replaces the rest rule of CAMP_LIFE 1/2 (needs_rest, hold E by the fire only). Everything else (activities, barks, scenes, diaries) stays.
Index: 0 professor, 1 Dina, 2 Gena. d = friends_vanished (0..3). Rules English, in-game text Russian.

## 1. Camp cycle (state machine)
`GameState.camp_step`: MORNING -> (cave trip) -> NEED_FIRE -> NEED_SLEEP -> MORNING. Replaces `needs_rest` (keep `needs_rest` as a getter: step != MORNING, so old code and autotest still compile).
Start of a run = MORNING (day, as now). Cave exit or fail -> NEED_FIRE, night = true (the teleport hides the switch).

| step | player must | gate message when he tries something else |
|---|---|---|
| NEED_FIRE | hold E 0.6 s at the fire (existing) | cot prompt: "Сначала к костру: ребята ждут." Cave: "Сначала к костру. Ребята ждут." Table: "Склад закрыт до утра." |
| NEED_SLEEP | hold E 0.8 s on the cot of tent 4 | fire prompt: "Пора спать. Твоя палатка крайняя." Cave: "Сначала выспись. Палатка ждёт." Table: same closed text |
| MORNING | equip (section 3), walk to the cave | cot prompt: "Выспался. Пора за снаряжением." |

Q2 answer: the fire stays required, but it is the shortest step (hold + one short scene, section 2). The fire is where the story is told; sleep is where the world changes. Teeth deposit in the jaw (greeter, existing) comes before both.
New prompts: fire "Удерживай E: сесть к костру"; cot "Удерживай E: лечь спать".

## 2. The night, with timing (target 50-70 s, all of it with content)
1. Return, deposit teeth, greeter line (existing, ~10 s). The vanish of the doomed friend NO LONGER happens on cave entry: it happens during sleep (step 4).
2. Fire (~8-12 s). Scene choice as in CAMP_LIFE_2 section 3, plus: cap at 3 lines (lines[:3]) except `lw_*` and `first` scenes; E skips a line after 0.6 s, hold E 0.8 s skips the scene. If no unplayed scene is left: one ambient line only (~3 s). The fire no longer recharges the dynamo.
3. Walk to tent 4 (~4 s). Hold E on the cot.
4. Sleep (~6 s). Fade to black 0.6 s. Dream vignette (2.1). While black: doomed friend -> GONE, d+1 (sky dread), radio static sfx, dynamo = 100 %, night = false, player placed at the cot. Fade in 1.0 s.
5. Morning line (subtitle 3 s) + hint (2.3), ~5 s.
6. Table, equip, walk to the cave (~15 s).

### 2.1 Dream vignette (2.5-4 s, skippable by E/LMB after 1.2 s)
Black screen, ONE caption line (Caveat, grey), `shark_sketch` texture tinted red (alpha 0 -> 0.35 -> 0 over the vignette, scale 1.0 -> 1.15), shark hum sfx (existing) fading in, heartbeat = low sine 60 Hz pulsing at 70 bpm (Sfx). Alpha and hum volume scale with dread (d0 0.1, d3 0.5). Pool per d, shuffle bag, no repeat in a run. Night 1 (d0) is a short 2.5 s dream so the loop shape is learned.
New strings:
- d0: "Тебе снится челюсть. Она собрана. Она улыбается." / "Тебе снится жара. Даже во сне хочется пить."
- d1: "Тебе снится вода. Она поднимается по лодыжкам. Тихо." / "Кто-то стучит ложкой по кружке. Точка, тире. Ты не знаешь, что это значит." / "Над тобой плывёт тень. Лампа на чьей-то каске всё ещё горит."
- d2: "Костёр потух. Рядом никого. Кружки стоят в ряд, и все тёплые." / "Рация шепчет твоё имя. Голосом Дины." / "Тень проходит сквозь палатку. Ей всё равно, что ты спишь."
- d3: "Тебя кто-то считает. Раз. Два. Ты слышишь только своё число." / "Ты сжимаешь зуб в кулаке. Он дышит." / "Она больше не плывёт. Она стоит у входа и ждёт."
Veteran loop (trip 4-6): skip dream ~2.5 s sleep, skip fire scene ~3 s, so the whole night is ~35 s; a curious player gets full content.

### 2.2 Morning wake line (new `MORNING_LINES`)
If a friend vanished this night, play only his line (with static sfx):
- prof: "Профессора нет. Его палатка нараспашку, постель ещё тёплая."
- Dina: "Дины нет. Её кружка стоит на бревне нетронутой."
- Gena: "Гены нет. Рация включена. В эфире только дыхание."
Else by d: 0 "Утро. Солнце уже жарит." / 1 "Утро. Жара какая-то мутная." / 2 "Утро. Небо серое, как жесть." / 3 "Утро. Ни ветра, ни птиц."
His seat at the fire stays empty (existing GONE). Cheap extra: leave his tent lantern on.

### 2.3 Morning hint (tool advice, makes equipment a real choice)
Speaker = random alive friend, normal subtitle with portrait, 1 s after the wake line. Pick: 70 % dig tool with more remaining teeth (floor -> radar, lake -> sieve, tie random), 30 % camera if d >= 1. Count remaining by `DigSpot` type.
- radar, prof: "Голубчик, сегодня радар. Зубы лежат в грунте, их надо слушать."
- radar, Dina: "Радар возьми. Пищит, как моя мать, зато находит."
- radar, Gena: "Фотограф, радар на борт! Без писка ты слепой."
- sieve, prof: "В озёрах зубы в иле, коллега. Без сита не достанете."
- sieve, Dina: "Озёра помнишь? Там ил. Возьми сито, руки целее будут."
- sieve, Gena: "Зубы в воде, Фотограф. Сито в руки, и полундра."
- camera, Dina: "Камеру не забудь. Вспышка её отпугивает. По-моему."
- camera, Gena: "Вспышка, Фотограф. Вспышка и бегом. По уставу."

### 2.4 Mornings by dread (TimeOfDay, day = 1; suggested values)
| d | cloud_cover | fog density | fog colour | sun energy | look |
|---|---|---|---|---|---|
| 0 | 0.20 | 0.002 | #d9c8a0 | 1.0 | clear blue, hot |
| 1 | 0.45 | 0.005 | #cdbf9f | 0.8 | hazy, pale sun |
| 2 | 0.75 | 0.010 | #9a9d94 | 0.5 | overcast, grey tin sky |
| 3 | 1.00 | 0.016 | #7d8582 | 0.3 | sun a dim white disc, thick fog, grass wind x0.2 |
Set instantly while the screen is black. Night dread (red moon) unchanged.

## 3. Mandatory equipment
Rule (checked at the cave mouth): both slots filled AND at least one of radar/sieve. Without a digger the trip is pointless; the 2nd slot forces a choice among map, camera, bag or the second digger.
- Cave mouth messages: no digger "Без радара или сита зубов не достать." One item "Возьми второй предмет." Nothing "Без снаряжения в пещеру нельзя." Teleport blocked, existing message channel.
- Table prompt "E: как вчера (радар + камера)" (template "E: как вчера (%s + %s)"), shown only if `GameState.last_loadout` exists. One press fills both slots; manual picking still works. Reset on restart.
- Table is open only in MORNING.
- Expected: trips 1-2 radar+sieve, from trip 3 the player swaps one for camera/bag after meeting the shark.

## 4. Viewmodels (item only, no hands; flashlight stays right, untouched)
New `scripts/tool_viewmodel.gd` in the same viewmodel root as the flashlight (same FOV/layer, ModelLib with primitive fallback). Left lower: pos (-0.30, -0.26, -0.55), rot (15, 25, 0) deg, fit ~0.30 m; keep >= 0.35 m from the flashlight at 16:9 and 4:3.
- Active item: first equipped digger by default; keys 1/2 and mouse wheel switch slots; swap anim 0.2 s (down 0.2 m, swap, up). Map and bag have no viewmodel (empty hand). Q raises the camera temporarily whatever is active, then returns.
- Auto: LMB hold on a matching dig spot switches the right tool in, so a wrong item in hand is never a failure.

| item | idle | action | cost |
|---|---|---|---|
| Radar (radar_user.glb) | tablet tilted up 25 deg, sway 0.5 deg at 0.3 Hz. Screen = 5 emissive BoxMesh bars on geomain, lit = ceil(5*(1-dist/20)); beyond 20 m one dim dot. | Per beep: bars flash (emission 1.0 -> 0.3, 0.12 s), a ring (quad, scale 0.2 -> 1, alpha 1 -> 0, 0.35 s) pulses on the screen, model kicks back 0.02 m in 0.08 s. Beep rate already follows distance. LMB hold on a floor tooth: tablet tilts down 30 deg, ring every 0.25 s, 1 mm shake at 12 Hz. | 0.75 h |
| Sieve (sieve_user.glb) | held low, 20 deg forward, bobs with steps | LMB hold on a lake tooth: shake `x = sin(t*14)*0.05`, roll +-7 deg, amplitude 60 % -> 100 % with progress; CPUParticles3D under the mesh (18/s, 0.6 s life, 1 cm grey/brown boxes, gravity) = sand falling; scrape loop sfx matches. At 100 %: sieve lifts 0.1 m, tooth_a (0.15 m) shows in it 0.4 s, chime. | 0.75 h |
| Camera | at hip, lens forward; lamp sphere (r 1 cm) on top: green ready, red blinking 2 Hz on cooldown | Q: to the eye in 0.12 s (pos 0, -0.05, -0.30); white ColorRect alpha 0.85 -> 0 in 0.25 s + OmniLight3D burst (energy 8, 0.1 s) + click; recoil 0.05 m back, pitch -4 deg; returns in 0.25 s. On cooldown: lamp blinks, dry click, no text. | 0.5 h |
Switch / Q override / auto select: 0.5 h.

## 5. Build order (hours) and cuts
1. camp_step state machine, gates, messages, cave check (1.0)
2. Equipment rule + last-loadout button (0.5)
3. Sleep: cot, black screen, dream, vanish moved to sleep, dynamo recharge, morning line (1.25)
4. Fire trim: 3-line cap, skip, ambient fallback (0.25)
5. Viewmodels: switch + sieve + camera + radar (2.25)
6. Morning hints (0.5)
7. Sky mornings by d (0.5)
8. Autotest: NEED_FIRE -> NEED_SLEEP -> MORNING, equipment gate, vanish on sleep, fail also lands in NEED_FIRE (0.5)
Total ~6.75 h; loop alone (1-4, 6, 8) ~4 h.
Cut first: 7 sky -> radar bars (keep beep pulse) -> hints (keep wake lines) -> dream visuals (text only) -> last-loadout button -> auto tool switch. Never cut: gates, equipment rule, sleep, sieve and camera animation.

## 6. Tuning knobs
FIRE_HOLD 0.6, SLEEP_HOLD 0.8, FIRE_SCENE_MAX_LINES 3, DREAM_SECONDS 2.5-4, DREAM_SKIP_AFTER 1.2, MORNING_FADE 1.0, HINT_DIG_CHANCE 0.7, SIEVE_SHAKE_HZ 14, camera cooldown 10 (existing), radar bar range 20 m.

## 7. Open points
- Vanish moved from cave entry to sleep: place the helmet in the cave at sleep, check every consumer of `pending_vanish`.
- Fail path uses the same loop (fire fail scene, then sleep), no shortcut.
- Web build: CPUParticles3D only.

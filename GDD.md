# Megadig (working title)
Pitch: four paleontologists go down into a cave to rebuild a megalodon jaw from its teeth. With every tooth set in place, one of them goes missing.

Pillars:
1. The goal is readable in 30 seconds: an empty jaw in the lobby and the "N/10" counter.
2. Darkness and sound: a flashlight, a radio, the scanner beep. You see little and hear a lot.
3. Progress = fear: the more teeth are set, the fewer friends are left and the more shark there is.

Core loop:
- 30 sec: pick up to 2 items at the equipment table -> go into the cave -> find a spot -> extract the tooth with the right tool.
- 5 min: carry teeth to the lobby -> set them in the jaw frame -> a friend goes missing -> the shark gets more aggressive.
- Session (8-12 min): 10/10 teeth -> ending.

Player & controls (first person, CharacterBody3D):
- WASD move, mouse look, Shift sprint, F flashlight, LMB or E hold = break a tooth out of the wall, E interact (tables, jaw, diaries), R squeeze (sharp R-R into the shark's face scares it), Tab map, Esc pause.
- Walk 3.5 m/s, sprint 6 m/s, height 1.8 m. Flashlight always on hand and takes no slot.

Viewmodels: only the item itself, no hands or arms (applies to all held items).

Dynamo flashlight "zhuchok" (player's viewmodel, model by the user):
- Charge 0-100%. Drains 100% -> 0% in 6 s, only in the cave (like a real dynamo). Brightness and range follow the charge (flicker below 20%).
- R = one squeeze per press (no hold, 0.25 s debounce): +30% (~1.8 s of light), lever animation, one-shot recorded sound: squeeze_outdoor.ogg (dry, lobby) / squeeze_cave.ogg (echo, source 20.93-24 s).
- Squeezing is loud: the shark hears it within 10 m (like sprinting). Dilemma: light vs silence.
- F toggles the light off (charge does not drain while off).

Equipment table (lobby): 2 slots per trip, swapped at the table only.
| item | effect |
|---|---|
| Map | Tab shows a white sheet that fills in as you explore: chambers you entered, tunnel stretches you walked, landmark icons. No player mark, no names |
| Ground radar | beeps faster near a wall tooth (14 m -> 1.5 m, 1.3 s -> 0.22 s, steady tone < 2.6 m); hears only its own block and 2 graph steps around; the only way to find "deep" teeth |
| Find bag | carry 3 finds instead of 1 |

Every find is a lump of raw rock: wash it at the camp table (3D mini-game with the sieve, every time) to get the tooth, then set it in the jaw. Light burst: dynamo charge jumping from <=45% to >=75% within 1 s with the shark in the beam (<14 m, <22 deg) makes it flee for 3 s (cooldown 3 s).

Cave (details: design/PROC_CAVE.md): procedural, from a pool of 6 caves baked offline (tools/bake_cave.gd: seeded graph -> SDF -> mesh). Stage = friends gone: stage 0 small (12 chambers), stages 1-2 medium (13-14), stage 3 large (16). A new cave replaces the old one only during the sleep when a friend vanishes (after 3, 6, 9 teeth set); between those it stays the same. Entrance always in the same place. Every block (chamber or tunnel) has its own landmark, unique in the cave: props, geology or wall paintings in chambers, painted numbers / letters / symbols in tunnels.

Teeth: only in the cave walls (0.8-2 m up), one per block, never near the entrance, laid out while the screen is black (never appear in view). Count = teeth still needed for the next vanish + 2 spare. Visible teeth: a fossil tooth flat in a lump of rock, glints in the beam within 8 m. Deep teeth (~40%): only a dark lump, found by the radar. Hold LMB or E for 1.6 s within 2.4 m -> raw rock in the bag.

Friends (3 figures in the lobby, one model, different helmet colours):
- After 3, 6 and 9 teeth set, one of them goes missing. It happens while the player is in the cave: a scream/static on the radio.
- In the new cave the player finds the missing friend's helmet (a deep chamber, dead ends first), its lamp still on. Unfound helmets move into every next cave.

Sanity and the ghost shark (details: design/SANITY.md; the hunter in design/SHARK_AI.md is cancelled):
- Sanity 0..100 from the first trip. Drains in the cave (faster in the dark, running, digging in the dark, each missing friend, seen visions, helmets); restored by light on a vision, teeth, washing, the jaw, the camp; sleep sets it to 100 - 10 per missing friend.
- The shark never catches you. It is a vision the hallucination director shows: silhouettes in tunnels, a shadow where you were not looking, a fake lunge at the lowest sanity. Plus sounds (breath behind you, clicks, falling rocks, echo of your steps, radio), light stutter / dim beam, ringing in the ears, heartbeat, heavy breathing, vignette and desaturation. No text.
- Light burst or the beam on a vision makes it vanish and calms you.
- Sanity 0: 4 s breakdown (one rescue per trip: squeeze the dynamo with the light on), then black -> fail.
- Lobby = safe zone.

Win / fail:
- Win: 10/10 -> the jaw closes, final scene of 5-10 s (alone in the lobby).
- Fail: breakdown at 0 sanity -> teeth in the bag are lost, set teeth stay, restart in the lobby.

Out of scope: friends' AI, dialogue trees, upgrades, runtime cave meshing (too slow in the browser), swimming.

References:
- Metal-detector games -> beep-driven search.
- Expedition horror -> lost friends as the main dread.
Level layout: procedural caves (design/PROC_CAVE.md). The old hand-traced cave (data/cave_graph.json) is no longer used in game.

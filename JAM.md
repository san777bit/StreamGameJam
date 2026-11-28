# 100$ StreamJam

Page: https://itch.io/jam/streamjam (host: Idos). 41 joined on 2026-11-26.

## Dates (Almaty, UTC+5)
- Start: 27 Nov 2026 00:00 (itch: 26 Nov 19:00 UTC)
- Deadline: 30 Nov 2026 00:00 (itch: 29 Nov 19:00 UTC). ~72 hours.
- The page does not name a timezone. The itch header (UTC) and the Russian text (00:00) match only at UTC+5, so I assume the host's local time is UTC+5. Check the countdown on itch.
- Theme: **"Акульи челюсти" (Shark jaws)**, announced 27 Nov 2026.
- User direction: 3D archaeology game, horror elements possible. No references to the movie "Jaws".

## Rules
- Any engine. We use **Godot 4**.
- Solo or team of up to 3.
- Public assets (free or bought) are allowed. Your own assets made before the start are NOT allowed.
- No other people's music or copyrighted characters.
- AI is allowed. **The game page must say what was made with AI.**
- Streaming is optional. Without a stream you must post a **video devlog in Discord** (https://discord.gg/DdVyJWkghw).
- Joining gives the host permission to show the game and stream clips on their channel and on YouTube.
- Not specified: build format, size limits, submission fields, judging criteria.

## Judging
- Judged by a panel (idosadno, sobigdrasil, egorposk). No criteria are published.
- All games get played on stream. So: a clear first 30 seconds, readable on a stream, fun to watch, short (5-15 min), no install pain.
- One prize: $100.

## Build target (our decision)
- **Web (HTML5) as the main build**, so a streamer can play in the browser in one click. Add a Windows .exe as a backup.
- Godot 4 web: use the Compatibility renderer and test the build in itch embed early (day 1).

## Links
- Discord: https://discord.gg/DdVyJWkghw
- Telegram: https://t.me/Idosadno

## Team and constraints
- Solo (user + Claude). User time: **10-15 hours** in total.
- 3D low-poly. The user models in Blender during the jam (no pre-made own assets). Claude writes the code.
- The user streams development on Twitch.
- Implication: one core mechanic, one small scene, 3-6 simple models. Must-haves fit in ~8 hours, the rest is polish and buffer. Web build tested by hour 3.

## Concepts (27 Nov)
1. **Megadig** (recommended): first-person dig site. A scanner beeps faster near finds, hold LMB to dig out a tooth, carry it to the megalodon jaw frame in camp. An "Awakening" meter grows per tooth; at night a ghost shark circles, you hide in the tent. Risk: medium (digging repetition).
2. **Maw Temple**: tomb raider in a shark-cult temple, corridors close like jaws on a timer, grab relics and run. Risk: medium-high (platformer timing, archaeology secondary).
3. **Fossil Hunt**: night lab, scrape rock off fossils, assemble the jaw; horror only as atmosphere. Risk: low code, low stream appeal.

## Scope (chosen: Megadig)
| feature | must/should/cut | owner | est. hours |
|---|---|---|---|
| Level blockout in Blender (.glb) | must | user | 1 |
| Godot project + web export tested in itch | must | Claude | 0.5 |
| First-person controller | must | Claude | 1 |
| Scanner + beep sound | must | Claude | 1.5 |
| Digging + tooth pickup | must | Claude | 1.5 |
| Jaw frame, slots, N/10 HUD | must | Claude | 1.5 |
| Night wave + ghost shark + tent | must | Claude | 1.5 |
| Start / win / fail screens | must | Claude | 1 |
| Models: jaw, tooth, tent, rocks, shark | must | user | 2-3 |
| Sound effects (beep, dig, shark) | should | Claude (sfxr/free) | 0.5 |
| Final cutscene "jaw closes" | should | Claude | 0.5 |
| Music (own / public domain) | cut first | - | - |
| 3 dig zones (else 1) | should | user | - |

User time: blockout 1 h + models 2-3 h + playtesting. Claude's code (~8 h) runs in parallel.

## Credits / third-party assets (for the itch page)
- Cave footsteps: freesound.org #841721 "cave steps" by brr_brr_mew_effects (cut into 10 single steps). License: check on freesound before submit.
- Dynamo flashlight squeeze: user's recording (2abbb9682a71ac6.mp3).
- Day forest ambience: freesound #855190 "Kranzberger Forst" by psi089 (90 s loop, highpass 160 Hz).
- Night ambience: freesound #333221 "night crickets back porch" by hdfreema (90 s loop, highpass 300 Hz against mains hum).
- Outdoor footsteps: freesound #316825 "quick steps 3" by hubis000 (10 single steps).
- Radar: freesound #426404 "detector" by fennelliott (one beep + the steady on-target tone).
- Shark breathing + cave room tone: freesound #203117 "sleeping cave monster" by sclolex (full loop on the shark; quiet parts glued into the cave ambience).
- Heavy breathing (sanity): freesound #772119 "hard breathing" by josephjcox (95-135 s section, highpass 80 Hz, 22.6 s loop).
- Heartbeat (sanity): freesound #719499 "my heart beating very accelerated" by alixkubdel1236 (58 beats cut between beats, slowed in game).
- Ringing in the ears (sanity): freesound #377207 "tinnitus" by tnturner (pitched down x0.7, lowpass 3.5 kHz, slow swells, quieter).
- Licenses of all of the above: check on freesound before submit (CC-BY needs attribution, CC-BY-NC is not OK if the jam has prizes/sales).
- Running breath: freesound #798336 "breathing man" by davidjohnson2019 (highpass 100 Hz, light denoise, 10 s loop).

# CUTSCENES.md - dialogue staging, intro, ending (Megadig)

Staging only. Lines come from `design/STORY_2.md` (writer, in parallel). Here lines are referenced by
their order in STORY_2 sections: intro `I-L1..I-Ln`, fire scenes as they are in `CampDialogue.SCENES`,
ending `E-L1..E-Ln`. If STORY_2 has a different count, use the mapping rules given per section.

No new animations. Clips available on every friend: `Idle`, `Chair_Sit_Idle_M/F` (sit clip), `walk`,
`sit_drink`, `look_around`, `stand_work`, `sit_type`, `arms_crossed` (friend.gd ACT_CLIPS).
Models: friends `assets/characters/<name>/<name>_idle_sit.glb` (+ `_static.glb` for silhouettes),
`assets/models/camp/uaz.glb`, `assets/models/camp/ghost_shark.glb` (via `Shark.new()`).

## 0. Brief

| | |
|---|---|
| Goal | Jam vote. Streamers judge in the first 90 s: the intro must sell the setting and the cast; the ending must give chat a "wait, WHAT" moment. |
| Audience | Streamer + chat, mostly watching, often muted chat-side: every line is on screen as text (no VO). |
| Platform | Web (itch embed) + desktop, 16:9, base UI 1280x720, Compatibility renderer, PSX post filter on by default. |
| Length | Intro 60-80 s (skippable). Fire scene 15-40 s. Ending 90-110 s + epilogue card. |
| Hook | "Four people drive into the forest to finish a 1961 dig. The jaw in the camp is missing ten teeth." |
| Emotion arc | Intro: warm, curious, a sting of unease at the cliff. Fire scenes: cosy -> uneasy. Ending: silence -> dread -> awe/horror -> melancholy on black. |

Global rules for every staged moment:
- Control locked (new `GameState.Phase.CUTSCENE`, or RESTING for fire scenes as now), mouse stays captured.
- First-person viewmodels hidden (`player.viewmodel.visible = false` and the tool viewmodel): they are
  3D nodes in the world and would float in third-person shots.
- Cut on line changes (hard cut on the frame the new line starts, text starts typing 0.12 s later).
  Ease only into the first shot and out of the last one.
- Hold every shot at least 2.0 s (stream readability, compressed video smears faster cuts).
- One white flash in the whole game (ending bite), at most 0.6 alpha (photosensitivity, stream).
- No music in the project: silence and ambience do the work. No BPM grid; cut points = line changes.

---

## 1. Dialogue staging in camp (VN style)

### 1.1 Which moments get staged

| Moment | Staging | Lock | Today in code |
|---|---|---|---|
| Fire scene (rest, incl. last words, first-after-vanish, fail) | Full: ease in, shot per line, VN layer, ease out | yes (RESTING) | `camp_life._start_rest` -> `_play_lines` |
| Morning after a vanish | Short: empty-seat shot + narrator line, then the hint speaker | yes (CUTSCENE), ~6-8 s | `camp_life._morning` |
| Morning, nobody vanished | Not staged: VN-lite strip (current subtitle) | no | same |
| Jaw reaction (deposit) | Short beat: 1 shot, 1 line | yes, ~3-4 s, click advances | `camp_life.on_deposit` |
| Proximity barks, tool hints in passing | Not staged: VN-lite strip | no | `_tick_barks`, `_say` |
| Diaries / journal | unchanged | | |

Rule of thumb: staging only when the player chose to stop (fire, deposit) or the story beat matters (a
friend is gone). Never stage barks: locking control every 30 s kills the loop.

### 1.2 VN layer (`scripts/vn_layer.gd`, class `VNLayer`, CanvasLayer)

`layer = 9`: above PostFx (5) and the sanity overlay (6), below the HUD (10) so pause and prompts stay on
top. Coordinates for the 1280x720 base (same as hud.gd).

| Element | Spec |
|---|---|
| Letterbox | 2 black ColorRects, 64 px each (visible 1280x592, ~2.16:1). Slide in/out 0.4 s TRANS_SINE. |
| Text box | `paper_strip` StyleBoxTexture (same margins as hud subtitles). Rect x 150..1130, y 548..700 (overlaps the bottom bar). Caveat 32 px, colour INK. Max ~120 chars per page; longer lines split at the last `. ! ? ...` before 120 into pages (each page = one advance). |
| Name plate | Riveted plate from the HUD theme, 30 px Caveat bold, speaker colour `FRIEND_COLORS[i].darkened(0.45)` on paper or the raw colour on the dark plate (pick what reads on the existing plate). Sits on the box's top edge: left speaker -> x 170, right speaker -> right edge at x 1110. |
| Portraits | Existing busts `assets/ui/portrait_<who>_<mood>.png`, shown at 320x320 (TextureRect, EXPAND_IGNORE_SIZE, KEEP_ASPECT, linear filter). Left slot: x 40, bottom edge at y 620, so the box covers the chest: reads as half-body. Right slot: x 920, `flip_h` so both face the centre (decide per portrait by eye, const `PORTRAIT_FACES_LEFT := {"dina": true, ...}`). Drawn BEFORE the text box (box on top). |
| Speaker | modulate white, scale 1.0 (pivot bottom-centre), on becoming speaker: scale 0.94 -> 1.0 and y -12 px -> 0 in 0.15 s TRANS_BACK EASE_OUT. |
| Listener | modulate `Color(0.42, 0.42, 0.48)`, scale 0.9, x pushed 24 px outward, 0.2 s tween. |
| Empty slot | alpha 0 (0.2 s). |
| Narrator line (speaker -1) | Both portraits fade to alpha 0, no name plate, text centred italic, INK at 0.75 (same as the narrator subtitle today). |
| Player line (if STORY_2 has "Я") | No portrait, name plate "Я" grey, both portraits as listeners. |
| Ghost speaker (ending) | Portrait modulate `Color(0, 0, 0, 0.92)` (pure silhouette), name plate in the friend colour, text colour INK_RED. |
| Typewriter | `RichTextLabel.visible_characters` += 42 chars/s; extra 0.22 s after `.!?` and 0.1 s after `,` (optional, cut if short on time). |
| Continue marker | small ink triangle bottom-right of the box, blinks 1 Hz when the page is fully shown. |
| Skip hint | on the bottom bar, right, 16 px, white 55%: `ЛКМ / Пробел - дальше · держать - пропустить`. Hold progress = the existing dig/hold bar or a ring under the hint. |

Slot rule (works for 1-3 speakers): a speaker keeps the slot they got. A new speaker takes the slot NOT
used by the previous speaker. First speaker of a fire scene goes to the side where he is on screen in the
WIDE shot (screen x of his head < 640 -> left). Intro uses fixed slots (see 2.5).

Input while the VN is open (read in `_unhandled_input`, phase is not PLAYING so the player ignores it):
- LMB / Space / E press: typing -> show the whole page; page shown -> next page/line.
- Fresh press held 0.8 s (SKIP_SCENE_HOLD, same rule as `_play_lines`: must be released first) -> skip
  the rest of the scene (fire, morning, jaw, ending -> jump to epilogue card; intro uses 1.0 s).
- Esc: intro = skip; elsewhere = pause as usual (VN waits; use `create_timer(t, false)` so timers stop
  while the tree is paused).
- Auto-advance ON: after a page is fully shown wait `clamp(1.2 + 0.035 * len, 2.0, 5.0)` s. Streamers
  talk over it; clickers go faster.

API (awaitable):
```
VNLayer.open(letterbox := true) / close()
VNLayer.say(who: int, text: String, mood: String = "") -> void   # await: returns on advance
VNLayer.skipped: bool                                            # set by the hold
signal line_started(index)                                      # Stage cuts on this
```
`who`: 0..2 friend, -1 narrator, -2 player, 10..12 = ghost of friend 0..2. Mood: same as today
(`camp_life._mood`, else `HUD._guess_mood`). While the VN is open, `hud.clear_subtitle()` and hide
`hud` prompt/hint/crosshair.

### 1.3 Stage director (`scripts/stage.gd`, class `Stage`, child of main)

Owns one `Camera3D` "DirectorCam". Builds shots from live transforms, cuts/eases, turns heads.

Ease in: copy `player.camera.global_transform` and `fov` to DirectorCam, make it current, tween
`t: 0 -> 1` over 1.0 s TRANS_SINE EASE_IN_OUT: `xf = from.interpolate_with(to, t)`, `fov = lerp`.
Letterbox in at the same time. Ease out: same tween from the current shot to the player camera transform
(0.8 s), then `player.camera.current = true`, bars out, viewmodels back, phase PLAYING.
Within a line: slow drift so the frame lives: camera moves 0.12 m along its local X over the line
(TRANS_SINE); lines over 90 chars also narrow FOV by 3 deg. POV shots: no drift.

#### Reference points
- `F` = `lobby.fire_position`.
- Friend i seated: `fwd_i = Basis(UP, f.seat_yaw) * Vector3.BACK` (points at the fire).
- Eye `E_i`: if the rig has a head bone, use its global position (check the bone name in the
  `_idle_sit.glb` skeleton with a print, do not guess; Meshy rigs usually have one). Fallback: sitting
  `f.global_position + UP * EYE_SIT[i]`, standing `f.global_position + UP * EYE_STAND[i]`, start values
  EYE_SIT = [1.17, 1.02, 1.12] above the model origin, EYE_STAND = [1.69, 1.51, 1.63] (heights 1.82 / 1.62
  / 1.75 x 0.93). Tune once with the `--stage` debug shots.
- Player: `P` = where `_start_rest` teleports him (by the stump), `Pe = player.camera.global_position`.
- `flat(v)` = v with y = 0, normalized.

#### Shot builders (all return Transform3D + fov)
| Shot | Camera position | Look at | FOV | Use |
|---|---|---|---|---|
| WIDE | `Pe + flat(P - F) * 1.6 + UP * 0.5` (behind the player's stump, high) | `F + UP * 0.7` | 60 | establishing, last beat before ease out |
| FIRE | `F + flat(P - F) * 1.1 + UP * 0.45` | `F + UP * 0.35` | 45 | narrator lines, scene with nobody left |
| CLOSE(i, L) | `E_i + fwd_i * 0.95 + flat(L - E_i) * 0.45` (in front of the speaker, on the fire side, turned toward the listener L) | `E_i - UP * 0.03` | 40 | speaker close-up, fire light from below |
| DIRTY(i, j) | `E_j + fwd_j * 0.6 + flat(E_i - E_j) * 0.2 + UP * 0.05` (just in front of listener j, his profile/shoulder at the frame edge) | `E_i` | 44 | dialogue between two friends |
| TWO(i, j) | `F - flat(M - F) * 1.3 + UP * 1.25`, `M = (E_i + E_j) / 2` (across the fire) | `M - UP * 0.1` | `clamp(angle(E_i, E_j seen from cam) + 18, 40, 70)` | first exchange of a pair, flames in the foreground |
| POV(i) | `Pe` | `E_i` | `clamp(rad_to_deg(2 * atan(0.9 / dist)), 14, 40)` (medium shot at any distance) | friend talks to the player; works from any player position |
| EMPTY(i) | as CLOSE(i, P) but from the stored seat transform | seat top + UP * 0.45 | 40 | morning after a vanish |
| JAW_TWO(g) | `jaw.origin + jb * Vector3(s * 4.2, 1.6, 3.4)`, `s` = side of greeter g (sign of `(jb.inverse() * (g.pos - jaw.origin)).x`) | midpoint of g's head and jaw centre `jaw.origin + UP * 0.9` | 50 | jaw reaction |

180-degree rule: in fire scenes every shot except WIDE stays on the fire side of the ring (inside the
circle of logs). The speakers sit on an arc facing the fire, so all lines of action lie on that arc and
the camera never crosses them. WIDE (outside, behind the player) is only used as the first and last shot.

Safety per shot (do it in the builder, cheap):
1. Keep camera y >= `lobby.ground_y(x, z) + 0.35`.
2. Keep camera >= 0.9 m (flat) from `F` (flames/particles): push along the tangent if closer.
3. Ray from camera to the subject eye (exclude the player RID). Hit -> mirror the side offset; still hit
   -> POV(i); still hit -> WIDE.

#### Turning heads (no new clips)
Sitting friends cannot turn (friend.gd `face()` only works standing). Add to friend.gd:
```
func lean_to(point: Vector3, max_deg: float, secs := 0.4) -> void
func reset_lean(secs := 0.4) -> void
```
Rotate the friend around his hips point `hips = seat_pos - fwd * hips_z` (stays on the log): target yaw =
`seat_yaw + clamp(angle_to(point), -max_deg, max_deg)`, new origin = `hips + Basis(UP, dyaw) * (seat_pos - hips)`.
Tween over `secs`. Speaker: max 25 deg toward the listener (or `Pe`). Listeners: max 18 deg toward the
speaker, 0.15 s later than the speaker (reaction delay). End of scene: `reset_lean` on all. Standing
friends: existing `face(point)`.
Optional (only if time): `LookAtModifier3D` on the head bone toward the speaker for the extra 20 deg.

#### Shot choice per line (deterministic, no repeats of the same framing 3 times in a row)
```
line 0:  scene has >= 3 lines -> WIDE (speaker 0 speaks over the establishing shot)
         else -> speaker's shot (rules below)
speaker -1 (narrator)                      -> FIRE
same speaker as the previous line          -> keep the shot if it was CLOSE/POV, else CLOSE
addressee = next different speaker in the scene, or the player if none
addressee is the player                    -> alternate POV(s) / CLOSE(s, Pe)
addressee friend j, first time pair (s, j) -> TWO(s, j)
addressee friend j, later                  -> alternate DIRTY(s, j) / CLOSE(s, E_j)
last-words scene (kind "last")             -> every line of the doomed friend on CLOSE with a slow push-in
                                              (cam moves 0.25 m toward E_i over the line); hold +1.0 s after his last line
after the final line                       -> cut to WIDE, hold 0.8 s, ease out 0.8 s
```
Robust for any set: 0 friends present -> one FIRE shot with the ambient narrator line, no portraits.
1 friend -> his lines alternate POV/CLOSE, WIDE first and last. 2-3 friends -> full rules. A line whose
speaker is gone (should not happen, `_rest_scene` filters it) -> treat as narrator.

### 1.4 Shot tables

Fire scene (example, 3 present, 4 lines A-B-A-C; times are typical, real timing = typing + auto/clicks):

| id | dur | camera | subject | motion | cut/ease | text |
|---|---|---|---|---|---|---|
| F0 | 0.3 | - | black veil (`rest_veil(1.0, 0.3)`) hides the teleport to the stump | - | fade | - |
| F1 | 1.0 | FP -> WIDE | fire, all present friends, empty stump in front | ease from the new FP view | ease 1.0 s + bars in | - |
| F2 | 3-5 | WIDE | A starts talking, leans 25 deg to B | drift 0.12 m | hold | line 1 (A) |
| F3 | 3-5 | TWO(B, A) | B answers, A and C lean to B | drift | cut | line 2 (B) |
| F4 | 3-5 | DIRTY(A, B) | A, B's shoulder at the edge | drift | cut | line 3 (A) |
| F5 | 3-5 | POV(C) or CLOSE(C, Pe) | C talks to the player | none / drift | cut | line 4 (C) |
| F6 | 0.8 | WIDE | everybody, leans reset | - | cut | - |
| F7 | 0.8 | WIDE -> FP | - | ease | ease 0.8 s + bars out | then message "Пора спать" |

Morning after a vanish:

| id | dur | camera | subject | motion | cut/ease | text |
|---|---|---|---|---|---|---|
| M1 | 1.0 | FP (tent door) -> EMPTY(v) | the vanished friend's log, nobody on it | ease | ease 1.0 s + bars | - |
| M2 | 3.5 | EMPTY(v) | empty log, smoke from the cold fire | push-in 0.2 m | hold | narrator `MORNING_GONE[v]` |
| M3 | 3-4 | POV(h) (from the tent door, long lens) | hint speaker h, seated (sit_now was called) | none | cut | hint line |
| M4 | 0.8 | -> FP | - | ease | ease + bars out | - |
If no hint line: skip M3. Diary notices (`DIARY_LEFT`) stay HUD messages after M4.

Jaw reaction (deposit, greeter present and a line exists):

| id | dur | camera | subject | motion | cut/ease | text |
|---|---|---|---|---|---|---|
| J1 | 0.6 | FP -> JAW_TWO(g) | jaw frame with the new tooth, greeter turning to the player (`face(Pe)`) | ease | ease 0.6 s + bars | - |
| J2 | 2.5-4 | JAW_TWO(g) | greeter | drift | hold | jaw line (portrait left/right by greeter side) |
| J3 | 0.6 | -> FP | - | ease | ease | - |
Stage only the first deposit of a trip (multiple E presses on one return would repeat it); later
deposits of the same trip use the VN-lite strip. 10th tooth: no jaw beat, the ending takes over.

### 1.5 Implementation notes (section 1)
- New: `scripts/vn_layer.gd`, `scripts/stage.gd`. Add `Phase.CUTSCENE` to game_state.gd; grep every
  `phase == GameState.Phase.PLAYING` / `!= PLAYING` check (player, sanity, hallucinations, camp_life
  `_process`, hud) - most already treat "not PLAYING" as locked, which is what we want.
- camp_life `_start_rest`: replace `hud.rest_veil(0.7, 0.4)` with a 0.3 s black veil for the teleport
  then `rest_veil(0.0, 0.3)`; replace `await _play_lines(lines)` with `await stage.play_scene(lines, _scene_kind)`.
  Keep `_play_lines` as fallback when `stage == null` (autotest headless: Stage must work without
  rendering, or the autotest calls `rest_now()` with a flag that uses `_play_lines`; keep AUTOTEST PASS).
- camp_life `_morning`: if `vanished` not empty -> `stage.play_morning(v, hint)`; else current code.
- camp_life `on_deposit`: if the greeter is present and this is the first deposit since `on_return` ->
  `stage.play_beat(greeter, line)`; else `_say` as now.
- `_say` (barks) keeps the HUD subtitle. Optional polish: enlarge `_sub_portrait` to 140x146.
- Leans: friend.gd `lean_to/reset_lean` as above; on scene end call `sit_now()` for all present (resets
  the transform exactly).
- `player.viewmodel` + tool viewmodel hidden on open, shown on close. Flashlight SpotLight off at night?
  Keep it as is (it's the player's light).
- Another session edits hud.gd/camp_life.gd (STATE.md): coordinate before touching them.
- Debug: `-- --stage[=N]` (N present friends 1..3): runs a fire scene with auto-advance 0.5 s and saves
  `assets/screens/stage_<shot>.png` at every cut. Check: eyes in the upper third, nobody clipped by the
  camera, flames not filling the frame.

---

## 2. INTRO (60-80 s, third person)

Fantasy: a Soviet expedition UAZ crawling along a forest track at golden hour, a cliff with a black cave
mouth waiting at the end. Friends talk inside (VN layer), we watch the car from outside.

### 2.1 Faking the drive (ground)

The camp is small; the outer ground reaches 90 m, the forest ring 80 m. Build ONE dirt track from the
east fence outward and film it from different angles; restart the car on it for every driving shot
(nobody notices with changing angles).

- Park point: move the camp UAZ to the end of the road, just inside the east fence:
  `uaz_park = Transform3D(Basis(UP, yaw_west), lobby._snap(fence_x1 - 4.5, zr))`, `zr` = the z of the
  current UAZ spot (`camp_life._build_props`, north part of the camp), clamped with `lobby.inside`.
  `camp_life` places the UAZ at `lobby.uaz_park` (one source of truth, before `_build_nav`).
- Road `Curve3D` in lobby (built in `build()` before `_build_forest`), world points from the gate outward
  (`G = (fence_x1, zr)`): `G + (-4.5,0)` (park), `G`, `G + (8, 0)`, `G + (22, 5)`, `G + (40, -4)`,
  `G + (58, 3)`, `G + (78, -2)` (x east, z offsets), y = `_outer_y` (inside: `ground_y`). Gentle S curve =
  different backgrounds per shot. Length ~85 m.
- Road mesh: ribbon sampled every 1.5 m, width 3.4 m, 5 vertices across (edge, rut, centre, rut, edge),
  each vertex at `_outer_y + 0.04` (follows the terrain), vertex colours: edges/centre `#6B5A3E`, ruts
  `#4A3B28`, StandardMaterial3D vertex_color_use_as_albedo, roughness 1. No collision needed (car is tweened).
- Forest: skip trees within 4.0 m (2D) of the road polyline in `_build_forest`; grass: skip within 1.9 m.
- Fence gate: in `_build_fence` east edge, drop posts with `|p.z - zr| < 2.2` and do not draw the tape
  span / its collision box across the gap. Invisible boundary walls stay (the car is not physics).
- Car motion (`scripts/intro.gd`): `IntroCar` (Node3D on the curve) -> `Body` (bob/pitch/roll) -> copy of
  the camp UAZ model (same fit/scale; `duplicate()` the camp UAZ node and free its StaticBody children).
  Per frame: `s += v * dt` (v = 7 m/s), `p = curve.sample_baked(s)`, yaw from `sample_baked(s + 1.0) - p`,
  pitch from heights at `s +- 1.2` (wheelbase), `Body.position.y = 0.025 * sin(t*11) + 0.015 * sin(t*17.3)`,
  `Body.rotation.z = deg_to_rad(0.8) * sin(t * 7.1)`. Arrival: last 6 m eased out over 1.8 s
  (TRANS_QUAD EASE_OUT), then nose dip: Body pitch +2 deg and back in 0.45 s (TRANS_BACK).
- Dust: 2 `CPUParticles3D` (web-safe) at rear wheels, car-local `(+-0.75, 0.25, -1.6)`, local_coords off,
  amount 40, lifetime 2.5, quad billboard, colour `(0.72, 0.62, 0.45, 0.5)` -> alpha 0, scale 0.6 -> 2.5
  (curve), velocity 1-2 m/s back + up, gravity -0.3. `emitting` follows speed (> 1 m/s). After the stop,
  the last cloud drifts over the car (keep emitting 0.6 s after v = 0).
- Wheels do not spin: never frame them close from the side; dust and low front angles hide it.
- Golden hour: add `TimeOfDay.apply_golden(env, light)`: sun 14 deg elevation, from the WEST (behind the
  cliff: the car drives into the sun, the cliff is a silhouette in the establishing shot), colour
  `(1.0, 0.70, 0.42)`, energy 1.25, ambient warm `(0.55, 0.45, 0.38)` x0.6, fog warm `(0.85, 0.62, 0.42)`,
  depth fog tuned so the ground edge at 90 m is gone (check in `--intro` shots). Check that sky.gdshader
  draws the sun from the light direction (it aims relative to the spawn view today). Restore with
  `main._set_env(false)` while the screen is black at the end.
- Camp during the intro: friends `visible = false` (they are in the car), camp UAZ hidden, player parked
  at spawn with Phase.CUTSCENE, forest ambience on.

### 2.2 Shot list (nominal 74 s)

Line slots assume 16 lines; mapping rule below.

| id | dur | camera | subject | motion | cut/ease | text (lines) | sound |
|---|---|---|---|---|---|---|---|
| I0 | 3.0 | - | black | - | fade in text | caption `Мангышлак. Август 1987` (or STORY_2's), typed, paper colour, centred | forest_loop fades in from -40 dB, engine far |
| I1 | 6.0 | aerial: 12 m above the road start + 10 m east, pitch -15, FOV 55 | treetops, the road, the cliff silhouetted in the low sun at frame top; car enters bottom of frame | push forward 2 m/s, tilt down 3 deg | fade from black 1.0 s, bars already in | - | forest full |
| I2 | 5.0 | ground: 0.4 m high, 3 m off the road edge at s = 30 m, FOV 50 | car approaches head-on 3/4, passes, dust over the lens | pan follows the car (look_at each frame, smoothed) | cut when the car passes the lens | - | engine swells (if any) |
| I3 | 10-13 | side tracking: car-local `(2.2, 1.55, 0.3)`, looking at the cab window, FOV 45 | door + window, trees streaming behind | parented to Body (inherits bob) | cut | I-L1..L3, portraits on | engine low, forest |
| I4 | 10-13 | in-cab POV: car-local `(0.4, 1.65, 0.2)` looking forward, FOV 62 | hood, road ahead, low sun flare | parented to Body | cut | I-L4..L6 | same |
| I5 | 9-12 | chase 3/4 rear: 7 m behind, 2.5 m up, 2 m to the side, FOV 50 | car, the cliff appears through the trees ahead | position lerp 3/s toward the target (lag feel) | cut | I-L7..L9 | |
| I6 | 9-12 | drone: 18 m up, 6 m behind, looking down 60 deg, FOV 45 | car on the S curve, long shadow, dust trail | orbit 20 deg around the car over the shot | cut | I-L10..L12 | |
| I7 | 7.0 | establishing, static: inside the gate, 1.2 m high, 2 m left of the road, looking WEST over the camp, FOV 55 | cliff + cave mouth + jaw frame + tents; car enters from behind-left in the foreground, drives through, slows, stops at `uaz_park` | static (tiny pan to keep the car in the left third) | cut | I-L13..L14 (first look at the place) | engine idles down |
| I8 | 5.0 | medium: 4 m off the stopped car's right side, 1.5 m high, FOV 45 | stopped car, dust settling, cliff behind | none | cut | I-L15..L16 | engine off, 0.6 s silence, then birds/forest |
| I9 | 2.0 | black | swap (2.4) | - | fade to black 0.8 s, fade in 1.0 s to FP | - | forest |

In-cab POV (I4) trick: the camera sits inside the UAZ mesh; back faces are culled so roof/windscreen
vanish and only the hood (front-facing, below eye level) stays. Needs the UAZ materials single-sided: if
the glb material is double-sided, set `cull_mode = CULL_BACK` on a duplicate for the intro copy. If the
inside looks broken, fallback: camera on the hood front edge `(0, 1.35, 1.9)` looking forward, hood not
visible.

Line mapping for N intro lines (12-18): I7 gets the first line that talks about the place/cliff (writer
marks it; else 2 lines), I8 gets the last 1-2 lines, the rest split evenly over I3, I4, I5, I6 (earlier
shots take the remainder). A driving shot whose lines run longer than its road segment cuts to the next
shot at the segment end; the current line just continues over the cut.

Road segment per driving shot: the car restarts at `s0 = max(0, L_drive - v * shot_max - 10)` measured
from the far end, so it never reaches the gate before I7. I7 starts the car 25 m before the gate.

### 2.3 Dialogue in the intro
- VN layer, fixed slots: left = Gena (driver) / Dina (back seat), right = Professor (front passenger).
  The slot rule from 1.2 still applies if two left-slot speakers alternate.
- Auto-advance ON (2.0-5.0 s per page). Shots follow lines (`line_started` signal), with min shot time
  2.0 s and max = the shot's road segment.
- Moods: from STORY_2 if tagged, else `_guess_mood`.

### 2.4 Arrival and hand-off (I9, during black)
1. `intro_car.queue_free()`, show the camp UAZ at `uaz_park`.
2. Friends `visible = true`, `stand_at` around the car (car-local, model faces +Z; verify the UAZ
   front axis in the `--intro` shot): Gena `(-1.4, 0, 1.0)` at the hood, clip `arms_crossed`; Professor
   `(1.4, 0, 0.4)` facing the jaw; Dina `(1.3, 0, -1.2)` facing the camp. Snap with `lobby._snap`.
3. Player `teleport_to(car * Vector3(1.6, 0, -1.8), yaw facing the jaw)`.
4. `main._set_env(false)` (normal day) or keep golden until the first cave entry (open decision).
5. Fade in, bars out, viewmodels on, Phase.PLAYING. After 1.5 s: Professor `go_activity(..., "prof_jaw")`,
   after 2.5 s Dina to the table, Gena stays 6-10 s then normal wander (`f.stay`).

### 2.5 Skip
Hold Space / LMB / E 1.0 s (ring next to the hint) or press Esc: fade to black 0.4 s -> run 2.4 -> fade in.
Must leave exactly the same state as the full intro.

### 2.6 Sound
- Ambience: forest_loop (exists). Engine: OPEN DECISION: (a) none, (b) a CC0 freesound UAZ/old-car
  drive + idle + door, processed like the other sounds (user downloads, credits in JAM.md),
  (c) procedural rumble (user disliked synth sounds before; not recommended). Staging works without it;
  with (b) the engine-off moment in I8 (silence then birds) is the best audio beat of the intro.
- No music.

### 2.7 Implementation notes (section 2)
- `scripts/intro.gd` (class `Intro`, child of main): builds IntroCar, runs the shot list with awaits,
  uses Stage's DirectorCam + VNLayer. ~250 lines.
- Hook: main `hud.start_pressed` -> `_start_game()`: if `not GameState.intro_seen` and no debug arg
  (`--autotest`, `--shark`, shots modes) -> `await intro.play()`; set `intro_seen = true` (session only,
  `_restart` skips it: `skip_menu` path never plays it). Then Phase.PLAYING.
- lobby.gd: `road_curve`, `_build_road()`, `uaz_park`, forest/grass road avoidance, fence gate.
- Build order: road before forest/grass/fence; camp_life places the UAZ from `uaz_park` before `_build_nav`.
- Edge: web load time unchanged (ribbon ~60 quads). Lights: none added.
- Debug: `-- --intro` saves `assets/screens/intro_I1..I8.png` (first frame + middle of each shot) and
  `intro_edge.png` (I1/I6 looking for the ground edge).

---

## 3. ENDING (90-110 s + epilogue card)

Trigger: the 10th tooth at the jaw (night, fog thick). `GameState.game_won` -> `main._play_ending` ->
`await ending.play()` -> Phase.WON (existing screen) after the epilogue card.

Lines `E-L*` come from STORY_2 (writer's twist). The staging below is built so the twist lands at E6
(reveal) and E10 (final image). Two variants of the final image depending on the twist:
- Variant A "the jaw takes you" (default): the player is the next tooth/name; final image = empty camp
  in the morning, a fifth helmet on the player's stump.
- Variant B "the friends were the price": final image = the friends' silhouettes at the fire in daylight
  fog, then gone. Pick after reading STORY_2.

### 3.1 Shot list (nominal 100 s)

| id | dur | camera | subject | motion | cut/ease | text | sound |
|---|---|---|---|---|---|---|---|
| E1 | 4.0 | FP -> JAW_MED: `focus + fwd*4.2 + UP*0.4`, FOV 50 (`focus` = jaw centre as in `_play_ending`) | the 10th tooth clicks in, full set of 24 | ease 1.2 s, then hold | ease + bars in | - | tooth chime, then crickets STOP on the same frame (hard cut of night_loop) |
| E2 | 6.0 | REVERSE: behind the jaw frame, `focus - fwd*2.2 + UP*1.0`, looking at the camp through the open mouth, FOV 55 | the camp at night in fog, the fire, the player's flashlight beam pointing at us (proxy SpotLight at the stand point); present friends stand up at the fire and turn to the jaw | none | cut | E-L1..L2 (a present friend, else narrator) | silence, heartbeat starts low (sanity/heartbeat.ogg pitch 0.6, -24 dB) |
| E3 | 6.0 | HIGH WIDE: 12 m up over the camp edge, looking at the jaw, FOV 50 | lamps die one by one from the camp edge toward the jaw (0.5 s apart, 2 flickers each), fire falls to embers | slow tilt down 4 deg | cut | - | each lamp: a soft thud (cave_step at pitch 0.5, -12 dB) |
| E4 | 8.0 | JAW_PUSH: existing dolly `focus+fwd*7 -> focus+fwd*3.4` | red glow grows inside the mouth (existing OmniLight, 0 -> 4 in 6 s), teeth catch the light | dolly (TRANS_SINE) | cut | E-L3..L4 | heartbeat pitch 0.6 -> 0.8 |
| E5 | 10.0 | POV turn: from the stand point `focus + fwd*2.6 + UP*1.6` (NOT the real player position) looking at the jaw, then pan 150 deg to the camp over 3 s (TRANS_SINE) and hold | in the fog: 3 black silhouettes of the friends at their seats/fence line, helmet lamps in their colours; deeper in the tree line 14 tiny lamps (1961) in a row | pan, then hold | cut, pan inside the shot | E-L5..L7 (ghost speakers: black portraits, red text) | heartbeat stops. silence. faint shark_breath at -30 dB |
| E6 | 3 x 2.5 | CLOSE on each silhouette (CLOSE builder with the ghost's position, FOV 32, from the camp side) | one silhouette per cut; its helmet lamp goes out at the end of its line | none | cut per line | E-L8..L10 (twist reveal) | each lamp out = silence gap 0.3 s |
| E7 | 9.0 | WIDE LOW from the stand point: `focus + fwd*9 + UP*0.6`, looking up at the frame, FOV 55 | ghost shark rises out of the fog behind the frame, nose up, then levels so the frame's mouth sits in its open mouth (shark jaw shader 0.6) | static, slight push 0.5 m | cut | E-L11 | shark_breath inhale (1.4 s into the file), rising to 0 dB |
| E8 | 2.5 | JAW_CLOSE: existing `cam_to` (`focus + fwd*3.4`), FOV 60 | the shark lunges 3 m at the lens and closes its jaw (0.6 -> 0 in 0.25 s) | camera shake 0.08 m for 0.3 s | cut | - | shark_attack.ogg on the lunge start |
| E9 | 2.5 | black | - | - | HARD cut to black on the jaw close (+ one 0.5-alpha white frame, 0.15 s) | - | `_boom` on the cut, then total silence 2 s |
| E10 | 9.0 | FINAL: static wide from the cave mouth over the camp (`lobby.return_pos + UP*1.5`, looking at the fire), FOV 50 | grey morning fog (TimeOfDay day, dread 1), cold fire, empty logs, the jaw complete. Variant A: a white helmet on the player's stump. Variant B: the three silhouettes at the fire, fade out over 3 s | 4% push-in over the shot | fade from black 2.0 s | narrator E-L12 (final line), typed | faint forest_loop at -22 dB (no crickets, no birds), one distant radio crackle if the writer wants |
| E11 | 2.0 | - | fade to black | - | fade 2.0 s | - | ambience out |
| E12 | 15-25 | epilogue card on black | archive text from STORY_2 (2-3 paragraphs), Caveat 34 px, paper colour, typed page by page; then the logo (assets/ui logo) 3 s | - | click advances, auto 6 s per page | epilogue | silence |
| -> | | Phase.WON (existing win screen) | | | | | |

Present-friend handling (deposits 8-9-10 in one trip leave 1-2 friends not yet vanished):
- E2: present friends are real models: `stand_at` their `seat_walk_points` facing the jaw, clip `Idle`
  (or `arms_crossed`).
- They disappear on the E4 -> E5 cut (camera looks at the jaw during E4): `f.vanish()`. No helmet, no
  cave regen (do NOT call `_apply_vanishes`: it rebuilds the cave = hitch).
- E5/E6 always show all 3 silhouettes, whatever the count was.
- 0 friends present in E2: E-L1..L2 become narrator lines, E2 still shows the empty fire.

### 3.2 Implementation notes (section 3)
- `scripts/ending.gd` (class `Ending`, child of main). `main._play_ending` becomes
  `await ending.play(); GameState.set_phase(GameState.Phase.WON)`. Reuse from today's `_play_ending`:
  `focus`/`fwd`/`right` math, the red glow OmniLight, the `Shark.new()` EndingShark, `_boom`, `hud.flash()`
  (lower to 0.5 alpha or add `flash(alpha)`), `hud.fade_to_black`.
- Silhouettes: factor the model+black-material code out of `hallucinations._spawn_friend_ghost` into a
  static helper (`Hallucinations.make_silhouette(idx) -> Node3D`) and use it here. Helmet lamp: emissive
  sphere 0.06 m (lantern_glow material tinted with `FRIEND_COLORS[i]`) instead of an OmniLight (web).
  Positions: each friend's seat transform (`seat_pos`, `seat_yaw` rotated to face the stand point), height
  as GHOST_HEIGHT.
- 1961 lamps: 14 emissive spheres 0.05 m in a loose row 14-18 m beyond the fire toward the tree line,
  y 1.6, alpha flicker. No lights.
- Fog: override env fog for the ending to a fixed readable value (silhouettes must read at 10-14 m):
  density ~0.035, colour dark grey-red. Restore not needed (scene ends). Check emissive lamps through fog
  in the `--ending` shots; if they drown, bring the 1961 row closer (10-12 m).
- Lamps dying: lobby has `_lamps: Array[OmniLight3D]` and `_fire_light`. Add `Lobby.kill_lamps(order_from:
  Vector3, step: float)` (sort by distance from the camp edge, tween energy to 0 with 2 flickers) and
  `Lobby.fire_mult` used in `_process` (fire energy is overwritten every frame today).
- Ambience: `Ambience.stop_all(fade := 0.0)` for the hard cricket cut; heartbeat via the sanity sound.
- Shark in E7: holder scale 1.4, start `focus - fwd*3.0 - UP*3.0` nose up (pitch -60 deg), tween to
  `focus - fwd*1.2 + UP*0.6` level, facing +fwd, over 7 s TRANS_SINE; jaw param via the existing
  `shark._animate` path or set the shader param directly (`jaw` 0.6). E8 lunge: `+fwd*3.0` in 0.4 s
  TRANS_QUAD EASE_IN, jaw 0.6 -> 0 in the last 0.25 s.
- Player beam proxy in E2/E3: a SpotLight3D at the stand point aimed at `focus` (the real player light
  may be off or elsewhere). Hide the real player viewmodel.
- Odd player positions: only E1's ease starts from the real camera; everything else uses jaw-relative
  points. `player.teleport_to(stand point)` on the E1 -> E2 cut (off screen), so the beam proxy and E5
  match where "you" stand.
- Skip: hold 0.8 s -> fade 0.4 s -> E12 card (the card itself can be clicked through). Pause works
  (`create_timer(t, false)`).
- Final image variant A helmet: reuse the helmet model used in the cave (white).
- Debug: `-- --ending[=N]` (N friends vanished, 10 teeth, night) plays the ending at once and saves
  `assets/screens/ending_E1..E10.png`.

---

## 4. Budget and order (target 4-6 h)

| # | Work | Est. | Priority |
|---|---|---|---|
| 1 | VNLayer (bars, portraits, plate, typewriter, input, skip) | 1.0 h | P1 |
| 2 | Stage: DirectorCam, ease in/out, shot builders + safety, lean_to, fire scene rules | 1.5 h | P1 |
| 3 | Ending E1-E12 | 1.5 h | P1 |
| 4 | Intro: road + gate + car + dust + golden light + I0-I9 | 1.5-2 h | P2 |
| 5 | Morning + jaw beats | 0.5 h | P3 |

If time runs out: intro cut to I0, I1, I3 (all lines on the side tracking + in-cab alternating), I7, I9
(~45 min); ending cut E3 (lamps) and E6 (one close-up instead of three).

## 5. Open decisions (need the user)
1. Setting: the camp is a pine forest, the journal says Mangyshlak (desert steppe). Intro shot list works
   for both; the caption and the forest drive assume "forest". OK?
2. Engine/door sounds for the intro: none / CC0 freesound files (user downloads) / procedural.
3. After the intro: normal midday, or keep golden hour until the first cave entry (nicer continuity)?
4. Ending final image variant A or B (depends on the writer's twist).
5. Portraits: existing busts at 320 px (free, slightly soft) or new half-body portraits via fal
   (paid; needs a price and the user's "yes" before generating; 12 images if all moods).

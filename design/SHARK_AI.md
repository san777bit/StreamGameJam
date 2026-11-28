> 2026-11-28: Phase B (hunter) cancelled, replaced by design/SANITY.md. The code stays in shark.gd but activate() is never called.

# SHARK_AI: graph stalker (replaces PATROL/CHASE/FLEE in scripts/shark.gd)

Goal: no wall clipping, flanks from behind, readable tells, fair. Only shark.gd (+2 lines in main.gd) changes.

## 1. Navigation graph (built once in Shark.setup)
- Nodes: 28 chamber centers (`cave.chambers[id].pos`) + every tunnel polyline point (`cave.tunnel_points(a,b)`), dedupe by position.
- Edges: consecutive points of a polyline; first/last point links to the chamber node. Weight = length.
- Loops exist (scandinavian-smelykh-atlantis-geologists-grozny-western, atlantis-friendship-long-crossroads-giant-geologists), so a flank route exists in the core. Dead ends (entrance, polar, tower, tower2, dorofeeva, dirty, pereslegina) have none: do not flank there, use AMBUSH_WAIT (see FLANK).
- Use AStar3D (built in). Shark moves along the returned path at constant Y = floor + HEIGHT 1.5, rotates toward next point with slerp (turn rate 120 deg/s). Never move_toward the player except in the LUNGE (rule below).
- Helpers: `nearest_node(pos)`, `path(from_pos, to_pos, penalty_fn)`. Penalty = temporarily set node weight_scale before get_point_path, reset after.
- Player's "front edges": nodes within 14 m of the player whose direction from the player is within 50 deg of the camera forward (flat) get weight_scale 6. Node nearest the player gets scale 1 (so the path can still end there).

## 2. Phase A: SILHOUETTE only (friends_vanished == 0, teeth 0..3)
Shark is `active=false` for AI, no catch, no breath loop. It is only a scare prop.
Spawn check every 1 s while in cave and playing and no silhouette alive:
- Cooldown: 75 s since last silhouette (first one not before 60 s in the cave). Max 4 per run before first vanish.
- Chance per check: base 0.03; x4 if `player.charge < 25` or light off; x2 if player.winded or sprinting; x0 if player is in a chamber with radius < 5 that has a dig in progress (do not stack with digging focus). Pick only if the roll passes.
- Place: pick tunnel polyline segment whose midpoint is 8-18 m ahead (angle to camera forward < 60 deg, path distance from the player, not through walls) and whose direction is roughly perpendicular (|dot| < 0.5) to the player-to-midpoint line. If none, skip (try next check).
- Motion: shark crosses along the segment at 5 m/s, spans max 10 m, is a 4.5 m body, ghost shader alpha fades in over 0.4 s and out over 0.4 s. Visible ~2-3 s. No sound except breath audible only for those 3 s (-10 dB, then stops) plus a very faint low swell 1 s before.
- Despawn immediately (fade 0.2 s) if the flashlight beam (angle < 20 deg, < 20 m, light on) lights it. Also despawn if player gets within 5 m. Cannot catch: collision/caught disabled.
- Moved onto the same Shark node: `visible` toggled, no AStar movement.

## 3. Phase B: hunter states (after first vanish; `activate()`)
Speed scale: `speed_mult = 1 + 0.15 * friends_vanished` (kept). Base speeds below are for mult 1.0.

| State | Behaviour | Speed |
|---|---|---|
| ROAM | Walk graph between random chambers (unlocked loops: pick chambers from routes[0..unlocked-1], prefer ones 25-60 m of path from the player). Breath audible. | 2.5 |
| STALK | Path to the node nearest the player but with front edges penalized (see section 1) and prefers staying out of the beam/FOV. Keeps path distance >= 8 m while player faces it. | 3.5 |
| FLANK | Same as STALK but targets a node 6-10 m BEHIND the player (opposite to camera forward, flat, snapped to nearest graph node) and penalizes the player's current tunnel edge (+x8) so a different route is taken. | 4.5 |
| LUNGE | Final charge, see section 5. | 7.5 |
| RETREAT | After light burst. Path away to a node >= 35 m path distance, then pause 3-5 s there (breathing faint). | 6.0 |

Transitions:
- ROAM -> STALK: player within 30 m of path, or heard noise: sprint/dig within 25 m, dynamo squeeze within 20 m (hear_noise), winded pant within 15 m. Else every 20-30 s roams toward the player area anyway (so it keeps coming).
- STALK -> FLANK: when the player is facing the shark's side (dot(forward, to_shark) > cos 60 deg, path distance < 18 m) or shark is seen in the beam, or on re-evaluation every 5 s. Shark moves out of view before FLANK path.
- STALK/FLANK -> LUNGE: shark path distance <= 10 m AND player not facing it (angle to shark > 100 deg, i.e. from the back/side) AND tell done (section 5). Max stalk time 25 s then force FLANK.
- any -> RETREAT: main._on_light_burst hit (replaces flee). Also in LUNGE if beam hits it: abort, RETREAT.
- RETREAT -> FLANK: after pause 3-5 s. Choose route via a different edge than it retreated by (retreat path edge penalty x10). Burst-cooldown stays 2 s (existing). After 2 bursts in 30 s: pause 8 s (give the player a breather).
- Lost player (path distance > 60 m for 15 s): back to ROAM.
- Attack cooldown: after RETREAT, no LUNGE for >= 5 s.

## 4. Flank path
1. Behind point B = player.pos - flat(camera forward) * 8 m. Snap to nearest graph node N (reject if > 6 m away or same node as the player's own; then use the next-nearest node).
2. Penalize: player's current tunnel edge x8, nodes inside the beam cone (< 25 deg, < 20 m) x6, nodes in the front hemisphere within 14 m x3.
3. get_point_path(shark, N). If the path passes within 5 m of the player in front: re-roll with x12 on that edge. If no alternative exists (dead end), AMBUSH_WAIT: shark holds at the nearest node >= 14 m from the player with the breath rising for 6 s, then lunges straight along the tunnel. In a dead end the player is always facing the shark anyway (that is the fair beam test).
4. Recompute every 1.5 s or when the player moves > 4 m from the target.

## 5. Final approach and tell (fair, readable)
- Tunnels (3 m wide): LUNGE only along the polyline: follow path points to player. Hit-by-burst possible while it charges.
- Chambers (radius 4-7 m): last 6 m may go direct line if the ray shark -> player has no wall (use PhysicsRayQuery on the collision layer of cave collision; mask walls only).
- Tell (mandatory before LUNGE, 1.2 s total): shark stops at ~10 m, breath cuts to near silence for 0.4 s (silence = fear), then a loud inhale swell (+6 dB) and pitch +15% for 0.8 s, then LUNGE. Optional: ghost shader eye glow flare.
- Player gets a chance at the 10 m mark: flee (sprint 5.5 m/s? check player constants), turn and burst, or hide. LUNGE 7.5 m/s x mult covers 10 m in ~1.3 s: too fast to outrun, so the answer is the light burst or turning around.
- Burst must be reliable: LIGHT_SCARE_RANGE 15 m already is enough; add a 0.3 s grace after turning into the beam (use current angle < 30 deg so it works when the player spins). Keep main logic, only call `shark.scare()` instead of `flee`.
- Catch dist 1.2 m (kept) only checked in LUNGE and STALK/FLANK, not RETREAT or ROAM.

## 6. Audio and readability
- Breath: keep BREATH_* constants, 3D positioned. In FLANK, volume at 12 m is +3 dB louder so the player hears it come around. In ROAM -4 dB.
- Sting only on STALK -> FLANK first time and LUNGE start.
- Positive feedback after RETREAT: message "Она отступила. Слушай." (existing hint style).

## 7. Tuning knobs (consts at top of shark.gd)
SIL_COOLDOWN 75, SIL_BASE_CHANCE 0.03, SIL_LOWLIGHT x4, STALK_MIN_DIST 8, FLANK_BEHIND 8, FRONT_PENALTY 6, LUNGE_TRIGGER_DIST 10, TELL_TIME 1.2, SPEEDS (2.5/3.5/4.5/7.5/6.0), RETREAT_PAUSE 3-5, FLANK_REPLAN 1.5, ATTACK_COOLDOWN 5.

## 8. Implementer must not miss
- Remove the old straight-line `_move_toward(target)` for CHASE/FLEE: everything walks the AStar path.
- Reset: `reset()` clears state, hides shark, respawns at a ROAM node far (>40 m) from the player; AI off while `GameState.phase != PLAYING`.
- Phase A uses the same node but never calls caught_player.emit.
- Test: headless autotest that builds the graph, asserts all 28 chambers connected and path lengths finite; place shark behind a wall in the editor and verify path distance > straight distance.
- Expected: first fail after ~2 stalks for an average player; a good player survives with 2-3 bursts.

# Megadig models (res://assets/models/*.glb)

All glb: glTF binary, +Y up, meters, flat shading, one embedded 8-bit baked albedo atlas per file (256 px small props, 512 px big ones, grass 64 px), Principled BSDF with Image Texture, roughness constant. No cameras or lights. Origin = bottom center unless noted. "Front" = the +Z side in Godot (Blender -Y). Baked source PNGs are in `_baked/` (has .gdignore, not imported). Generator scripts: `scripts/blender/` (`s01_teeth.py` ... `s08_cave.py`, libs `claude_lib.py`, `claude_props.py`).

Size is W x H x D in meters (Godot X x Y x Z). Tris are triangles.

| file | what | size W x H x D | origin | facing | tris | special nodes / materials |
|---|---|---|---|---|---|---|
| tooth_a.glb | fossil megalodon tooth, brown enamel, tan root, bourlette band | 0.84 x 1.00 x 0.22 | root bottom center | tip +Y, flat face +Z | 214 | - |
| tooth_b.glb | narrower, slightly curved, blue-grey enamel | 0.74 x 1.00 x 0.22 | root bottom center | tip +Y, flat face +Z | 214 | - |
| tooth_c.glb | broader, chipped tip, almost black enamel | 0.94 x 1.00 x 0.22 | root bottom center | tip +Y, flat face +Z | 214 | - |
| tooth_d.glb | taller root, sandy enamel, painted crack | 0.81 x 1.00 x 0.22 | root bottom center | tip +Y, flat face +Z | 214 | - |
| jaw_frame.glb | lower + upper jaw (from Plane.001/.002), wooden frame with side struts and base | 2.20 x 1.59 x 0.80 | bottom center | mouth opening faces +Z | 540 | Socket_00..Socket_23 (empties, extras `size`) |
| cot_a.glb | camp cot with the user's sleeping bag (sleepplace) | 2.00 x 0.44 x 0.74 | bottom center | long axis X, pillow end +X | 212 | - |
| cot_b.glb | cot, red blanket + pillow | 2.00 x 0.57 x 0.74 | bottom center | long axis X | 232 | - |
| cot_c.glb | cot, green bag, crumpled orange blanket + small pack at the foot (-X) | 2.00 x 0.90 x 0.74 | bottom center | long axis X | 296 | - |
| camp_table.glb | folding camp table, X-legs | 0.80 x 0.73 x 0.60 | bottom center | symmetric | 132 | tabletop at y=0.70 |
| camp_chair.glb | folding canvas chair with arms | 0.48 x 0.88 x 0.49 | bottom center | sits facing +Z (back at -Z) | 156 | - |
| book.glb | open field notebook + pencil | 0.30 x 0.04 x 0.22 | bottom center | flat on the table | 88 | - |
| hanging_lantern.glb | user's lamp scaled to 0.35 m + hook and 2 chain links | 0.15 x 0.49 x 0.15 | TOP hook point (hangs down to y=-0.49) | symmetric | 514 | material `lantern_glow` (emissive), LightPoint at the flame |
| tent.glb | camp.004 re-shaped: hollow single shell (0.06 m thick), no floor, door 1.4 x 2.0 m in front wall | 4.20 x 2.61 x 5.40 | bottom center | door on +Z | 404 | - |
| tent_furnished.glb | tent + cot_a (right wall, +X), table + 2 chairs + book (left, -X), hanging lantern at ceiling above table | 4.20 x 2.61 x 5.40 | tent bottom center | door on +Z | 1662 | nodes `tent`, `cot_a`, `camp_table`, `camp_chair_1/2`, `book`, `hanging_lantern`; material `lantern_glow`; LightPoint at lantern flame (-1.3, 1.95, -1.0) |
| crate_lantern_a.glb | plank crate 0.7 m with metal corners and stencil ring, lamp 0.4 m on top | 0.73 x 1.10 x 0.73 | crate bottom center | stencil on +Z | 742 | `lantern_glow`, LightPoint (0, 0.88, 0) |
| crate_lantern_b.glb | two stacked crates (0.8 and 0.55 rotated 28 deg), rope coil on the ground, lamp on top | 1.28 x 1.75 x 1.18 | big crate bottom center | stencil on +Z | 1318 | `lantern_glow`, LightPoint (0.03, 1.53, 0) |
| crate_lantern_c.glb | crate + barrel (-X side is crate, +X barrel), lamp on the crate | 1.36 x 1.10 x 0.75 | crate bottom center | stencil on +Z | 910 | `lantern_glow`, LightPoint (0, 0.88, 0) |
| pine_a.glb | stacked-cone spruce, 5 tiers, green | 5.68 x 11.0 x 5.39 | trunk bottom center | - | 140 | - |
| pine_b.glb | tall thin spruce, 7 tiers, teal | 3.75 x 12.8 x 3.60 | trunk bottom center | - | 146 | - |
| pine_c.glb | short broad spruce, 3 tiers, olive green, slight lean | 6.52 x 6.6 x 6.21 | trunk bottom center | - | 101 | - |
| dead_tree.glb | bare trunk with 5 branches | 2.30 x 4.92 x 2.00 | trunk bottom center | - | 124 | - |
| bush.glb | cluster of 5 faceted blobs | 1.31 x 0.93 x 1.14 | bottom center | - | 100 | - |
| rock_a.glb | boulder + smaller companion, grey-brown | 3.35 x 1.58 x 2.11 | bottom, near center | - | 160 | - |
| rock_b.glb | flat wide boulder group (3 lumps) | 4.25 x 1.52 x 2.85 | bottom, near center | - | 240 | - |
| grass_tuft.glb | 5 crossed blades, olive green gradient | 0.22 x 0.35 x 0.13 | bottom center | double sided material | 15 | - |
| cave_mouth.glb | rocky cliff 16.8 x 9.7 m with 4 m deep tunnel ending in a black face, timber frame (2 posts, lintel, braces), hanging lantern, planks and rocks at base, blank sign board on a post | 16.8 x 9.7 x 8.3 (cliff depth 6.1 behind the opening plane, ~2.2 of props in front) | bottom center of the opening, on the cliff front plane, ground level | opening faces +Z | 1550 | `lantern_glow`, LightPoint (0, 3.29, 0.75), TeleportPoint (0, 1.7, -1.5), SignPoint (3.5, 1.72, 1.08) |

## Notes

- Socket_00..Socket_11: lower jaw left to right (X ascending), Socket_12..Socket_23: upper jaw left to right. Local +Y of each Socket node (glTF) is the tooth growth direction: up for the lower jaw, down for the upper, with a slight tilt toward the mouth center at the ends. Local +Z = jaw front (tooth flat face side). Scale 1. Extras (`size`, tooth height in meters) 0.12 at the ends to 0.193 in the middle (needs "Import Blender/glTF extras" which Godot reads as node meta `extras`).
- Teeth are all exactly 1.0 m tall: scale to `size` of the socket in Godot.
- Cave clear opening: 4.0 m wide x 4.6 m high arch; rectangular clear zone at least 3.5 m x 3.4 m (frame posts inner faces at x = +-1.77, lintel underside 3.62). The lantern hangs in front of the opening (y=-0.75 Blender, bottom at 3.13 m), above player height.
- Tent door: 1.4 m wide, 2.0 m high, walkable interior, no floor faces (use terrain/floor in Godot).
- `lantern_glow` material is already emissive (strength 2, warm); in Godot set emission as needed.
- Tooth and jaw colours are baked; nothing procedural survives in glb.

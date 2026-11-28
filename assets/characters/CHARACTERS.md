# Characters (Megadig)

Source: the user's face sheet `ref/faces_sheet.webp` (3 rows x 4 emotions: neutral, smile/angry, worried, scared).
Style of the sheet: woodcut / linocut comic, thick black jagged lines, earthy flat colors.
In 3D: low-poly, flat colors baked into one texture, no hands-on detail, readable silhouette on stream.

## Professor Marat Rahimov (61)
- Face: long, deep wrinkles, heavy brows, grey walrus mustache (no beard), round thin wire glasses.
- Hair: wild grey, sticking out to the sides.
- Body: tall, thin, slightly stooped.
- Clothes: mustard-ochre field coat with shoulder straps and big pockets, charcoal knit turtleneck, brown trousers, high brown boots.
- Silhouette key: glasses + wild hair + long coat.

## Dina Sagimbaeva (22)
- Face: sharp, determined, narrow eyes, frowning brows.
- Hair: black, messy shoulder-length bob.
- Body: short, sturdy.
- Clothes: olive-green field jacket with collar, rust-red neckerchief, dusty khaki trousers, worn boots, small backpack.
- Silhouette key: bob haircut + red scarf.

## Gennady "Gena" Pasechnik (28, radio operator)
- Face: square jaw, stubble, wide grin, crow's feet.
- Hair: tousled reddish-brown, spiky.
- Body: stocky, broad shoulders.
- Clothes: slate-blue jacket, open, blue-white striped telnyashka, big brown headphones around the neck, cargo trousers, boots.
- Silhouette key: headphones + stripes.

Hard hats (white / blue / yellow) are a separate prop, not baked into the body, so the hair stays as on the sheet.

## Full-body reference prompt (image-to-image, per character, with the face crop as reference)
```
Full body of the same character as the reference: same face, hair, glasses/scarf/headphones and clothes colors. A-pose, arms 45 degrees away from the body, legs slightly apart, standing straight, front view, whole body visible including feet. Stylized low-poly 3D game character, flat colors, simple chunky shapes, no thin parts. Plain light grey background, soft even studio light, no shadows on the background. <CHARACTER BODY + CLOTHES LINE FROM ABOVE>
```

## Meshy pipeline (per character)
1. image-to-image (gpt-image-2-5-flare) -> full-body A-pose reference. User approves.
2. image-to-3d, smart topology meshy-t2.5, target 6000 tris, texture meshy-n1 2k, pose a-pose.
3. rigging (height: professor 1.82, Dina 1.62, Gena 1.75). Walking clip comes bundled.
4. animate: Idle (action 0) + Chair Sit Idle (33 male / 32 female) in one task.
Output: `assets/characters/<name>/` rig GLB, walk GLB, idle+sit GLB, `_meta.json` sidecars.

## Done (2026-11-27), 105 credits total
References were made by text-to-image (the face sheet was not in the project), not image-to-image.
Per character in `<name>/`: `_static.glb` (no rig), `_rig.glb`, `_walk.glb` (clip `Armature|walking_man|baselayer`), `_idle_sit.glb` (clips `Idle`, `Chair_Sit_Idle_M`/`_F`). Faces: professor 6298, Dina 5689, Gena 5821 tris; one 2k texture each.

| name | image task | image-to-3d | rigging | animate |
|---|---|---|---|---|
| professor | 01a21d8c-7d0b-773e-a0cd-1fff4308d941 | 01a21d8e-8577-705f-9991-5dbb2009033c | 01a21d90-6a55-77e5-bd7a-13f8f1ad997b | 01a21d91-8f28-742f-9b42-c915bfa9e046 |
| dina | 01a21d8c-8d15-7219-851e-5c71e0cae06d | 01a21d8e-9a6a-75f4-b86a-fe1fbc529bb5 | 01a21d90-84a5-732b-9b5c-74e0bd520de6 | 01a21d91-d8b7-7453-b3cc-d8fe017ff0a9 |
| gena | 01a21d8c-a092-7708-84a4-b76dee2c8846 | 01a21d8e-b055-7387-a24c-cb632855be00 | 01a21d90-a1bf-721c-a3c3-6b6f1282373f | 01a21d92-2a14-710f-9e9a-ec7ca77bf716 |
Meshy keeps tasks 3 days; after that use the local GLBs.

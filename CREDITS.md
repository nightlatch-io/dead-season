# Credits and licenses

Third-party assets used by Dead Season. Everything here allows use in this game.

## 3D models and animation (CC0)
By Quaternius (quaternius.com), released under CC0 1.0 (public domain):
- Universal Base Characters, Modular Character Outfits (Fantasy): survivors and zombies (`assets/models/chars/`)
- Universal Animation Library 1 and 2 (`assets/models/anims/`)
- Stylized Nature MegaKit: trees, rocks, bushes, flowers, ferns, mushrooms, pebbles (`assets/models/nature/`)
- Fantasy Props MegaKit: crates, barrels, cabinets, clutter (`assets/models/props/`)
- Low Poly Cars: abandoned and wrecked cars, repainted (`assets/models/cars/`)
- Low Poly Farm Buildings: barn, silo, well, water tower, windmill, chicken coop (`assets/models/farm/`)
- Low Poly Modular Street: street lamps, road signs, traffic lights (`assets/models/street/`)
- Downtown City MegaKit: brick shop facades, windows, doors, cornices; textures downscaled to 1024 px (`assets/models/town/`)

## Textures (CC0)
From Poly Haven (polyhaven.com), CC0 1.0: ground, bark, plank, plaster, roof, stone,
metal, asphalt and snow sets in `assets/textures/` (see `tools/install_textures.sh` for the list).

From ambientCG (ambientcg.com), CC0 1.0, 1K JPG, fetched by `tools/ambientcg_fetch.sh`:
- Grass 004 (`assets/textures/grass004/`): homestead meadow grass.
- Ground 037 (`assets/textures/ground037/`): patchy turf mixed into the meadow.
- Ground 003 (`assets/textures/ground003/`): weedy bare ground between the grass.

## Photoscanned props (CC0)
From Poly Haven (polyhaven.com), CC0 1.0, glTF with 1K textures, fetched by
`tools/polyhaven_model_fetch.py` into `assets/models/ph/`: Barrel 03, Wooden Crate 02,
Tree Stump 01, Old Tyre, Wooden Bucket 01, Compost Bags, Metal Jerrycan,
Watering Can Metal 01 (homestead yard dressing).

## Music
In `assets/music/`, levelled and trimmed with ffmpeg (no other changes):
- "Darkness March" by Alexandr Zhelanov (opengameart.org/node/83150), CC BY 4.0. Title.
- "Despair and Triumph", "Lost Frontier", "Peaceful Desolation", "Ossuary 6 - Air",
  "Dark Times", "Long Note Four", "Night of Chaos" by Kevin MacLeod (incompetech.com),
  Licensed under Creative Commons: By Attribution 4.0 License
  (creativecommons.org/licenses/by/4.0/).
- "Sad Theme" by Tausdei (opengameart.org/node/138347), CC BY 3.0. Homestead guitar.
- "Etude 2 (Classical Guitar)" by professorlamp (opengameart.org/content/etude-2-classical-guitar), CC BY 3.0.
- "Melancholic Music" by migfus20 (opengameart.org/comment/101986), CC BY 4.0.
- "A Lonely and Mournful Tune" by some-weirdo (opengameart.org/content/a-lonely-and-mournful-tune), CC0.

## Sound effects (CC0)
Built by `tools/install_sfx.sh` into `assets/audio/`:
- RPG Sounds and Interface Sounds by Kenney (kenney.nl), CC0.
- The Free Firearm Sound Library (opengameart.org/content/the-free-firearm-sound-library), CC0.
- Zombies Sound Pack (opengameart.org/content/zombies-sound-pack), CC0.
- RPG Sound Pack (opengameart.org/content/rpg-sound-pack), CC0.
- The bell is synthesized by `tools/gen_audio.py`.

## Icons
Item and status icons in `assets/icons/` are from game-icons.net by Lorc, Delapouite,
Skoll, Sbed, Carl Olsen and Zeromancer, under CC BY 3.0
(creativecommons.org/licenses/by/3.0/). Recoloured and outlined by `tools/install_icons.py`.

## Interface art
Frames, bars, rings and plates in `assets/ui/` are original, drawn by `tools/gen_ui_art.py`; the action bar slots in `assets/ui/bar/` by `tools/gen_bar_art.py` (CC0).

- Controller button icons (Xbox-style layout): drawn for this game by tools/gen_pad_glyphs.py, CC0. No Microsoft artwork is used.

## Narration voice
Generated with Kokoro TTS: the Kokoro-82M model (Apache 2.0) run through kokoro-onnx
(MIT), voice `am_michael`. Lines live in `assets/voice/`, made by `tools/gen_voice.py`.
This is a generated voice, not a human actor.

## Fonts
The fonts in `assets/fonts/` are under the SIL Open Font License 1.1.

## Engine
Godot Engine 4.8 (MIT).

## Steam library artwork
`assets/steam/` is our own: renders of the game, graded and lettered by
`tools/gen_steam_art.py` with the title font (SIL OFL, see `assets/fonts/OFL.txt`). CC0.

## Quaternius: Zombie Apocalypse Kit (CC0)
Street props, vehicles and blood decals in `assets/models/zkit/`, by Quaternius (https://quaternius.com), public domain (CC0). Obtained via the GDevelop asset store mirror.

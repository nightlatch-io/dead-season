# Dead Season

Zombie homestead survival for Linux and Windows. Hold Ashby Hollow, survive the
seasons, and take back the town of Wrenfield one district at a time.

Built with Godot 4.8 (GDScript). Version 0.1.0, a playable vertical slice.

## Running it

- **Linux:** unzip `DeadSeason-linux-x86_64.zip`, then run `./DeadSeason.x86_64`.
- **Windows:** unzip `DeadSeason-windows-x86_64.zip`, then run `DeadSeason.exe`.
  The build is unsigned, so SmartScreen may ask you to confirm.
- **From source:** open this folder in Godot 4.8 and press F5. Export presets for
  both platforms are in `export_presets.cfg`.

## Updates

Installed games update themselves. A few seconds after launch the game checks
the latest GitHub release in the background; if there is something newer it
downloads it, checks its SHA-256 checksum and uses it from the next launch (the
title screen says "Update ready - restart to play it"). Most updates are small
patch files with only what changed. If the game is offline, GitHub is down or a
download is bad, it simply keeps running the version it has. Saves are never
touched. Start with `-- --no-update` to skip the check.

Two names: **production** is the working copy on the development laptop,
**live** is the public GitHub repo (github.com/nightlatch-io/dead-season, git
remote `live`) and its Releases, which players update from. To push production
to live (needs `gh` signed in):

```
tools/publish.sh
```

It runs the smoke test, bumps `version.json`, pushes, builds a patch (or a full
build when a patch can't carry the change), tests it and uploads the release.

## Playing through Steam (Big Picture, Steam Deck)

Add the game in Steam with **Games > Add a Non-Steam Game to My Library**, picking
`DeadSeason.x86_64` (Linux) or `DeadSeason.exe` (Windows). The first time you start it
from Steam, the game puts its own library artwork (cover, banner, hero image, logo,
icon) into Steam's `userdata/<you>/config/grid` folder; restart Steam to see it. You can
also do it from **Options > Gameplay > Add artwork to Steam**. It never replaces artwork
you set yourself (Shift+click to replace it; the old files are copied to
`grid/dead_season_backup`), and it never edits Steam's settings files.

To set it by hand instead: right-click the game in Steam, **Manage > Set custom artwork**
for the cover and hero, and pick the files from `assets/steam/` in the source
(capsule.png, hero.png, logo.png, wide.png, icon.png).

## Controls

The game works fully on an Xbox controller, including every menu, the
planning table, the lobby and the options screen. Prompts switch to pad glyphs
as soon as you touch the controller.

| Action | Keyboard / mouse | Xbox pad |
|---|---|---|
| Move | WASD / arrows | Left stick |
| Aim | Mouse / hold RMB | Right stick / LT |
| Attack | LMB | RT |
| Interact | E | A |
| Dodge | Space | B |
| Reload | R | X |
| Pack / inventory | Tab or I | Y |
| Switch weapon | 1 / 2, mouse wheel | LB / RB |
| Run | Hold Shift, or Caps Lock to toggle | Click left stick (toggle) |
| Skip / replay narration | N | Click right stick |
| Quick use (eat/drink/bandage) | Q | D-pad left |
| Lantern | F | D-pad right |
| Zoom | + / -, mouse wheel | D-pad up / down |
| Journal and map | J or M | View |
| Pause menu | Esc or P | Menu |
| Quicksave / quickload | F5 / F9 | (pause menu) |
| Menu tabs | Q / E | LB / RB |

Everything can be rebound under Options, Controls.

## How a season plays

- **Day:** set up to two survivors to the Expedition job at the planning
  table and they follow you out (co-op players bring their own survivor), then
  travel from the gate to scavenge Wrenfield's districts (Route 9 Outskirts, Mill Street Market, St. Brigid's Chapel). Loot
  containers, burn zombie nests to reclaim a district, and find survivors to
  recruit.
- **Dusk:** the homestead bell rings. Get everyone inside the palisade. Night
  outside the walls is lethal: the dead get faster, lurkers wake up, and the
  homestead gets raided.
- **Night:** defend the walls, or sleep and let your guards fight it out.
  Sleeping brings the dawn report with food, water, firewood, morale and damage.
- **Homestead:** the planning table holds buildings (farmhouse, palisade,
  watchtower, well, garden, smokehouse, woodshed, workshop, infirmary,
  bunkhouse), survivor jobs, defenses, crafting and an overview. Upgrades add
  beds, storage, defense and daily production.
- **Seasons:** autumn, winter, spring, summer (six days each by default). Fresh
  food spoils, so smoke and can it before the snow. Winter burns firewood,
  freezes the garden and slows everyone down.
- **Needs:** hunger, thirst, rest and warmth for every survivor.
- **Survivors:** each has their own speed, stamina, weapon skills (blade,
  blunt, heavy, firearm, bow) and a trait such as faster reloads, faster
  building, better searching or a garden hand.
- **Goal:** reclaim every district and Wrenfield is yours.

## Saving

- Pause menu: Save to five manual slots or a quicksave, and Load.
- Autosaves happen at dawn, when you enter a district and when you get home.
  The previous autosave is kept as a backup.
- Saves are plain JSON and identical on Linux and Windows, so you can copy a
  save between machines. Pause menu, Load, Open save folder shows the files.
  - Linux: `~/.local/share/godot/app_userdata/Dead Season/saves/`
  - Windows: `%APPDATA%\Godot\app_userdata\Dead Season\saves\`

## Co-op (LAN and online)

Title screen, New Game, tick "Open to co-op", or Join Co-op Game. A running
solo game can be opened from the pause menu too. LAN games show up on
their own. For online play, the host forwards UDP port 24600 (the game also
tries UPnP) and friends join by IP address. Linux and Windows players can play
together. The host's world and save are authoritative.

## Why 3D with a fixed isometric-style camera

You asked for top-down or isometric. I went with a 3D world seen from a fixed,
high, angled camera (about 46 degrees down, rotated 45 degrees), which reads as
isometric. A flat 2D top-down game would have given up most of what makes the
mood: real sun and moon shadows across the day, lantern light at night, fog,
rain, snow settling on roofs in winter, and the painterly post-process. It also
makes the graphics options meaningful: shadows, SSAO, SSIL, SSR, SDFGI,
volumetric fog, MSAA/FXAA/TAA, FSR upscaling, render scale and more.

## Built for the couch

- **Little text on screen.** The play screen shows a portrait, health and
  stamina, a minimap, one goal line at the top and your weapon. Hunger, thirst,
  tiredness and cold only appear when they run low.
- **Narration.** Story text, notes, new goals, area arrivals and menu
  descriptions are read aloud with subtitles. Click the right stick (N) to skip
  a line, or to hear the last one again. Lines are recorded with Piper TTS, a
  generated voice (`tools/gen_voice.py`); anything unrecorded falls back to the
  system voice, which can be turned off under Options, Audio.
- **Characters.** Four starting survivors; Sam Carter is the balanced pick.
  Six more can be rescued around Wrenfield.

## Art, sound and what is still placeholder

- **Art:** CC0 models and animation by Quaternius (characters, zombies, trees,
  rocks, props) and CC0 photo textures from Poly Haven, with a muted ink-and-
  paint post filter. Houses and the palisade are still assembled in code from
  textured shapes. Full list and licenses: [CREDITS.md](CREDITS.md).
- **Music and sound:** synthesized by `tools/gen_audio.py` as placeholders.
  Any mod can override any track or sound by file name.
- **Fonts:** Cinzel, Cinzel Decorative and EB Garamond, under the SIL Open Font
  License (see `assets/fonts/OFL.txt`).
- **Content:** four districts, seven quests, ten survivors and five zombie
  types.

## Developer tools and mods

See [MODDING.md](MODDING.md). In short: all content is JSON in `data/`, mods
drop into a `mods` folder without rebuilding, and in-game there is a console
(` or F1), a content browser (F2) and an area editor (F3).

## Testing

`godot --headless --path . -- --dev-test` runs the smoke test: a full day loop
including building, a night raid, combat, travel, looting, a rescue, burning a
nest, save and load, a winter tick and mod loading. It currently passes with 0
failures, on the editor build and on the exported Linux build.

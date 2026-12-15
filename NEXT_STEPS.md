# Couch-play overhaul: progress (paused 2026-12-15)

Run: `godot --path .` (Godot 4.8 at ~/.local/bin/godot). Test: `godot --headless --path . -- --dev-test` (passes).
After adding a `class_name` script run `godot --headless --path . --import` first.

## Done
- Loot card readable; softer menu sounds; controller-friendly option selectors (graphics quality etc.).
- L3 / Caps Lock toggles running (Shift still holds).
- Animated CC0 characters and zombies (Quaternius) with ragdoll deaths; survivor looks and skin tones in data/survivors.json.
- Photo textures (Poly Haven) on ground, roads, buildings via the painted/ground shaders; Quaternius trees, rocks, bushes, crates, barrels.
- Closer camera (18 m), muted war-diary grade with ink outlines (Options: Ink outlines, Colour).
- New HUD: portrait, health/stamina bars, need chips only when low, minimap with goal marker, one always-visible goal line with distance and off-screen arrow, minimal weapon block, max 3 short toasts, banners show a title only.
- Narrator autoload (scripts/autoload/narrator.gd): subtitles, R3 / N skips or replays, music ducks. 258 lines recorded with Piper (`python3 -I tools/gen_voice.py` records any new lines; uses Narrator.say / say_tpl / line / banner literals plus data text).
- Planning table, journal and character picker cut down; descriptions are spoken on focus.
- Rebalanced starters; added Sam Carter (balanced pick) and recruits Mike Delgado (outskirts), Karen Brooks (market), Danny Walsh (chapel).
- CREDITS.md.

## Left to do
1. Re-run the screenshot tour (`DISPLAY=:0 godot --path . --resolution 1600x900 -- --dev-shots=<dir>`) and check: portraits now face the camera, goal arrow, new survivor rescues are reachable inside their houses.
2. Re-record voice after any text change (`python3 -I tools/gen_voice.py`), then `--import`.
3. Shorten the remaining menus the same way: inventory, stash, travel, pause, options notes, title screen tagline.
4. Planning table: the subtitle box overlaps the bottom of menus; move it higher when a menu is open.
5. Optional visuals: Quaternius city kit buildings for the market, gun models (FBX, needs conversion), blood decals.
6. Delete dev scratch scripts `scripts/dev/_inspect.gd` and `_render_test.gd`; update README/ROADMAP; rebuild exports.

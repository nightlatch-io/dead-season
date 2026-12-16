# Couch-play overhaul: status (2026-12-15)

All items from the feedback list are done. Builds in `builds/` (Linux and Windows zips, fresh source zip).
Test: `godot --headless --path . -- --dev-test` passes in the editor and in the exported Linux build.

## Maintenance notes
- After any text change in data/ or a `Narrator.say/line/say_tpl` literal: `python3 -I tools/gen_voice.py`, then `godot --headless --path . --import`.
- After adding a `class_name` script run `godot --headless --path . --import` first.
- Textures: `tools/install_textures.sh` copies the used Poly Haven sets from `raw_assets/` (gitignored).
- Export templates for 4.8 are installed in `~/.local/share/godot/export_templates/4.8.stable`.

## Ideas for later
- Quaternius city-kit buildings for the market; gun models (FBX, needs conversion); blood decals.
- Real recorded music to replace the synthesized placeholders.

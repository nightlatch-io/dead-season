# Modding and developer tools

Everything in Dead Season that isn't engine code is data: items, weapons,
survivors, buildings, zombies and their behaviors, loot tables, seasons,
quests and whole districts. You can add or change any of it **without
rebuilding the game**.

## Where mods go

The game looks in these folders, in this order. Each subfolder is one mod.
Mods load alphabetically and later files win.

1. `mods/` next to the game executable (good for shipping a pack with a build)
2. The user mods folder:
   - Linux: `~/.local/share/godot/app_userdata/Dead Season/mods/`
   - Windows: `%APPDATA%\Godot\app_userdata\Dead Season\mods\`
3. Any folder passed on the command line with `--content-dir=/path/to/folder`
4. `res://mods/` when running from the editor

Title screen, Mods & Developer Tools lists loaded mods, shows any content
errors, and opens the folder. The `mods` console command does the same.

## Making a mod

```
mods/
  my_mod/
    mod.json         name, version, author, description, "enabled": true
    anything.json    content (any file name, subfolders are fine)
    my_behavior.gd   optional behavior script
    audio/           optional: music_title.ogg, music_homestead.ogg, hit.wav ...
```

`mods_example/example_mod` is a working sample. Copy it into a mods folder
to try it. It adds a Hand Warmer item, overrides one field of Canned Beans and
adds the Screamer, a zombie whose scream pulls nearby dead toward it. In game,
open the console and type `spawn screamer 3`.

## Content files

A content file is a JSON object. Each key is a category, each value is a list
of entries with an `id`:

```json
{
  "items": [
    {"id": "hand_warmer", "name": "Hand Warmer", "category": "medical", "warmth": 25, "weight": 0.1}
  ]
}
```

Rules:

- **New id** adds an entry.
- **Existing id** deep-merges into it, so you only write the fields you
  change. `{"id": "walker", "hp": 90}` makes walkers tougher and keeps
  everything else.
- **`"remove": true`** deletes the entry.
- Run `validate` in the console, or open the content browser, to see errors.

Categories and the base files to copy from (`data/`):

| Category | File | Notes |
|---|---|---|
| `items` | items.json | food, drink, medical, materials. hunger, thirst, fatigue, health, warmth, weight, `spoil_days`, tags `preserved`/`fresh` |
| `weapons` | weapons.json | class blade, blunt, heavy, firearm or bow. damage, rate, range, ammo, mag, reload, pellets, spread, pierce, durability |
| `survivors` | survivors.json | speed, health, stamina, `skills` per weapon class, `affinity`, starting weapons, a `trait`, and where to rescue them |
| `buildings` | buildings.json | `levels` each with name, cost, build hours and `bonus` (beds, defense, wall_hp, storage, water_per_day, food_per_day, warmth, morale ...) |
| `behaviors` | enemies.json | AI presets plus parameters. Optional `script` |
| `enemies` | enemies.json | hp, speed, damage, sight, hearing, scale, colors, `behavior`, loot |
| `loot_tables` | loot.json | weighted rolls for containers and zombie pockets |
| `seasons` | seasons.json | length, dawn and dusk, temperature, foliage colour, snow, fog, weather odds, horde size. `calendar` sets the start and clock speed |
| `quests` | quests.json | objectives and rewards (see below) |
| `areas` | areas/*.json | districts: size, seed, music, spawns, props and interactables |

Run `export_base` in the console to copy all base JSON into
`user://mods/_base_copy` (disabled) as a reference.

### Quests

```json
{"id": "my_quest", "title": "Lights in the Mill", "auto_start": false,
 "desc": "Journal text.",
 "objectives": [
   {"type": "visit", "area": "market", "text": "Go to the market"},
   {"type": "kill", "enemy": "brute", "count": 2, "text": "Put down two brutes"}
 ],
 "rewards": {"items": {"nails": 10}, "start": ["next_quest_id"]}}
```

Objective types: `build`, `recruit`, `visit`, `reclaim`, `reclaim_all`,
`kill`, `stash_item`, `stash_tag`, `survive_nights`, `day_reached`, `flag`.

### Areas (districts)

An area has `size`, `seed`, `music`/`night_music`, `travel_minutes`,
`danger`, `requires` (a flag), `player_spawn`, `spawns` (enemy, count, pos,
radius, `night_only`), `props` and `interactables`.

Prop types include house, shop, church, gas_station, barn, car, bus, wall,
fence, barricade, tree, pine, dead_tree, rock, bush, hay, graves, lamp,
fire_barrel, sign, road, plaza and more. Interactables: `container` (with a
loot table), `nest` (burn it to reclaim the district), `rescue` (a survivor),
`note` (lore), `travel`, `stash`, `bed`, `plan_table`.

The fastest way to make one is in game: `newarea my_district 100` creates an
empty district in your mod and takes you there; then press **F3**.

## In-game tools

- **Console** (` or F1): `help` lists every command. Useful ones:
  `give`, `stash`, `spawn`, `time`, `day`, `season`, `weather`, `travel`,
  `build`, `recruit`, `quest`, `reclaim`, `god`, `heal`, `killall`,
  `reload` (re-reads all JSON and mods), `validate`, `mods`, `newarea`,
  `save`, `load`, `fps`.
- **Content browser** (F2): browse every category, see which file each entry
  came from, edit it and save. Edits go to `user://mods/my_content/` as an
  override, never into the base data.
- **Area editor** (F3): move a cursor (mouse or right stick), place props,
  spawns and interactables, rotate them, delete the nearest one, then save the
  district to your mod. Works on a controller too.

## Behavior scripts

A behavior can point to a GDScript file next to its JSON:

```json
{"id": "screamer", "wander_radius": 6, "scream_radius": 22.0, "script": "screamer.gd"}
```

The game calls any of these methods that exist (host only):

| Method | When |
|---|---|
| `setup(z)` | once on spawn |
| `tick(z, delta) -> bool` | every physics frame. Return `true` to replace the built-in AI for that frame |
| `on_hit(z, amount)` | when it takes damage |
| `on_death(z)` | when it dies |

`z` is the zombie: `z.def` (enemy data), `z.bp` (behavior data, including your
own extra fields), `z.hp`, `z.state`, `z.target`, `z.velocity`,
`z.global_position`, `z.alert_to(pos)`. Reach the game's services by node
path, for example `z.get_node("/root/Audio")` or `z.get_node("/root/GameState")`.

Scripts run with full engine access, so only install mods you trust.

## Audio

Drop `music_<name>.ogg` or `.wav` (names: title, homestead, town, night), or
any sound effect name (hit, swing, gunshot, groan1, bell ...) into a mod's
`audio/` folder to replace it. `python3 tools/gen_audio.py names` lists them.

## Co-op and mods

The host's world is what counts. Every player should run the same mods, since
the game does not check this yet.

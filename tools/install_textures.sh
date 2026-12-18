#!/bin/bash
# Copies the Poly Haven (CC0) texture sets the game uses from raw_assets/polyhaven
# into assets/textures/<slug>/ as albedo/normal/rough jpgs. Ground sets stay 2k,
# prop sets are resized to 1k (the paint filter hides finer detail anyway).
set -e
cd "$(dirname "$0")/.."
SRC=raw_assets/polyhaven
DST=assets/textures
GROUND="leafy_grass sparse_grass withered_grass brown_mud_leaves_01 muddy_tracks gravel_road snow_02 forest_floor dirt asphalt_03 road_damaged grass_path_2 stony_dirt_path raked_dirt brown_mud worn_asphalt cracked_concrete concrete_moss rubble forest_ground_04 forest_leaves_02 leaves_forest_ground dry_decay_leaves"
PROPS="weathered_planks weathered_plank_siding worn_plaster_wall plastered_wall grey_roof_tiles roof_slates_02 old_stone_wall rustic_stone_wall rusty_metal_02 hessian_230 bark_brown_02 pine_bark lichen_rock mossy_rock overgrown_concrete_pavers farm_soil corrugated_iron rusty_corrugated_iron red_brick dirt_floor thatch_roof_angled raw_plank_wall"
copy() { # slug size
  mkdir -p "$DST/$1"
  for k in diff:albedo nor_gl:normal rough:rough; do
    src="$SRC/$1/$1_${k%%:*}_2k.jpg"; out="$DST/$1/${k##*:}.jpg"
    [ -f "$src" ] || { echo "missing $src"; continue; }
    [ -f "$out" ] && continue
    if [ "$2" = 2048 ]; then cp "$src" "$out"; else convert "$src" -resize ${2}x${2} -quality 90 "$out"; fi
  done
}
for s in $GROUND; do copy $s 2048; done
for s in $PROPS; do copy $s 1024; done
# ambientCG (CC0) 1K sets, fetched by tools/ambientcg_fetch.sh; slug is the id in lower case
ACG="Grass004 Ground037 Ground003"
for a in $ACG; do
  s=$(echo "$a" | tr 'A-Z' 'a-z'); mkdir -p "$DST/$s"
  for k in Color:albedo NormalGL:normal; do   # the ground shader uses no roughness map
    src="raw_assets/ambientcg/$a/${a}_1K-JPG_${k%%:*}.jpg"; out="$DST/$s/${k##*:}.jpg"
    [ -f "$src" ] || { echo "missing $src"; continue; }
    [ -f "$out" ] || convert "$src" -quality 90 "$out"
  done
done
echo done

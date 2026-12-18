#!/bin/bash
# Fetch CC0 material sets from ambientCG (ambientcg.com) as 1K JPG zips into
# raw_assets/ambientcg/<Id>/. Usage: tools/ambientcg_fetch.sh Grass004 Ground037 ...
set -e
cd "$(dirname "$0")/.."
mkdir -p raw_assets/ambientcg
for a in "$@"; do
  z="raw_assets/ambientcg/${a}_1K.zip"
  [ -f "$z" ] || curl -sfL -A "DeadSeasonAssetFetch/1.0" "https://ambientcg.com/get?file=${a}_1K-JPG.zip" -o "$z"
  mkdir -p "raw_assets/ambientcg/$a"
  unzip -oq "$z" -d "raw_assets/ambientcg/$a" '*_Color.jpg' '*_NormalGL.jpg' '*_Roughness.jpg'
  echo "ok $a"
done

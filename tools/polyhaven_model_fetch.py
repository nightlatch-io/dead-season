#!/usr/bin/env python3
"""Fetch CC0 models from Poly Haven as glTF (+ .bin + JPG textures) at a given
texture resolution. Usage: polyhaven_model_fetch.py <out_dir> <res> slug [slug...]
Each model lands in <out_dir>/<slug>/ with the relative layout the .gltf expects."""
import json, os, sys, urllib.request
out, res, slugs = sys.argv[1], sys.argv[2], sys.argv[3:]
H = {"User-Agent": "DeadSeasonAssetFetch/1.0"}
def get(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers=H)).read()
for s in slugs:
    try:
        g = json.loads(get(f"https://api.polyhaven.com/files/{s}"))["gltf"][res]["gltf"]
    except Exception as e:
        print("miss", s, e); continue
    d = os.path.join(out, s); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, f"{s}.gltf"), "wb").write(get(g["url"]))
    for rel, inc in g.get("include", {}).items():
        p = os.path.normpath(os.path.join(d, rel))
        if not p.startswith(os.path.abspath(d)) and not p.startswith(d):
            continue  # never write outside the model's folder
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "wb").write(get(inc["url"]))
    print("ok", s, flush=True)

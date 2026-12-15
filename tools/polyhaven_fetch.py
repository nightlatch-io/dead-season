#!/usr/bin/env python3
"""Fetch CC0 textures from Poly Haven (diffuse, OpenGL normal, roughness) at a
given resolution. Usage: polyhaven_fetch.py <out_dir> <res> slug [slug...]"""
import json, os, sys, urllib.request
out, res, slugs = sys.argv[1], sys.argv[2], sys.argv[3:]
H = {"User-Agent": "DeadSeasonAssetFetch/1.0"}
def get(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers=H)).read()
for s in slugs:
    try:
        f = json.loads(get(f"https://api.polyhaven.com/files/{s}"))
    except Exception as e:
        print("miss", s, e); continue
    d = os.path.join(out, s); os.makedirs(d, exist_ok=True)
    for mp, key in (("Diffuse", "diff"), ("nor_gl", "nor_gl"), ("Rough", "rough"), ("AO", "ao")):
        try:
            url = f[mp][res]["jpg"]["url"]
        except KeyError:
            continue
        dest = os.path.join(d, f"{s}_{key}_{res}.jpg")
        if not os.path.exists(dest):
            open(dest, "wb").write(get(url))
    print("ok", s, flush=True)

#!/usr/bin/env python3
"""Download the free files of an itch.io asset page (the "No thanks, just take
me to the downloads" path). Usage: itch_fetch.py <page_url> <out_dir> [name_filter]
Only use on assets whose license allows use in the game (see CREDITS.md)."""
import json, os, re, sys, urllib.parse, urllib.request, http.cookiejar

page, out = sys.argv[1], sys.argv[2]
filt = sys.argv[3] if len(sys.argv) > 3 else ""
cj = http.cookiejar.CookieJar()
op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj))
op.addheaders = [("User-Agent", "Mozilla/5.0"), ("X-Requested-With", "XMLHttpRequest")]

def get(url, data=None):
    if data is not None:
        data = urllib.parse.urlencode(data).encode()
    return op.open(url, data).read().decode("utf-8", "replace")

html = get(page)
tok = tok0 = re.search(r'name="csrf_token" value="([^"]+)"', html).group(1)
dl = json.loads(get(page.rstrip("/") + "/download_url", {"csrf_token": tok}))["url"]
dhtml = get(dl)
tok = re.search(r'name="csrf_token" value="([^"]+)"', dhtml).group(1)
ups = re.findall(r'data-upload_id="(\d+)".{0,400}?title="([^"]+)"', dhtml, re.S)
if not ups:
    ups = [(m[1], m[0]) for m in re.findall(r'title="([^"]+)".{0,600}?data-upload_id="(\d+)"', dhtml, re.S)]
os.makedirs(out, exist_ok=True)
for uid, name in ups:
    if filt and filt not in name:
        print("skip", name); continue
    key = urllib.parse.unquote(dl.split("/download/")[1])
    raw = get(page.rstrip("/") + f"/file/{uid}?source=view_game&as_props=1&after_download_lightbox=true", {"csrf_token": tok0})
    info = json.loads(raw)
    if "url" not in info: print("fail", name, raw[:300]); continue
    dest = os.path.join(out, name)
    if os.path.exists(dest):
        print("have", name); continue
    print("get ", name, flush=True)
    with op.open(info["url"]) as r, open(dest, "wb") as f:
        while True:
            b = r.read(1 << 20)
            if not b: break
            f.write(b)
print("done")

"""Writes public/gates.json: gate numbers of the built-in major airports, from OpenStreetMap (ODbL, credited in the app).
The app looks other airports up itself. Run from web/: python scripts/gates.py"""
import json, re, time, urllib.parse, urllib.request, pathlib

HOSTS = ["https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter"]
OUT = pathlib.Path("public/gates.json")
out = json.loads(OUT.read_text(encoding="utf-8")) if OUT.exists() else {}
rows = re.findall(r'\["([A-Z]{3})", ".*?", ".*?", "[A-Z]{2}", (-?[\d.]+), (-?[\d.]+)', pathlib.Path("src/data/airports.ts").read_text(encoding="utf-8"))
for round_ in range(4):
    for i, (iata, lat, lon) in enumerate(rows):
        if iata in out:
            continue
        q = f"[out:json][timeout:25];nwr[aeroway=gate][ref](around:6000,{lat},{lon});out center tags 700;"
        req = urllib.request.Request(HOSTS[(i + round_) % 2], data=urllib.parse.urlencode({"data": q}).encode(), headers={"User-Agent": "WindowSeat/1.0"})
        try:
            found = json.load(urllib.request.urlopen(req, timeout=40))["elements"]
        except Exception as e:
            print(iata, type(e).__name__, flush=True)
            time.sleep(6)
            continue
        seen = {}
        for e in found:
            at, name = e.get("center", e), e["tags"]["ref"].strip()
            if name and len(name) <= 6 and name not in seen:
                seen[name] = [name, round(at["lat"], 5), round(at["lon"], 5)]
        out[iata] = list(seen.values())
        print(iata, len(seen), flush=True)
        OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        time.sleep(2)
print("done", len(out), "of", len(rows), OUT.stat().st_size)

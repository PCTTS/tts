"""Write the data the game downloads at every load as plain text the TTS script can read fast.

Usage:  python -I tools/fast_data.py      (the build tools also run it after writing their JSON)
Reads figures/index.json, cards/index.json, data/pokemon.json and arenas/index.json; writes figures/index.txt,
cards/index.txt, data/pokemon.txt and arenas/index.txt.

Why: TTS's Lua (MoonSharp) decodes JSON at about 7 KB a second, so the ~470 KB of JSON froze the game for close
to a minute on every load and rewind. These files hold the same tables as one record per line, fields split by
tabs, which Global.lua splits with plain text search in a fraction of a second (readData). Formats (first line
"PCTTS-DATA-1 <kind>"; an empty field is nil):
  roster  name, front, back, standee, source
  cards   "back", kind, image  |  "card", kind, name, class, group, face, effect
  stats   name, hp, atk, def, spd, rng, types (comma-separated), then its attack: move, type, power, accuracy,
          coverage, class, pattern (18 digits, tools/build_stats.py), text; then its abilities' names ("|" between
          them) and its sort key (its place in Pokedex order)
  arenas  "arena", name, mesh, texture, table, depth, turns, width  |  "snaps", x,y,z;x,y,z;...
          |  "spawns", player (1 or 2), x,y,z;x,y,z;... (that player's spawn tiles, at the tile's top)
          |  "piece", key=value, ...  (pos = x,y,z; convex/free = true/false; yaw/material/pair/tile/tiles = numbers)
          |  an arena's own board for when the map is turned half round (Yaksha), after its other rows:
             "flip", mesh, texture  |  "fsnaps", x,y,z;...  |  "fpiece", key=value, ...
          |  "grid" (and "fgrid" for the turned board), cols, rows, tile, cells: the rows from the far side split
             by ";", their tiles by ",": empty = no tile, else level:top, with an x in front for a solid tile
"""
import json
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HEAD = "PCTTS-DATA-1 "
FILES = {"roster": "figures/index", "cards": "cards/index", "stats": "data/pokemon", "arenas": "arenas/index"}


def field(v):
    if v is None:
        return ""
    s = str(v)
    if any(ch in s for ch in "\t\n\r"):
        raise ValueError(f"tab or newline in {s!r}")
    return s


def num(v):
    return f"{v:.4f}".rstrip("0").rstrip(".") if isinstance(v, float) else str(v)


def roster(d):
    return [[n, e.get("front"), e.get("back"), e.get("standee"), e.get("source")] for n, e in d.items()]


def cards(d):
    rows = [["back", kind, path] for kind, path in d["backs"].items()]
    for kind in ("abilities", "items", "skills"):
        rows += [["card", kind, n, e.get("class"), e.get("group"), e.get("face"), e.get("effect")] for n, e in d[kind].items()]
    return rows


def stats(d):
    rows = []
    for n, e in d.items():
        m = e.get("move") or {}
        rows.append([n, e["hp"], e["atk"], e["def"], e["spd"], e["rng"], ",".join(e["types"]), m.get("name"),
                     m.get("type"), m.get("power"), m.get("acc"), m.get("cov"), m.get("class"), m.get("pat"), m.get("text"),
                     "|".join(e.get("abilities") or []), e.get("key")])
    return rows


def arenas(d):
    rows = []
    for name, e in d.items():
        rows.append(["arena", name, e["mesh"], e["texture"], e.get("table", ""), num(e["depth"]) if "depth" in e else "",
                     str(e.get("turns", "")), num(e["width"]) if "width" in e else ""])
        rows.append(["snaps", ";".join(",".join(num(v) for v in p) for p in e["snaps"])])
        for player, tiles in sorted(e.get("spawns", {}).items()):
            if tiles:
                rows.append(["spawns", player, ";".join(",".join(num(v) for v in p) for p in tiles)])
        rows += [["piece"] + piece_fields(p) for p in e["pieces"]]
        if "grid" in e:
            rows.append(["grid"] + grid_fields(e["grid"]))
        if "flip" in e:
            f = e["flip"]
            rows.append(["flip", f["mesh"], f["texture"]])
            rows.append(["fsnaps", ";".join(",".join(num(v) for v in p) for p in f["snaps"])])
            rows += [["fpiece"] + piece_fields(p) for p in f["pieces"]]
            if "grid" in f:
                rows.append(["fgrid"] + grid_fields(f["grid"]))
    return rows


def grid_fields(g):
    def cell(t):
        return "" if t is None else ("x" if len(t) > 2 else "") + f"{t[0]}:{num(float(t[1]))}"
    return [str(g["cols"]), str(g["rows"]), num(float(g["tile"])), ";".join(",".join(cell(t) for t in row) for row in g["cells"])]


def piece_fields(p):
    kv = []
    for k, v in p.items():
        if k == "pos":
            v = ",".join(num(x) for x in v)
        elif isinstance(v, bool):
            v = "true" if v else "false"
        elif isinstance(v, (int, float)):
            v = num(v)
        kv.append(f"{k}={field(v)}")
    return kv


def main():
    for kind, stem in FILES.items():
        data = json.loads((REPO / f"{stem}.json").read_text(encoding="utf-8"))
        rows = globals()[kind](data)
        text = HEAD + kind + "\n" + "\n".join("\t".join(field(v) for v in row) for row in rows) + "\n"
        out = REPO / f"{stem}.txt"
        if not out.exists() or out.read_text(encoding="utf-8") != text:
            out.write_text(text, encoding="utf-8", newline="\n")
            print(f"wrote {stem}.txt ({len(text) // 1024} KB, {len(rows)} lines)")


if __name__ == "__main__":
    main()

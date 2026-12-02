"""Write arenas/index.json: every arena the map picker in TTS can put on the table.

Usage:  python -I tools/build_arena_index.py
For each arenas/<folder>/map.json with a "board" entry ({"mesh", "texture", "geometry"}: the published board
files, from tools/build_board.py), the index has the arena's board files, its table image, a snap point over
every tile except "solid" ones (walls) (at the tile's top, position only: players set a Pokemon's facing themselves), its 3D pieces
(legend entries with "piece": true, placed as tools/place_pieces.py does) and each player's spawn tiles (legend
markers spawn1.../spawn2..., at the tile's top: the hidden zones for blind deployment go over them). Positions are in the board's frame
(the board sits on the table with no rotation; an arena with a map.json variant "flip" also has a "flip" entry, the board
the game uses instead when it turns the map half round), and its depth front to back (a board deeper than the usual play
area stretches the table: Global.lua setTableDepth). Global.lua downloads the index when the game loads.
"grid" is the arena tile by tile for the overlays the game draws on the tiles (weather, terrain, attack patterns):
{cols, rows, tile, cells}; cells[row][col] (row 0 = the far side, as in map.json) is null where there is no tile,
else [level, top] or, for a solid tile (a wall: nothing stands on it and weather goes round it), [level, top, 1].
Weather spreads between neighbouring tiles at most one level apart.
"""
import json, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fast_data  # noqa: E402
import build_board  # noqa: E402
from place_pieces import pieces  # noqa: E402
from build_board import expand_regions  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
SNAP_LIFT = 0.02   # snap points float this far above the tile tops


def arena_entry(folder, variant=None):
    """The index entry of an arena, or of one of its map.json "variants" (the same shape)."""
    build_board.VARIANT = variant   # (expand_regions and place_pieces read the map through it)
    try:
        return _arena_entry(folder)
    finally:
        build_board.VARIANT = None


def _arena_entry(folder):
    data = expand_regions(json.loads((folder / "map.json").read_text(encoding="utf-8")))
    board = data["board"]
    info = json.loads((folder / board["geometry"]).read_text(encoding="utf-8"))
    rel = folder.relative_to(REPO).as_posix()
    R, C, T = info["rows"], info["cols"], info["tile"]
    snaps, spawns, cells = [], {"1": [], "2": []}, []
    for r, row in enumerate(data["grid"]):
        cells.append([])
        for c, ch in enumerate(row):
            tile = data["legend"][ch]
            if tile.get("void"):
                cells[-1].append(None)
            else:
                surface = info["floor0"] + tile.get("level", 0) * info["level_height"] - tile.get("sink", 0.0)
                cells[-1].append([tile.get("level", 0), round(surface, 4)] + ([1] if tile.get("solid") else []))
            if tile.get("void") or tile.get("solid"):   # nothing stands on solid tiles (walls)
                continue
            if tile.get("snap") is False:   # a piece over the tile carries its snap point (Valora's gear plates)
                continue
            top = info["floor0"] + tile.get("level", 0) * info["level_height"] - tile.get("sink", 0.0) + SNAP_LIFT
            snaps.append([round((c + 0.5 - C / 2) * T, 4), round(top, 4), round((R / 2 - r - 0.5) * T, 4)])
            player = str(tile.get("marker", ""))[:6]
            if player in ("spawn1", "spawn2"):
                spawns[player[5]].append([snaps[-1][0], round(top - SNAP_LIFT, 4), snaps[-1][2]])
    name, items = pieces(folder, info)
    out_pieces = [{**{k: v for k, v in p.items() if k != "model"}, "yaw": round(p["yaw"], 2),
                   "pos": [round(v, 4) for v in p["pos"]], **p["model"]} for p in items]   # (+ pair, tiles, tile)
    return name, {"mesh": f"{rel}/{board['mesh']}", "texture": f"{rel}/{board['texture']}",
                  "table": data.get("table", ""), "depth": round(R * T, 4), "width": round(C * T, 4),
                  "turns": data.get("turns", 10), "snaps": snaps, "spawns": spawns, "pieces": out_pieces,
                  "grid": {"cols": C, "rows": R, "tile": round(T, 5), "cells": cells}}


def main():
    index = {}
    for folder in sorted(p.parent for p in (REPO / "arenas").glob("*/map.json")):
        if "board" in json.loads((folder / "map.json").read_text(encoding="utf-8")):
            name, entry = arena_entry(folder)
            index[name] = entry
            if "flip" in json.loads((folder / "map.json").read_text(encoding="utf-8")).get("variants", {}):
                # its own board for when the game turns the map half round (the turn-round button): the files, snap
                # points and pieces that replace the arena's then, in that board's own frame
                turned = arena_entry(folder, "flip")[1]
                entry["flip"] = {k: turned[k] for k in ("mesh", "texture", "snaps", "pieces", "grid")}
            print(f"{name}: {entry['mesh']}, {entry['texture']}, {len(entry['snaps'])} snap points, {len(entry['pieces'])} pieces")
    (REPO / "arenas" / "index.json").write_text(json.dumps(index, indent=1), encoding="utf-8")
    fast_data.main()   # the plain-text copy the game reads (JSON is far too slow in TTS)
    print(f"wrote arenas/index.json ({len(index)} arenas)")


if __name__ == "__main__":
    main()

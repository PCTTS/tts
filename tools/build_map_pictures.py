"""Write the rulebook's picture of every arena: its board and its pieces seen from straight above.

Usage:  python -I tools/build_map_pictures.py [Arena name ...]
rules/tex/maps/<folder>.jpg (read by arenas.tex), from arenas/index.json:
  the board   = the tile tops of its texture, which the board builder lays out as the grid itself (one 128-px
                square per tile, the far row at the top, above a strip of wall textures that is cut off here);
  its pieces  = capture zones, platforms, portals, bridges, gates, statues, trees ...: each one's model and
                texture drawn where the game puts it, in the colour the game gives it (an unclaimed zone is
                grey, a portal has its pair's colour). Bridges are shown in place (the game starts them away).
Everything is seen from straight above, pieces too (the user: drawn leaning to show their sides they looked odd).
Flags are left out (the user: the F painted on their tile is enough; the flag itself looked odd).
Player 1's side is at the bottom of the picture. Uses every CPU core.
"""
import json
import math
import os
import re
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "rules" / "tex" / "maps"
TILE = 128     # the texture's pixels per tile
WIDTH = 1000   # the picture's width in pixels (a square board prints about 2.7 in wide)
NEUTRAL = (0.6, 0.58, 0.54)   # Global.lua NEUTRAL: an unclaimed capture zone
LEFT_OUT = ("Flag",)          # pieces the picture does not show
LIGHT = (-0.3, 0.9, -0.3)     # where the light comes from (x right, y up, z toward the far side)


def portal_colours():
    """Global.lua PORTAL_COLORS: the tint of each portal pair."""
    lua = (REPO / "lua" / "Global.lua").read_text(encoding="utf-8")
    line = re.search(r"^PORTAL_COLORS = (.*)$", lua, re.M).group(1)
    return [tuple(int(h[k:k + 2], 16) / 255 for k in (0, 2, 4)) for h in re.findall(r'hex = "#([0-9A-Fa-f]{6})"', line)]


def load_obj(path):
    """A model's corners, texture corners and triangles (corner index, texture corner index) x 3."""
    import numpy as np
    v, vt, tris = [], [], []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("v "):
            v.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("vt "):
            vt.append([float(x) for x in line.split()[1:3]])
        elif line.startswith("f "):
            corners = []
            for word in line.split()[1:]:
                part = word.split("/")
                corners.append((int(part[0]) - 1, int(part[1]) - 1 if len(part) > 1 and part[1] else 0))
            for k in range(1, len(corners) - 1):
                tris.append((corners[0], corners[k], corners[k + 1]))
    return np.array(v), (np.array(vt) if vt else np.zeros((1, 2))), tris


def draw_piece(canvas, depth, piece, cols, rows, tile, models, tints):
    """Draws one piece of the arena index on the picture (canvas: floats 0..1; depth: the height drawn so far)."""
    import numpy as np
    from PIL import Image
    key = (piece["mesh"], piece["diffuse"])
    if key not in models:
        v, vt, tris = load_obj(REPO / piece["mesh"])
        models[key] = (v, vt, tris, np.asarray(Image.open(REPO / piece["diffuse"]).convert("RGB")).astype(np.float32) / 255)
    v, vt, tris, tex = models[key]
    # the model in the world: TTS mirrors a model's x; a positive yaw turns it clockwise seen from above
    yaw = math.radians(piece.get("yaw") or 0)
    lx, ly, lz = -v[:, 0], v[:, 1], v[:, 2]
    wx = lx * math.cos(yaw) + lz * math.sin(yaw) + piece["pos"][0]
    wz = -lx * math.sin(yaw) + lz * math.cos(yaw) + piece["pos"][2]
    wy = ly + piece["pos"][1]
    # the picture: straight down, the far side at the top; the highest thing at a spot is the one seen
    sx = (wx / tile + cols / 2) * TILE
    sy = (rows / 2 - wz / tile) * TILE
    near, world = wy, np.stack([wx, wy, wz], axis=1)
    th, tw = tex.shape[:2]
    kind = piece["kind"]
    tint = np.array(NEUTRAL if kind == "Zone" else tints[(piece.get("pair") or 1) - 1] if kind == "Portal"
                    else (1, 1, 1), dtype=np.float32)
    light = np.array(LIGHT) / np.linalg.norm(LIGHT)
    h, w = depth.shape
    for (a, ta), (b, tb), (c, tc) in tris:
        x0, x1, x2, y0, y1, y2 = sx[a], sx[b], sx[c], sy[a], sy[b], sy[c]
        left, right = max(int(math.floor(min(x0, x1, x2))), 0), min(int(math.ceil(max(x0, x1, x2))), w - 1)
        top, bottom = max(int(math.floor(min(y0, y1, y2))), 0), min(int(math.ceil(max(y0, y1, y2))), h - 1)
        den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if left > right or top > bottom or abs(den) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(left, right + 1) + 0.5, np.arange(top, bottom + 1) + 0.5)
        w0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) / den
        w1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) / den
        w2 = 1 - w0 - w1
        d = w0 * near[a] + w1 * near[b] + w2 * near[c]
        seen = depth[top:bottom + 1, left:right + 1]
        hit = (w0 >= 0) & (w1 >= 0) & (w2 >= 0) & (d > seen)
        if not hit.any():
            continue
        normal = np.cross(world[b] - world[a], world[c] - world[a])
        length = np.linalg.norm(normal)
        if length < 1e-12:
            continue
        normal = normal / length
        if normal[1] < 0:
            normal = -normal
        shade = 0.5 + 0.5 * min(1.0, max(0.0, float(normal @ light)) / light[1])   # a level top is fully lit
        u = (w0 * vt[ta][0] + w1 * vt[tb][0] + w2 * vt[tc][0])[hit]
        t = (w0 * vt[ta][1] + w1 * vt[tb][1] + w2 * vt[tc][1])[hit]
        px = np.clip((u % 1.0) * tw, 0, tw - 1).astype(int)
        py = np.clip(((1 - t) % 1.0) * th, 0, th - 1).astype(int)
        canvas[top:bottom + 1, left:right + 1][hit] = tex[py, px] * tint * shade
        seen[hit] = d[hit]


def picture(job):
    import numpy as np
    from PIL import Image
    name, entry = job
    cols, rows, tile = entry["grid"]["cols"], entry["grid"]["rows"], entry["grid"]["tile"]
    im = Image.open(REPO / entry["texture"]).convert("RGB")
    if im.size[0] != cols * TILE or im.size[1] < rows * TILE:
        return f"{name}: texture {im.size} does not fit a {cols} x {rows} grid, skipped"
    board = np.asarray(im.crop((0, 0, cols * TILE, rows * TILE))).astype(np.float32) / 255
    models, tints = {}, portal_colours()
    pieces = [piece for piece in entry["pieces"] if piece["kind"] not in LEFT_OUT]
    canvas = board.copy()
    depth = np.full(canvas.shape[:2], -np.inf)
    for piece in pieces:
        draw_piece(canvas, depth, piece, cols, rows, tile, models, tints)
    top = Image.fromarray((np.clip(canvas, 0, 1) * 255 + 0.5).astype(np.uint8))
    top = top.resize((WIDTH, round(WIDTH * top.size[1] / top.size[0])), Image.LANCZOS)
    out = OUT / (Path(entry["texture"]).parent.name + ".jpg")
    top.save(out, quality=85, optimize=True)
    return f"{name}: {out.relative_to(REPO)} ({out.stat().st_size // 1024} KB, {len(pieces)} pieces)"


def main(argv):
    index = json.loads((REPO / "arenas" / "index.json").read_text(encoding="utf-8"))
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = [(name, entry) for name, entry in index.items() if not argv or name in argv]
    with ProcessPoolExecutor(os.cpu_count()) as pool:
        for line in pool.map(picture, jobs):
            print(line)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

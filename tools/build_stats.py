"""Write every Pokemon's stats from the spreadsheet to data/pokemon.json (the TTS mod downloads it).

Usage:  python -I tools/build_stats.py <spreadsheet.xlsx>     (sheet "pokemonDB")
data/pokemon.json: name -> {hp, atk, def, spd, rng, types: [primary, secondary?], move, abilities, key}, names
exactly as the roster (figures/index.json) spells them. The mod shows each Pokemon's HP over its standee from "hp".
"abilities" are the names of the abilities it can have (their texts are on the ability cards, cards/index.json) and
"key" the sheet's Sort Key (its place in Pokedex order); the mod's filter search uses both.
"move" is its attack: {name, type, power, acc, cov, class, text, pat}. "cov" is the sheet's wording for the tiles
it reaches ("Row 3, 1 Away") and "pat" the sheet's own picture of them (its "dict" tab, the one the player sheets'
move grid is coloured from): 18 digits, 6 rows of 3 read from the farthest row to the row behind the user, who
stands in the middle of the 5th row; 1 = attack, 2 = move, 3 = push, 4 = optional attack, 5 = optional move,
6 = a tile that may be attacked or landed on (worked out here for "<pattern>, A to B Away, Jumps A to B", as in
tools/build_coverage.py: the sheet shows those tiles as landings only).
The mod writes the move into the figure's hover text and draws "pat" on the board from the button on its base.
"""
import json, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fast_data  # noqa: E402
from build_coverage import ranged  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "data" / "pokemon.json"


def number(v):
    if v is None or v == "":
        return None
    f = float(v)
    return int(f) if f == int(f) else f


def text(v):
    """A cell as one line of text (numbers without a trailing .0)."""
    if v is None:
        return ""
    if isinstance(v, float) and v == int(v):
        v = int(v)
    return " ".join(str(v).split())


def patterns(wb):
    """The sheet's "dict" tab: coverage wording (lower case) -> its 18 digits."""
    named = {}
    for i, r in enumerate(wb["dict"].iter_rows(values_only=True)):
        if i and r and r[0] and r[1]:
            digits = str(r[1]).strip().strip('"')
            if len(digits) == 18 and digits.isdigit():
                named[text(r[0])] = digits
    return {name.lower(): ranged(name, named) or digits for name, digits in named.items()}


def main(argv):
    if not argv:
        sys.exit(__doc__)
    import openpyxl
    wb = openpyxl.load_workbook(argv[0], read_only=True, data_only=True)
    pats, no_pattern = patterns(wb), {}
    ws = wb["pokemonDB"]
    rows = ws.iter_rows(values_only=True)
    head = [str(h).strip() if h else "" for h in next(rows)]
    col = {h: i for i, h in enumerate(head)}
    stats, missing = {}, []
    for r in rows:
        if not r or not r[0]:
            continue
        name = str(r[0]).strip()
        entry = {"hp": number(r[col["HP"]]), "atk": number(r[col["ATK"]]), "def": number(r[col["DEF"]]),
                 "spd": number(r[col["SPD"]]), "rng": number(r[col["RNG"]]),
                 "types": [t for t in (r[col["P Type"]], r[col["S Type"]]) if t]}
        cell = lambda k: r[col[k]] if col[k] < len(r) else None
        if cell("Move"):
            cov = text(cell("Coverage"))
            pat = pats.get(cov.lower(), "")
            if not pat.strip("0"):   # nothing to draw: "N/A", or wording the dict tab doesn't have
                pat = ""
                if cov.lower() not in pats:
                    no_pattern.setdefault(cov, []).append(name)
            entry["move"] = {"name": text(cell("Move")), "type": text(cell("M Type")), "power": text(cell("PWR")),
                             "acc": text(cell("ACC")), "cov": cov, "class": text(cell("Class")),
                             "text": text(cell("Move Text")), "pat": pat}
        entry["abilities"] = [a for a in (text(cell(k)) for k in ("Ability 1", "Ability 2", "Ability 3"))
                              if a and a != "N/A"]
        if number(cell("Sort Key")) is not None:
            entry["key"] = number(cell("Sort Key"))
        if entry["hp"] is None:
            missing.append(name)
        stats[name] = entry
    roster = json.loads((REPO / "figures" / "index.json").read_text(encoding="utf-8"))
    no_stats = sorted(n for n in roster if n not in stats or stats[n]["hp"] is None)
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(json.dumps(dict(sorted(stats.items())), indent=1, ensure_ascii=False), encoding="utf-8")
    fast_data.main()   # the plain-text copy the game reads (JSON is far too slow in TTS)
    print(f"{len(stats)} Pokemon -> {OUT.relative_to(REPO)}; roster names without HP: {no_stats or 'none'}")
    print(f"moves: {sum(1 for e in stats.values() if 'move' in e)}, with a pattern to draw: "
          f"{sum(1 for e in stats.values() if e.get('move', {}).get('pat'))}; coverage wording missing from the "
          f"sheet's dict tab: {no_pattern or 'none'}")


if __name__ == "__main__":
    main(sys.argv[1:])

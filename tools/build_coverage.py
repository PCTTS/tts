"""Write the rulebook's picture of every move coverage from the spreadsheet's "dict" tab.

Usage:  python -I tools/build_coverage.py <spreadsheet.xlsx>
rules/tex/coverage.tex (read by core-rules.tex): one \\coverage{name}{rows} per coverage wording, in rows of six, in alphabetical order.
The dict tab gives each wording 18 digits: 6 rows of 3 tiles read from the farthest row to the row behind the user,
who stands in the middle of the 5th row; 1 = attack, 2 = move, 3 = push, 4 = optional attack, 5 = optional move.
(The same digits the mod draws on the board: tools/build_stats.py.)
A coverage worded "<pattern>, A to B Away, Jumps A to B" jumps a chosen distance and then attacks with the
pattern from where it lands, so some tiles can be either landed on or hit. The dict tab shows those as
jump tiles only; here they are worked out from the pattern's own digits and drawn striped (code 6).
"""
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "rules" / "tex" / "coverage.tex"
PER_ROW = 6


def tex(s):
    for a, b in (("\\", "\\textbackslash{}"), ("&", "\\&"), ("%", "\\%"), ("#", "\\#"), ("_", "\\_"), ("$", "\\$")):
        s = s.replace(a, b)
    return s


RANGED = re.compile(r"^(?P<base>.+), (?P<a>\d+) to (?P<b>\d+) Away, Jumps (?P=a) to (?P=b)$")


def ranged(name, digits_of):
    """the 18 digits of a "<pattern>, A to B Away, Jumps A to B" coverage, or None if it is not one"""
    m = RANGED.match(name)
    if not m or m["base"] not in digits_of:
        return None
    base = digits_of[m["base"]]
    hits, jumps = set(), set()
    for j in range(int(m["a"]), int(m["b"]) + 1):
        jumps.add((4 - j, 1))                      # the user stands at row 4, column 1; ahead is up
        for k, d in enumerate(base):
            if d == "1":
                hits.add((k // 3 - j, k % 3))
    cells = [["0"] * 3 for _ in range(6)]
    for r, c in hits | jumps:
        if 0 <= r < 6:
            cells[r][c] = "6" if (r, c) in hits and (r, c) in jumps else "4" if (r, c) in hits else "5"
    return "".join("".join(row) for row in cells)


def main(argv):
    if not argv:
        sys.exit(__doc__)
    import openpyxl
    wb = openpyxl.load_workbook(argv[0], read_only=True, data_only=True)
    table = [(" ".join(str(r[0]).split()), str(r[1]).strip().strip('"'))
             for i, r in enumerate(wb["dict"].iter_rows(values_only=True)) if i and r and r[0] and r[1]]
    digits_of = dict(table)
    entries = []
    for name, digits in table:
        worked = ranged(name, digits_of)
        if worked:
            print(f"{name}: {digits} on the sheet, drawn as {worked} (6 = may be hit or landed on)")
            digits = worked
        if len(digits) != 18 or not digits.isdigit() or not digits.strip("0"):
            continue   # ("N/A": nothing to draw)
        rows = [list(digits[k:k + 3]) for k in range(0, 18, 3)]
        if rows[4][1] == "0":
            rows[4][1] = "U"   # the user
        entries.append((name, ",".join("{" + ",".join(row) + "}" for row in rows)))
    entries.sort(key=lambda e: e[0].lower())   # by name: a coverage and its variants stand together
    lines = ["% Written by tools/build_coverage.py from the spreadsheet's dict tab: do not edit by hand."]
    for k in range(0, len(entries), PER_ROW):
        lines.append("\\begin{coveragerow}")
        lines += ["  \\coverage{%s}{%s}" % (tex(name), rows) for name, rows in entries[k:k + PER_ROW]]
        lines.append("\\end{coveragerow}")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(entries)} coverages -> {OUT.relative_to(REPO)}")


if __name__ == "__main__":
    main(sys.argv[1:])

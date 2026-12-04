"""Put the two rulebooks into rules/ (the game shows them on the two viewers on the table's rim).

Usage:  python -I tools/build_rules.py
The rulebooks are written in LaTeX in rules/tex/ (core-rules.tex, arenas.tex) and built there by pdflatex. This
copies each built PDF to rules/<name>.pdf, only when it changed. The names never change: the viewers' links start
with {verifycache}, which makes Tabletop Simulator ask on every load whether the file is newer than its copy,
so publishing a new PDF under the same name is all an update takes.
"""
import re, sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
NAMES = ("core-rules", "arenas")


def main():
    for name in NAMES:
        built = REPO / "rules" / "tex" / f"{name}.pdf"
        if not built.exists():
            sys.exit(f"{built.relative_to(REPO)} is missing: build rules/tex/{name}.tex first")
        data = built.read_bytes()
        if data[:5] != b"%PDF-":
            sys.exit(f"{name}: {built.relative_to(REPO)} isn't a PDF")
        if re.search(rb"/Author\b", data):   # the theme writes a title only; never publish a name
            sys.exit(f"{name}: the PDF names an author - not written")
        out = REPO / "rules" / f"{name}.pdf"
        pages = len(re.findall(rb"/Type\s*/Page\b", data))
        if out.exists() and out.read_bytes() == data:
            print(f"{out.relative_to(REPO)}: unchanged ({pages} pages)")
        else:
            out.write_bytes(data)
            print(f"{out.relative_to(REPO)}: written ({pages} pages, {len(data) // 1024} KB)")


if __name__ == "__main__":
    main()

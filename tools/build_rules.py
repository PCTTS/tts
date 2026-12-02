"""Fetch the two rulebooks as PDFs into rules/ (the game shows them on the two viewers on the table's rim).

Usage:  python -I tools/build_rules.py
The rulebooks are Google Docs; their ids stay out of this repo, in .local/rules-docs.json:
    {"core-rules": "<doc id>", "arenas": "<doc id>"}
Each is written to rules/<name>.pdf only when it changed. The names never change: the viewers' links start
with {verifycache}, which makes Tabletop Simulator ask on every load whether the file is newer than its copy,
so publishing a new PDF under the same name is all an update takes.
"""
import json, re, sys, urllib.request
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DOCS = REPO / ".local" / "rules-docs.json"
EXPORT = "https://docs.google.com/document/d/{id}/export?format=pdf"


def main():
    if not DOCS.exists():
        sys.exit(__doc__)
    for name, doc in json.loads(DOCS.read_text(encoding="utf-8")).items():
        with urllib.request.urlopen(EXPORT.format(id=doc), timeout=60) as r:
            data = r.read()
        if data[:5] != b"%PDF-":
            sys.exit(f"{name}: the export isn't a PDF (is the doc still shared by link?)")
        if re.search(rb"/Author\b", data):   # Google's export carries a title only; never publish a name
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

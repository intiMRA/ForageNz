"""Link the species a warning names to their pages: `[hemlock](forage-species:hemlock)`.

A warning that says "Young foxglove rosettes are deadly" is most useful when the reader can
tap foxglove and check it. This finds each other entry's common name in an entry's warnings
and proposes a link at its first mention, once per entry: the reader needs one way to the
page, not one on every line.

A name inside the entry's own name is never linked ("celery" inside "water celery"), nor one
inside a longer name already matched. Matching is on whole words, so the report still needs
reading: a common name can be part of a longer name the catalogue has no entry for. Leave
those out with --skip.

    python Tools/link_species.py                          # report
    python Tools/link_species.py --skip skips.txt --write # write, minus the listed pairs

A skip file lists one `entry-id target-id` pair per line.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

from sources import CATALOGUE, write_catalogue

SCHEME = "forage-species"
EXISTING_LINK = re.compile(r"\[[^\]]*\]\(" + SCHEME + r":[^)\s]*\)")


def name_pattern(name: str) -> re.Pattern[str]:
    return re.compile(r"(?<![\w-])" + re.escape(name) + r"(?![\w-])", re.IGNORECASE)


def overlaps(span: tuple[int, int], taken: list[tuple[int, int]]) -> bool:
    return any(start < span[1] and span[0] < end for start, end in taken)


def propose(entry: dict[str, Any], names: list[tuple[str, str]], skips: set[tuple[str, str]]) -> list[tuple[int, int, int, str]]:
    """(warning index, start, end, target id) for each link to add, first mention only."""
    own = name_pattern(entry["commonName"])
    linked = {m for w in entry["warnings"] for m in re.findall(SCHEME + r":([^)\s]*)", w)}
    found: list[tuple[int, int, int, str]] = []
    for index, warning in enumerate(entry["warnings"]):
        taken = [m.span() for m in own.finditer(warning)] + [m.span() for m in EXISTING_LINK.finditer(warning)]
        for name, target in names:
            if target == entry["id"] or target in linked or (entry["id"], target) in skips:
                continue
            match = name_pattern(name).search(warning)
            if match is None or overlaps(match.span(), taken):
                continue
            taken.append(match.span())
            linked.add(target)
            found.append((index, match.start(), match.end(), target))
    return found


def apply(warning: str, links: list[tuple[int, int, str]]) -> str:
    for start, end, target in sorted(links, reverse=True):
        warning = f"{warning[:start]}[{warning[start:end]}]({SCHEME}:{target}){warning[end:]}"
    return warning


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--catalogue", type=Path, default=CATALOGUE)
    parser.add_argument("--skip", type=Path, help="pairs not to link, one 'entry-id target-id' per line")
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args(argv)

    catalogue: list[dict[str, Any]] = json.loads(args.catalogue.read_text())
    skips: set[tuple[str, str]] = set()
    for number, line in enumerate(args.skip.read_text().splitlines() if args.skip else [], start=1):
        if not line.strip():
            continue
        pair = line.split()
        if len(pair) != 2:
            parser.error(f"{args.skip}:{number}: expected 'entry-id target-id', got {line!r}")
        skips.add((pair[0], pair[1]))
    # Longest first, so "wild carrot" is matched before "carrot" can claim part of it. Drafts
    # have no page in the app, so nothing links to them.
    names = sorted(((e["commonName"], e["id"]) for e in catalogue if not e.get("draft")), key=lambda n: -len(n[0]))

    total = 0
    for entry in catalogue:
        found = propose(entry, names, skips)
        for index, start, end, target in found:
            warning = entry["warnings"][index]
            print(f"{entry['id']} {target}    …{warning[max(0, start - 30):end + 30]}…")
        by_warning: dict[int, list[tuple[int, int, str]]] = {}
        for index, start, end, target in found:
            by_warning.setdefault(index, []).append((start, end, target))
        for index, links in by_warning.items():
            entry["warnings"][index] = apply(entry["warnings"][index], links)
        total += len(found)
    print(f"{total} links {'written' if args.write else 'proposed'}")
    if args.write:
        write_catalogue(catalogue, args.catalogue)
    return 0


if __name__ == "__main__":
    sys.exit(main())

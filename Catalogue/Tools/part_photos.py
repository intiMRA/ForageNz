"""The report's *Part photos* section: which photos point at a part, and what is left to do.

Reads the marks in ``species.json``, the parts no confirmed photo shows from
``docs/part-photo-gaps.json`` (``catalogue-tool --part-gaps``) and the month each photo was taken
from ``docs/photo-months.json`` (``Tools/fetch_photo_months.py``). It only reports; the editor's
part review is where a mark is confirmed (``docs/plans/edible-part-photos.md``).
"""

from __future__ import annotations

import collections
import html
from collections.abc import Iterator
from dataclasses import dataclass
from typing import Any

Entry = dict[str, Any]

FOOD = "food"


@dataclass(frozen=True)
class Mark:
    entry: Entry
    photo: dict[str, Any]
    scope: str
    part: str
    reviewed: bool

    @property
    def window(self) -> list[int]:
        """The months the part is gathered; empty means any time of year."""
        gathered = [self.entry] if self.scope == FOOD else self.entry.get("uses", [])
        for source in gathered:
            if self.scope in (FOOD, source.get("kind")):
                months: list[int] = source.get("months", [])
                return months
        return []


def marks(entries: list[Entry]) -> Iterator[Mark]:
    for entry in entries:
        for photo in entry.get("photos", []):
            for mark in photo.get("marks", []):
                yield Mark(entry, photo, mark["scope"], mark["part"], mark["reviewed"])


def out_of_window(entries: list[Entry], months: dict[str, int]) -> list[Mark]:
    """Marks on photos taken outside the months their part is gathered. Not always wrong: a leaf
    looks the same out of season, an unripe fruit does not."""
    found = []
    for mark in marks(entries):
        month = months.get(mark.photo["fileName"])
        if month and mark.window and month not in mark.window:
            found.append(mark)
    return found


def repeated(entries: list[Entry]) -> list[tuple[Entry, str, str, int]]:
    """Parts one entry's confirmed marks show on several photos."""
    out = []
    for entry in entries:
        shown = collections.Counter(
            {(m.scope, m.part, m.photo["fileName"]) for m in marks([entry]) if m.reviewed}
        )
        parts = collections.Counter((scope, part) for scope, part, _ in shown)
        out += [(entry, scope, part, count) for (scope, part), count in parts.items() if count > 1]
    return out


def unphotographed(entries: list[Entry], gaps: list[dict[str, str]]) -> list[dict[str, str]]:
    """Parts with neither a confirmed photo nor a proposal waiting: the list to stage photos for."""
    waiting = {(m.entry["id"], m.scope, m.part) for m in marks(entries) if not m.reviewed}
    return [gap for gap in gaps if (gap["entry"], gap["scope"], gap["part"]) not in waiting]


def render(
    entries: list[Entry],
    groups: list[tuple[str, str]],
    gaps: list[dict[str, str]],
    months: dict[str, int],
    month_names: list[str],
) -> list[str]:
    """The section, or nothing before any photo carries a mark."""
    every = list(marks(entries))
    if not every:
        return []
    names = {e["id"]: e["commonName"] for e in entries}
    group_of = {e["id"]: e["group"] for e in entries}
    waiting = collections.Counter(m.entry["group"] for m in every if not m.reviewed)
    confirmed = collections.Counter(m.entry["group"] for m in every if m.reviewed)
    missing = collections.defaultdict(list)
    for gap in unphotographed(entries, gaps):
        missing[group_of[gap["entry"]]].append(gap)
    late = out_of_window(entries, months)

    out = [
        '<h2 class="group" id="part-photos">Part photos'
        f"<small>{sum(waiting.values())} tags to review</small></h2>",
        '<p class="lede">Photos that point at a part the page names. A tag reaches the app only '
        "once it is confirmed in the editor (<em>Review parts</em>).</p>",
        *_table(
            ["Group", "To review", "Confirmed", "Parts with no photo"],
            [
                [html.escape(label), waiting[key], confirmed[key], len(missing[key])]
                for key, label in groups
            ],
        ),
    ]
    if late:
        out.append(f"<h3>Taken outside the harvest window ({len(late)})</h3>")
        out.append(
            '<p class="lede">Worth a second look before confirming: the part may be '
            "at another stage. Leaves are often fine.</p>"
        )
        out += _table(
            ["Entry", "Photo", "Part", "Taken", "Gathered"],
            [
                [
                    _link(m.entry["id"], m.entry["commonName"]),
                    f'{html.escape(m.photo["caption"])}<br><code>{html.escape(m.photo["fileName"])}</code>',
                    _part(m.scope, m.part),
                    month_names[months[m.photo["fileName"]] - 1],
                    ", ".join(month_names[month - 1] for month in m.window),
                ]
                for m in late
            ],
        )
    again = repeated(entries)
    if again:
        out.append(f"<h3>One part on several photos ({len(again)})</h3>")
        out += _table(
            ["Entry", "Part", "Photos"],
            [
                [_link(e["id"], e["commonName"]), _part(scope, part), count]
                for e, scope, part, count in again
            ],
        )
    for key, label in groups:
        if missing[key]:
            out.append(
                f"<details><summary>{html.escape(label)}: "
                f"{len(missing[key])} parts with no photo</summary>"
            )
            out += _table(
                ["Entry", "Part"],
                [
                    [_link(g["entry"], names[g["entry"]]), _part(g["scope"], g["part"])]
                    for g in missing[key]
                ],
            )
            out.append("</details>")
    return out


def _link(entry_id: str, name: str) -> str:
    return f'<a href="#e-{html.escape(entry_id)}"><b>{html.escape(name)}</b></a>'


def _part(scope: str, part: str) -> str:
    kind = "" if scope == FOOD else f'<span class="dim">{html.escape(scope)}</span> '
    return kind + html.escape(part)


def _table(headers: list[str], rows: list[list[object]]) -> list[str]:
    """Cells are written as they are, so callers escape catalogue text."""
    head = "".join(f"<th>{h}</th>" for h in headers)
    body = ["<tr>" + "".join(f"<td>{cell}</td>" for cell in row) + "</tr>" for row in rows]
    return [
        f'<div class="scroll"><table><thead><tr>{head}</tr></thead><tbody>',
        *body,
        "</tbody></table></div>",
    ]

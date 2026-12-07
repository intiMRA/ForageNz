"""The citations the app shows, built from the catalogue's working sources.

The catalogue records two things under `sources`: citations (who said it, where, under what
licence) and a working log of how each entry was built, which quotes the owner and names the
tools used. Only citations ship. Each text field carries its own citations, so an entry's
public list is those, in page order, with working wording removed.
"""

from __future__ import annotations

import re
from typing import Any

#: What the app copy carries in place of an entry's `sourcingNote`. The note is a message to the
#: person finishing the entry; the app only asks whether one exists.
SOURCING_NOTE_MARKER = "Text is owed; the note is in the catalogue."

#: Text fields in the order the species page shows them.
TEXT_FIELDS = (
    "summary",
    "habitat",
    "identification",
    "edibleParts",
    "preparation",
    "harvestEthics",
)
USE_FIELDS = ("parts", "method")

#: Wording that belongs to the working log, never to a citation.
INTERNAL = re.compile(
    r"\bowner\b|r\.jina\.ai|subagent|/goal|memory rule|standards check|PDF tool|with a script"
    r"|\bcurl\b|tags stripped|scripted access",
    re.IGNORECASE,
)

_ROUND_PREFIX = re.compile(r"^Owner link round \d\d/\d\d/\d{4}: ")
_ACCESS_ROUTE = re.compile(
    r",?\s*(?:\(?(?:full text )?read (?:via|through) r\.jina\.ai(?:'s copy)?"
    r"(?: and the raw page)?\)?"
    r"|read with plain curl|via r\.jina\.ai|fetched \d\d/\d\d/\d{4} by a cloud subagent)"
)
_PARENTHESES = re.compile(r"\(([^()]*)\)")
_CLAUSE = re.compile(r"[,;] ")
_NOTE = " — "


def _keep_clean(clauses: list[str]) -> list[str]:
    return [clause for clause in clauses if clause.strip() and not INTERNAL.search(clause)]


def _clean_parentheses(text: str) -> str:
    """Drop the internal clauses inside each bracket, and the bracket once it is empty."""

    def replace(match: re.Match[str]) -> str:
        inner = match.group(1)
        if not INTERNAL.search(inner):
            return match.group(0)
        kept = _keep_clean(_CLAUSE.split(inner))
        return f"({', '.join(kept)})" if kept else ""

    return _PARENTHESES.sub(replace, text)


def public_citation(source: str) -> str | None:
    """`source` without working wording, or None when nothing citable is left."""
    text = _ACCESS_ROUTE.sub("", _ROUND_PREFIX.sub("", source))
    head, *notes = _clean_parentheses(text).split(_NOTE)
    kept_notes = []
    for note in notes:
        clauses = _keep_clean(note.split("; "))
        if clauses:
            kept_notes.append("; ".join(clauses))
    result = _NOTE.join([head, *kept_notes])
    result = re.sub(r"\s+([,;)])", r"\1", re.sub(r"\s{2,}", " ", result)).strip()
    if not result or INTERNAL.search(result):
        return None
    return result


def _field_sources(entry: dict[str, Any]) -> list[str]:
    found: list[str] = []
    for name in TEXT_FIELDS:
        field = entry.get(name)
        if isinstance(field, dict):
            found += field.get("sources", [])
    for use in entry.get("uses", []):
        for name in USE_FIELDS:
            field = use.get(name)
            if isinstance(field, dict):
                found += field.get("sources", [])
    return found


def _unique(citations: list[str | None]) -> list[str]:
    return list(dict.fromkeys(citation for citation in citations if citation))


def public_sources(entry: dict[str, Any]) -> list[str]:
    """The entry's citations for the app: its field citations, once each, in page order."""
    return _unique([public_citation(source) for source in _field_sources(entry)])


def public_entry(entry: dict[str, Any]) -> dict[str, Any]:
    """A copy of `entry` as the app ships it: citations only, and no note to the editor."""

    def cleaned(field: Any) -> Any:
        if isinstance(field, dict) and "sources" in field:
            return {**field, "sources": _unique([public_citation(s) for s in field["sources"]])}
        return field

    result = {name: cleaned(value) for name, value in entry.items()}
    if "uses" in entry:
        result["uses"] = [
            {name: cleaned(value) for name, value in use.items()} for use in entry["uses"]
        ]
    result["sources"] = public_sources(entry)
    if entry.get("sourcingNote"):
        result["sourcingNote"] = SOURCING_NOTE_MARKER
    return result

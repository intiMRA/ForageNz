"""What the app's Sources section is built from."""

from __future__ import annotations

import json

import pytest

from public_sources import (
    INTERNAL,
    SOURCING_NOTE_MARKER,
    public_citation,
    public_entry,
    public_sources,
)
from sources import CATALOGUE


@pytest.mark.parametrize(
    ("source", "expected"),
    [
        (
            "Flora of New Zealand vol. IV, 'Urtica' — verbatim",
            "Flora of New Zealand vol. IV, 'Urtica' — verbatim",
        ),
        (
            "Knox 2013, p. 48 (owner's PDF, searched with the PDF tool)",
            "Knox 2013, p. 48",
        ),
        (
            "Knox 2013 (owner's copy, all rights reserved, restated), pp. 4-5",
            "Knox 2013 (all rights reserved, restated), pp. 4-5",
        ),
        (
            "DOC Weeds, 'Broom' (https://doc.nz/x, read via r.jina.ai, restated)",
            "DOC Weeds, 'Broom' (https://doc.nz/x, restated)",
        ),
        (
            "Site, 'Page', https://example.org/a (read through r.jina.ai), retrieved 09/11/2026",
            "Site, 'Page', https://example.org/a, retrieved 09/11/2026",
        ),
        (
            "Blog, 'Dye' — restated; paired on the owner's word 02/12/2026; alum only",
            "Blog, 'Dye' — restated; alum only",
        ),
        ("Owner link round 16/11/2026: Plants For A Future, 'Rhus'", "Plants For A Future, 'Rhus'"),
        (
            "Curly Dock Dyeing, https://example.org/curly-dock/403",
            "Curly Dock Dyeing, https://example.org/curly-dock/403",
        ),
    ],
)
def test_working_wording_is_removed_and_the_citation_kept(source: str, expected: str) -> None:
    assert public_citation(source) == expected


def test_a_line_that_is_only_a_working_note_is_dropped() -> None:
    assert public_citation("Held back pending the owner: PFAF hedges") is None


def test_an_entry_lists_its_field_citations_once_in_page_order() -> None:
    entry = {
        "sources": ["Sweep 01/11/2026: a working line"],
        "identification": {"sources": ["B", "A"], "text": ""},
        "summary": {"sources": ["A"], "text": ""},
        "uses": [{"kind": "dye", "method": {"sources": ["C", "B"], "text": ""}}],
    }
    assert public_sources(entry) == ["A", "B", "C"]


def test_every_catalogue_entry_ships_citations_free_of_working_wording() -> None:
    for entry in json.loads(CATALOGUE.read_text()):
        citations = public_sources(entry)
        assert citations, f"{entry['id']} has no field citation, so the app would show no sources"
        for citation in citations:
            assert not INTERNAL.search(citation), f"{entry['id']}: {citation}"


def test_the_note_to_the_editor_ships_as_a_marker_only() -> None:
    noted = public_entry({"id": "a", "sourcingNote": "Owed a card, which is the owner's to write."})
    assert noted["sourcingNote"] == SOURCING_NOTE_MARKER
    assert "sourcingNote" not in public_entry({"id": "b"})

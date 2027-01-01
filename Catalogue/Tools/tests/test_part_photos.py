"""The part-photo checks: a photo at the wrong stage must not pass as a match."""

from __future__ import annotations

from typing import Any

import part_photos
from fetch_photo_months import observation_ids

GROUPS = [("fruit", "Fruit & berries")]
MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


def mark(part: str, scope: str = "food", reviewed: bool = False) -> dict[str, Any]:
    return {"scope": scope, "part": part, "reviewed": reviewed}


def entry(*photos: list[dict[str, Any]], months: list[int] | None = None) -> dict[str, Any]:
    return {
        "id": "plum",
        "commonName": "Plum",
        "group": "fruit",
        "months": months if months is not None else [1, 2],
        "uses": [{"kind": "dye", "months": [7]}],
        "photos": [
            {"fileName": f"plum-{i}.heic", "caption": "Fruit", "marks": marks}
            for i, marks in enumerate(photos, start=1)
        ],
    }


def test_a_photo_outside_the_parts_own_window_is_flagged() -> None:
    plum = entry([mark("Fruit")], [mark("Bark", scope="dye")])
    assert not part_photos.out_of_window([plum], {"plum-1.heic": 2, "plum-2.heic": 7})
    late = part_photos.out_of_window([plum], {"plum-1.heic": 7, "plum-2.heic": 2})
    assert [m.part for m in late] == ["Fruit", "Bark"]


def test_a_year_round_part_or_an_undated_photo_is_not_flagged() -> None:
    assert not part_photos.out_of_window([entry([mark("Leaves")], months=[])], {"plum-1.heic": 7})
    assert not part_photos.out_of_window([entry([mark("Fruit")])], {})


def test_only_confirmed_marks_count_as_one_part_on_several_photos() -> None:
    assert not part_photos.repeated([entry([mark("Fruit")], [mark("Fruit")])])
    confirmed = mark("Fruit", reviewed=True)
    [(_, scope, part, count)] = part_photos.repeated([entry([confirmed, confirmed], [confirmed])])
    assert (scope, part, count) == ("food", "Fruit", 2)


def test_a_part_with_a_proposal_waiting_needs_no_new_photo() -> None:
    gaps = [
        {"entry": "plum", "scope": "food", "part": "Fruit"},
        {"entry": "plum", "scope": "food", "part": "Kernel"},
    ]
    left = part_photos.unphotographed([entry([mark("Fruit")])], gaps)
    assert [gap["part"] for gap in left] == ["Kernel"]


def test_the_section_appears_with_the_first_mark_and_escapes_its_text() -> None:
    assert part_photos.render([entry([])], GROUPS, [], {}, MONTHS) == []
    page = "\n".join(
        part_photos.render([entry([mark("Fruit <ripe>")])], GROUPS, [], {"plum-1.heic": 7}, MONTHS)
    )
    assert "1 tags to review" in page
    assert "Fruit &lt;ripe&gt;" in page and "<ripe>" not in page
    assert "Fruit &amp; berries" in page


def test_photo_months_are_asked_of_inaturalist_photos_only() -> None:
    def photo(name: str, url: str | None) -> dict[str, Any]:
        return {"fileName": name, "sourceURL": url}

    entries = [
        {
            "photos": [
                photo("a", "https://www.inaturalist.org/observations/12"),
                photo("b", "http://naturewatch.org.nz/observations/34"),
                photo("c", "https://www.nzpcn.org.nz/flora/species/56"),
                photo("d", None),
            ]
        }
    ]
    assert observation_ids(entries) == {"a": "12", "b": "34"}

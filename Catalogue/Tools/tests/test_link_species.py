"""Warnings link each named species once, and never a name that is part of another."""

from __future__ import annotations

from link_species import apply, propose

NAMES = sorted([("Hemlock", "hemlock"), ("Wild carrot", "wild-carrot"), ("Carrot", "carrot"), ("Celery", "celery")],
               key=lambda n: -len(n[0]))


def entry(entry_id: str, name: str, warnings: list[str]) -> dict:
    return {"id": entry_id, "commonName": name, "warnings": warnings}


def test_first_mention_of_each_species_is_linked_once_per_entry() -> None:
    found = propose(entry("fennel", "Wild fennel", ["Hemlock is deadly.", "Check for hemlock again."]), NAMES, set())
    assert found == [(0, 0, 7, "hemlock")]


def test_the_longer_name_wins_and_the_entrys_own_name_is_never_linked() -> None:
    found = propose(entry("water-celery", "Water celery", ["Water celery grows beside wild carrot."]), NAMES, set())
    assert [target for *_, target in found] == ["wild-carrot"]


def test_skipped_pairs_and_existing_links_are_left_alone() -> None:
    warnings = ["Unlike [hemlock](forage-species:hemlock), it smells of celery and hemlock."]
    assert propose(entry("lovage", "Lovage", warnings), NAMES, {("lovage", "celery")}) == []


def test_a_link_keeps_the_words_as_written() -> None:
    assert apply("Young hemlock rosettes.", [(6, 13, "hemlock")]) == "Young [hemlock](forage-species:hemlock) rosettes."

"""The export is the only bridge to the app, so its photo sync must be exact."""

from __future__ import annotations

import json
from pathlib import Path

from export_to_app import copy_if_changed, plan_photos


def write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def test_new_changed_and_removed_photos_are_planned(tmp_path: Path) -> None:
    source, destination = tmp_path / "catalogue", tmp_path / "app"
    write(source / "kept.heic", b"same")
    write(source / "changed.heic", b"new")
    write(source / "added.heic", b"x")
    write(destination / "kept.heic", b"same")
    write(destination / "changed.heic", b"old")
    write(destination / "gone.heic", b"y")
    write(destination / ".DS_Store", b"z")

    plan = plan_photos(source, destination)

    assert plan.copy == ["added.heic", "changed.heic"]
    assert plan.delete == ["gone.heic"], "dotfiles are not catalogue photos and are left alone"


def test_a_missing_app_folder_plans_every_photo(tmp_path: Path) -> None:
    write(tmp_path / "catalogue" / "a.heic", b"a")
    assert plan_photos(tmp_path / "catalogue", tmp_path / "missing").copy == ["a.heic"]


def test_identical_files_are_not_rewritten(tmp_path: Path) -> None:
    write(tmp_path / "a.json", b"{}")
    write(tmp_path / "b.json", b"{}")
    assert not copy_if_changed(tmp_path / "a.json", tmp_path / "b.json", dry_run=False)
    write(tmp_path / "c.json", b"[]")
    assert copy_if_changed(tmp_path / "c.json", tmp_path / "b.json", dry_run=True)
    assert (tmp_path / "b.json").read_bytes() == b"{}", "a dry run changes nothing"


def test_nothing_is_exported_when_the_checks_fail(tmp_path: Path, monkeypatch) -> None:
    import export_to_app

    app = tmp_path / "App"
    (app / "ForageNZ.xcodeproj").mkdir(parents=True)
    monkeypatch.setattr(export_to_app, "run_checks", lambda: False)

    assert export_to_app.main(["--app", str(app)]) == 1
    assert sorted(path.name for path in app.rglob("*")) == ["ForageNZ.xcodeproj"]


def test_a_folder_that_is_not_the_app_is_refused(tmp_path: Path) -> None:
    import export_to_app

    assert export_to_app.export(tmp_path, dry_run=False) == 1
    assert list(tmp_path.iterdir()) == []


def test_export_copies_the_data_and_deletes_dropped_photos(tmp_path: Path, monkeypatch) -> None:
    import export_to_app

    source = tmp_path / "Catalogue"
    write(source / "species.json", b"[]")
    write(source / "SpeciesID.swift", b"enum SpeciesID {}")
    write(source / "Photos" / "new.heic", b"n")
    monkeypatch.setattr(export_to_app, "SPECIES", source / "species.json")
    monkeypatch.setattr(export_to_app, "SPECIES_ID", source / "SpeciesID.swift")
    monkeypatch.setattr(export_to_app, "PHOTOS", source / "Photos")
    app = tmp_path / "App"
    (app / "ForageNZ.xcodeproj").mkdir(parents=True)
    write(app / export_to_app.APP_PHOTOS / "dropped.heic", b"d")

    assert export_to_app.export(app, dry_run=False) == 0

    assert json.loads((app / export_to_app.APP_SPECIES).read_text()) == []
    assert (app / export_to_app.APP_SPECIES_ID).read_bytes() == b"enum SpeciesID {}"
    assert sorted(path.name for path in (app / export_to_app.APP_PHOTOS).iterdir()) == ["new.heic"]


def test_a_hung_step_is_killed_and_reported(capsys) -> None:
    import time

    from export_to_app import run_step

    started = time.monotonic()
    marker = "export-timeout-probe"
    assert not run_step(["sh", "-c", f"echo {marker}; sleep 30"], timeout=1)
    assert time.monotonic() - started < 10, "the step was waited out, not killed"
    assert marker in capsys.readouterr().err, "the last output is shown"


def test_a_failing_step_stops_the_export() -> None:
    from export_to_app import run_step

    assert not run_step(["sh", "-c", "exit 3"], timeout=5)
    assert run_step(["true"], timeout=5)


def test_the_app_copy_carries_citations_and_not_the_working_log(
    tmp_path: Path, monkeypatch
) -> None:
    import export_to_app

    entry = {
        "id": "nettle",
        "summary": {"sources": ["Flora, 'Urtica' (owner's PDF, restated)"], "text": "Stings."},
        "sources": ['Sweep 01/11/2026 (owner /goal "fix it"): summary shortened.'],
    }
    source = tmp_path / "Catalogue"
    write(source / "species.json", json.dumps([entry]).encode())
    write(source / "SpeciesID.swift", b"enum SpeciesID {}")
    (source / "Photos").mkdir()
    monkeypatch.setattr(export_to_app, "SPECIES", source / "species.json")
    monkeypatch.setattr(export_to_app, "SPECIES_ID", source / "SpeciesID.swift")
    monkeypatch.setattr(export_to_app, "PHOTOS", source / "Photos")
    app = tmp_path / "App"
    (app / "ForageNZ.xcodeproj").mkdir(parents=True)

    assert export_to_app.export(app, dry_run=False) == 0
    exported = app / export_to_app.APP_SPECIES
    [shipped] = json.loads(exported.read_text())
    assert shipped["sources"] == ["Flora, 'Urtica' (restated)"]
    assert shipped["summary"] == {"sources": ["Flora, 'Urtica' (restated)"], "text": "Stings."}

    written = exported.stat().st_mtime_ns
    assert export_to_app.export(app, dry_run=False) == 0
    assert exported.stat().st_mtime_ns == written

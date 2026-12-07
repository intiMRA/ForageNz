#!/usr/bin/env python3
"""Copy the finished catalogue into the iOS app — the only link between the two projects.

The catalogue project owns `Data/species.json`, `Data/Photos/` and the generated
`Model/Generated/SpeciesID.swift`. The app ships its own copies of them. This script refreshes
those copies, and refuses to while `catalogue-tool --check` reports a blocking issue, because
the app no longer carries the validation rules itself.

The app's `species.json` is not a byte copy: the catalogue's `sources` hold citations and a
working log, and only the citations ship (see `public_sources.py`).

    python3 Tools/export_to_app.py                 # app checked out at ../App
    python3 Tools/export_to_app.py --app ~/code/ForageNZ-app
    python3 Tools/export_to_app.py --dry-run       # say what would change, change nothing

Run from anywhere; paths resolve from this file.
"""

from __future__ import annotations

import argparse
import filecmp
import json
import os
import shutil
import signal
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

from public_sources import public_entry
from sources import dump_catalogue

CATALOGUE_ROOT = Path(__file__).resolve().parent.parent
SPECIES = CATALOGUE_ROOT / "Data" / "species.json"
PHOTOS = CATALOGUE_ROOT / "Data" / "Photos"
SPECIES_ID = CATALOGUE_ROOT / "Model" / "Generated" / "SpeciesID.swift"

#: Where each piece lands inside the app checkout.
APP_SPECIES = Path("ForageNZ/Catalogue/species.json")
APP_PHOTOS = Path("ForageNZ/Catalogue/Photos")
APP_SPECIES_ID = Path("ForageNZ/Catalogue/Model/Generated/SpeciesID.swift")

#: Ceiling for one `catalogue-tool` step. Measured 05/12/2026: `swift run -q catalogue-tool
#: --check` after deleting `.build` took 11 s, a warm run about 2 s. Five minutes leaves wide
#: headroom for a slower machine; it exists so a hung SwiftPM resolve fails loudly.
CHECK_TIMEOUT_SECONDS = 5 * 60


@dataclass
class PhotoPlan:
    """What syncing the photo folders would do."""

    copy: list[str] = field(default_factory=list)
    delete: list[str] = field(default_factory=list)


def plan_photos(source: Path, destination: Path) -> PhotoPlan:
    """New or changed files are copied; files the catalogue no longer has are deleted."""
    wanted = {
        path.name for path in source.iterdir() if path.is_file() and not path.name.startswith(".")
    }
    present = (
        {
            path.name
            for path in destination.iterdir()
            if path.is_file() and not path.name.startswith(".")
        }
        if destination.is_dir()
        else set()
    )
    plan = PhotoPlan()
    for name in sorted(wanted):
        target = destination / name
        if name not in present or not filecmp.cmp(source / name, target, shallow=False):
            plan.copy.append(name)
    plan.delete = sorted(present - wanted)
    return plan


def run_step(command: list[str], timeout: float) -> bool:
    """Run one check step from the catalogue root. False on failure or timeout."""
    process = subprocess.Popen(
        command,
        cwd=CATALOGUE_ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        start_new_session=True,
    )
    step = " ".join(command)
    try:
        output, _ = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        output, _ = process.communicate()
        tail = "\n".join((output or "").splitlines()[-10:])
        print(
            f"{step} did not finish within {timeout} s — nothing exported. Last output:\n{tail}",
            file=sys.stderr,
        )
        return False
    print(output, end="")
    if process.returncode != 0:
        print(f"{step} failed — nothing exported.", file=sys.stderr)
        return False
    return True


def run_checks() -> bool:
    """Normalise, then check. False when anything blocks."""
    return all(
        run_step(["swift", "run", "-q", "catalogue-tool", flag], CHECK_TIMEOUT_SECONDS)
        for flag in ("--normalise", "--check")
    )


def copy_if_changed(source: Path, target: Path, dry_run: bool) -> bool:
    if target.exists() and filecmp.cmp(source, target, shallow=False):
        return False
    if not dry_run:
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
    return True


def write_if_changed(text: str, target: Path, dry_run: bool) -> bool:
    if target.exists() and target.read_text() == text:
        return False
    if not dry_run:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)
    return True


def app_catalogue(source: Path) -> str:
    """The catalogue as the app ships it: the same entries, their sources cut to citations."""
    return dump_catalogue([public_entry(entry) for entry in json.loads(source.read_text())])


def export(app: Path, dry_run: bool) -> int:
    if not (app / "ForageNZ.xcodeproj").is_dir():
        print(
            f"{app} does not look like the app checkout (no ForageNZ.xcodeproj).", file=sys.stderr
        )
        return 1
    changed = []
    if write_if_changed(app_catalogue(SPECIES), app / APP_SPECIES, dry_run):
        changed.append(str(APP_SPECIES))
    if copy_if_changed(SPECIES_ID, app / APP_SPECIES_ID, dry_run):
        changed.append(str(APP_SPECIES_ID))

    plan = plan_photos(PHOTOS, app / APP_PHOTOS)
    if not dry_run:
        (app / APP_PHOTOS).mkdir(parents=True, exist_ok=True)
        for name in plan.copy:
            shutil.copy2(PHOTOS / name, app / APP_PHOTOS / name)
        for name in plan.delete:
            (app / APP_PHOTOS / name).unlink()

    verb = "Would update" if dry_run else "Updated"
    summary = ", ".join(changed) or "no data files"
    print(f"{verb}: {summary}; photos added {len(plan.copy)}, removed {len(plan.delete)}")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "--app", type=Path, default=CATALOGUE_ROOT.parent / "App", help="the app checkout"
    )
    parser.add_argument("--dry-run", action="store_true", help="report what would change")
    args = parser.parse_args(argv)
    if not run_checks():
        return 1
    return export(args.app.expanduser().resolve(), args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())

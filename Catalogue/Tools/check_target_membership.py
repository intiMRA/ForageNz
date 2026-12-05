#!/usr/bin/env python3
"""Catch the one hazard of compiling the catalogue model two ways.

`Model/` is built both by SwiftPM (for `catalogue-tool` and the fast model tests) and by Xcode
(as source files of CatalogueEditor). SwiftPM finds sources by globbing the directory; Xcode
only compiles what a target's build phase lists. Add a file and forget the membership and
`swift test` goes green while the editor fails to build.

Reads the project through `plutil`, so it works whatever plist flavour Xcode last wrote.
Run it from the catalogue root, or let `Tools/tests/test_target_membership.py` run it.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path
from typing import Any

MODEL_DIR = Path("Model")
PROJECT = Path("CatalogueEditor.xcodeproj/project.pbxproj")
#: Every target that has to compile the model.
EXPECTED_TARGETS = 1


def load_project() -> dict[str, Any]:
    # plutil converts the project in well under a second; 60 s only guards against a hang.
    output = subprocess.check_output(
        ["plutil", "-convert", "json", "-o", "-", str(PROJECT)], timeout=60
    )
    project: dict[str, Any] = json.loads(output)
    return project


def file_paths(objects: dict[str, Any]) -> dict[str, str]:
    """Each file reference's path relative to the project directory."""
    parent = {child: key for key, value in objects.items() for child in value.get("children", [])}

    def path_of(key: str) -> str:
        parts, current = [], key
        while current in objects:
            if objects[current].get("path"):
                parts.append(objects[current]["path"])
            current = parent.get(current, "")
        return os.path.normpath("/".join(reversed(parts)))

    return {
        key: path_of(key)
        for key, value in objects.items()
        if value.get("isa") == "PBXFileReference"
    }


def find_drift() -> list[str]:
    if not MODEL_DIR.is_dir() or not PROJECT.is_file():
        return [f"run me from the catalogue root: {MODEL_DIR} or {PROJECT} is missing"]

    objects = load_project()["objects"]
    paths = file_paths(objects)
    compiled_by: dict[str, int] = {}
    for value in objects.values():
        if value.get("isa") != "PBXSourcesBuildPhase":
            continue
        for build in value.get("files", []):
            ref = objects[build].get("fileRef")
            if ref in paths:
                compiled_by[paths[ref]] = compiled_by.get(paths[ref], 0) + 1

    on_disk = {str(path) for path in MODEL_DIR.rglob("*.swift")}
    problems = []
    for path in sorted(on_disk):
        count = compiled_by.get(path, 0)
        if count == 0:
            problems.append(f"{path} is on disk but no target compiles it")
        elif count != EXPECTED_TARGETS:
            problems.append(f"{path} is compiled by {count} target(s), expected {EXPECTED_TARGETS}")
    for path in sorted(set(paths.values())):
        if path.startswith(f"{MODEL_DIR}/") and path.endswith(".swift") and path not in on_disk:
            problems.append(f"{path} is in the project but not on disk")
    return problems


def main() -> int:
    problems = find_drift()
    for problem in problems:
        print(f"target membership: {problem}", file=sys.stderr)
    if problems:
        print(
            "\nAdd the file to CatalogueEditor in Xcode's File Inspector,"
            "\nor remove it from the project if it is gone.",
            file=sys.stderr,
        )
        return 1
    print("target membership: every model source is compiled by the editor")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

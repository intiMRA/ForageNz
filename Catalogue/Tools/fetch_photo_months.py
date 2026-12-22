#!/usr/bin/env python3
"""Record the month each catalogue photo was taken, for the report's part-photo checks.

A part tag on a photo taken outside the months the part is gathered is worth a second look: it
may show the part at another stage. The catalogue keeps only each photo's observation address, so
the month is read from iNaturalist and kept in ``docs/photo-months.json``, by file name. Months
already recorded are kept, so a later run asks only about new photos.

    .venv/bin/python Tools/fetch_photo_months.py
"""

from __future__ import annotations

import json
import re
import sys
import time
from typing import Any

from sources import CATALOGUE, COURTESY_DELAY, Source, SourceError, results_of

MONTHS = CATALOGUE.parent.parent / "docs" / "photo-months.json"
#: The most ids one iNaturalist request returns.
BATCH = 200
# NatureWatch NZ became part of iNaturalist and kept its observation numbers.
OBSERVATION = re.compile(r"(?:inaturalist\.(?:org|nz)|naturewatch\.org\.nz)/observations/(\d+)")


def observation_ids(entries: list[dict[str, Any]]) -> dict[str, str]:
    """Each photo's observation id, by file name; photos from elsewhere are left out."""
    found = {}
    for entry in entries:
        for photo in entry["photos"]:
            if match := OBSERVATION.search(photo.get("sourceURL") or ""):
                found[photo["fileName"]] = match.group(1)
    return found


def months_of(ids: list[str]) -> dict[str, int]:
    """Month observed, by observation id. One with no date, or since deleted, is left out."""
    results = results_of(Source.INAT_OBSERVATIONS, {"id": ",".join(ids), "per_page": BATCH})
    return {
        str(result["id"]): result["observed_on_details"]["month"]
        for result in results
        if result.get("observed_on_details")
    }


def main() -> int:
    wanted = observation_ids(json.loads(CATALOGUE.read_text()))
    known: dict[str, int] = json.loads(MONTHS.read_text()) if MONTHS.exists() else {}
    # A photo that has left the catalogue takes its month with it.
    months = {name: month for name, month in known.items() if name in wanted}
    missing = sorted({wanted[name] for name in wanted if name not in months})
    status = 0
    for start in range(0, len(missing), BATCH):
        try:
            found = months_of(missing[start : start + BATCH])
        except SourceError as error:
            print(f"iNaturalist: {error}", file=sys.stderr)
            status = 1
            break
        months.update({name: found[id_] for name, id_ in wanted.items() if id_ in found})
        time.sleep(COURTESY_DELAY)
    MONTHS.write_text(json.dumps(months, indent=1, sort_keys=True) + "\n")
    print(f"{len(months)} of {len(wanted)} iNaturalist photos have a month")
    return status


if __name__ == "__main__":
    raise SystemExit(main())

Identification photos, one directory for the whole catalogue.

Files are named `<species-id>-<n>.heic` and referenced by name from `species.json`.
The master copy lives in the catalogue project (`Data/Photos/`); the iOS app's copy is
written by `Tools/export_to_app.py` and should not be edited by hand.

Add photos through the CatalogueEditor rather than by hand: it downscales to 1400px,
re-encodes as HEIC, and records the caption and credit that the licence and the app both
require. They ship inside the app, so `PhotoAuditTests` enforces a per-photo ceiling and a
total budget; `swift run catalogue-tool --photos` reports the current usage.

# ForageNZ

An offline field guide to wild food in Aotearoa — what's in season, how to identify it,
and, just as importantly, what will hurt you.

The repository holds two independent projects that share no files:

- [`App/`](App/README.md) — the iOS app (`App/ForageNZ.xcodeproj`).
- [`Catalogue/`](Catalogue/README.md) — the species data and photos, the macOS Catalogue Editor
  (`Catalogue/CatalogueEditor.xcodeproj`) and the catalogue tools.

Content moves one way, from the catalogue into the app, with the Catalogue Editor's Export (or `catalogue-tool --export`).
Each folder can be lifted into its own repository as it stands.

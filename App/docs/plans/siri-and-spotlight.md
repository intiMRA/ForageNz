# Plan: Siri, Shortcuts and Spotlight

Status: proposal for the owner's review (15/12/2026). Nothing built. From
`App/WWDC26-IDEAS.md` (App Intents).

## Goal

- Spotlight finds species by common, Māori or scientific name and opens the page.
- "What's in season in ForageNZ" (Siri / Shortcuts) opens the In season tab, or answers with
  a short list.
- "Open hemlock in ForageNZ" opens a species page.

All offline: everything comes from the bundled catalogue.

## Design

- `SpeciesEntity: AppEntity, IndexedEntity` with id, common name, Māori name, scientific
  name, caution and group. An `EntityStringQuery` searches the catalogue the same way the
  field guide search does. Indexed with `CSSearchableIndex` on launch when the catalogue
  version changes.
- Intents:
  - `OpenSpeciesIntent` (opens the app at the page through the router).
  - `InSeasonIntent` (optional month; returns names as a snippet and opens the tab).
  - `OpenSafetyIntent` (opens the Safety tab).
- `AppShortcutsProvider` with phrases for the three.
- Spoken and snippet output never states that something is safe or edible. The snippet for a
  species shows its caution level; for do-not-eat entries it says "Do not eat" first.
- Tests: AppIntentsTesting for each intent, plus a unit test that the entity query finds
  every entry by each of its names.

## Order of work

1. Entity, query and Spotlight index.
2. Open species / open safety intents.
3. In season intent and its snippet.
4. Shortcuts phrases, tests.

## Questions for the owner

- Should Siri read the in-season list out loud, or only open the tab (proposal: open the tab,
  and show the list as a snippet without reading caution-level species aloud)?

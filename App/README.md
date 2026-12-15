# ForageNZ

An offline field guide to wild food in Aotearoa — what's in season, how to identify it,
and, just as importantly, what will hurt you.

This is the iOS app. Its catalogue data (`ForageNZ/Catalogue/species.json`, `Photos/`,
`Model/Generated/SpeciesID.swift`) is a copy exported from the catalogue project (`../Catalogue`,
the editor's Export or `catalogue-tool --export`) — edit the catalogue there, not here.

## Why it's shaped this way

**Offline first.** Foraging happens in gullies and on coastlines with no signal, so the
catalogue ships in the app bundle rather than being fetched. `SpeciesRepository` is a
protocol with a bundled implementation; a remote-refresh implementation can be added behind
it later without touching callers.

**It never claims to identify anything.** The app describes what to check — it does not tell
you what a plant is. Every entry that has a dangerous lookalike carries a field-checkable
difference (`Lookalike.howToTell`), not a general warning. Species that exist only to be
avoided (tutu, death cap, karaka) are first-class entries with `caution: doNotEat`, so the
guide teaches avoidance rather than only collection.

**Safety data is tested, not just written.** `CatalogueTests` fails the build if a deadly
lookalike is marked straightforward, a do-not-eat entry lists edible parts, a lookalike has
no distinguishing check, or a native species ships without harvesting guidance.

## Structure

| Path | What's in it |
|---|---|
| `ForageNZ/Catalogue/Model/` | The app's copy of the catalogue model (`ForageSpecies`, `ForageMonth`, `ForageGroup`/`ForageOrigin`, `Habitat`, `CautionLevel`, `Lookalike`, `Recipe`), `CatalogueFile` for loading and `LandStatusMap`. Plain source files in the app target, so the labels reach the String Catalog and the artwork the asset catalog. The catalogue project keeps its own copy with the editing and validation code; `Generated/SpeciesID.swift` comes from its export. |
| `ForageNZ/Components/CatalogueArtwork.swift` | Classification to drawing, the counterpart of `CautionPalette` for colour. It uses the `ImageResource` symbols Xcode generates from `SharedResources/Catalogue.xcassets`. |
| `ForageNZ/ForageNZApp.swift`, `RootView.swift` | App entry and the tab shell, which owns catalogue loading. |
| `ForageNZ/Catalogue/` | `species.json` and `Photos/` (exported from the catalogue project — don't edit here), `SpeciesRepository` (protocol + bundled actor), `SpeciesStore` (`@Observable @MainActor`). |
| `ForageNZ/InSeason/` | What's worth looking for this month. |
| `ForageNZ/FieldGuide/` | Searchable catalogue with group + origin filters, and the species detail screen. |
| `ForageNZ/Safety/` | Ground rules, the do-not-eat list, and species with deadly lookalikes. |
| `ForageNZ/UserData/` | The SwiftData store for the user's own data: the `@Model` types, `SwiftDataUserDataRepository` (a `@ModelActor`), the repository protocols and snapshots, and the iCloud setting. See *Lists and finds*. |
| `ForageNZ/Lists/` | The Lists tab, a list's page (laid out and filtered like the field guide), and the bookmark menu on every species card. |
| `ForageNZ/Finds/` | The Map tab: finds on a MapKit map, the card under a selected pin, the species picker, and the list fallback for when map tiles can't load. |
| `ForageNZ/WhereYouAre/` | Offline land-status lookup: the bundled DOC raster, a one-shot location fix, and the Safety-tab section that reports it. |
| `ForageNZ/Widget/`, `ForageNZWidget/` | The in-season widget. The app writes a small snapshot (species with a season that someone eats, plus 240 px thumbnails) into the `group.nz.co.intialbuquerque.ForageNZ` App Group whenever the catalogue changes (`InSeasonSnapshotWriter`), because the widget cannot load the 11 MB catalogue within its memory budget. `InSeasonSnapshot` and `WidgetLink` (`forage://in-season`, `forage://species/<id>`, opened by `RootView`) are compiled into both targets; the widget target also compiles `ForageMonth`, `CautionLevel`, `SpeciesID`, `CautionPalette`, `Layout` and `Colors.xcassets`. |
| `ForageNZ/Components/` | Shared UI: `SpeciesRow`, `SpeciesRowButton`, `CautionBadge`, `CautionPalette`, `HabitatChips`, `Layout`, and `Colors.xcassets`, the caution colours. |
| `ForageNZ/Navigation/` | `Destination`, the `@CasePathable` enum of everywhere a screen can go, and `Router`, which owns one stack's `path`. There is a router per tab, injected into that tab's subtree. Screens never hold a `NavigationLink` — a row is a `Button` that calls `router.push(.species(id))`, so the route is state something can read and drive. |
| `ForageNZ/Dependencies/` | The `DependencyKey`s for the repositories, the location provider and the clock.  |
| `ForageNZ/SharedResources/` | `Assets.xcassets` and `Catalogue.xcassets` — the 20 classification drawings (habitat ×8, group ×6, biostatus ×3, lookalike ×3), in the app target. Image sets are flat, not folder-namespaced, so the generated symbol is `Image(.shore)`: rename a set and the build breaks, which is the point. |
| `ForageNZ/Resources/` | `Localizable.xcstrings`, the iOS app's String Catalog. |
| `ForageNZTests/` | Swift Testing: store filtering and shipped-catalogue integrity. |
| `ForageNZUITests/` | XCUITest: tab navigation, origin filtering end-to-end, species detail, safety list. |

Grouped by feature rather than by layer, matching the other apps in this folder.

## Where you are — the offline land-status map

The guide says pikopiko needs a DOC permit and that karengo beds may sit inside a marine
reserve. It could not say whether *you* were standing in one. `Tools/build_land_status.py`
bakes DOC's two public layers into a bitmap small enough to ship:

```bash
.venv/bin/python Tools/build_land_status.py                  # fetch, rasterise, verify, report size
.venv/bin/python Tools/build_land_status.py --degrees 0.005  # coarser grid, smaller file
```

It writes `ForageNZ/Catalogue/land-status.png` (**237 KB** for the whole country, a small share
of the app download) plus `land-status.json` describing the grid. `LandStatusMap` reads them and
answers a coordinate in constant time, entirely offline.

Deliberate trade-offs:

- **A raster, not polygons.** Generalised GeoJSON was ~3.4 MB and needed point-in-polygon over
  11,000 shapes. One pixel read is simpler and honestly approximate.
- **~280 m per pixel.** Enough to say "stop and check", not enough to place a boundary.
- **Two bits per pixel in memory.** The decoded 8-bit form is ~29 MB; packed it is ~7 MB.
- **Holes are not modelled**, so it over-reports conservation land. That is the safe direction.
- **Never green.** `LandStatus.tintColor` has no `cautionSafe` case: the map knows two
  restrictions and nothing about private land, rāhui or council bylaws, so no state of the UI
  says yes. The Safety section's wording is hedged in every branch, on purpose.
- **A wrong map fails loudly.** Xcode re-encodes bundled PNGs and ImageIO colour-matches on
  decode; either could re-map values or flip an axis, and an upside-down map answers every
  query confidently and wrongly. `LandStatusMap.groundTruth` holds six places whose status is
  not in doubt — two national parks, Poor Knights (reserve only), Goat Island (both flags),
  and two city centres. The builder checks them **before** it writes anything and exits
  non-zero if any fail, the Swift tests check them against the shipped file, and
  `BundledLandStatusRepository` refuses to serve a map that fails them.

  Both flags need their own point. An earlier version compared only the conservation bit,
  which left the marine-reserve bit — the one carrying the absolute prohibition — verified by
  nothing, and compared `value & expected`, which is vacuously true for the two points
  expected to be unrestricted. Half the smoke test could not fail. Both are now whole-value
  comparisons.
- **Unexpected pixel values are rejected, not masked.** Folding a stray 255 into the low two
  bits would read as "conservation land AND marine reserve" — a plausible answer from a
  corrupted raster, and invisible everywhere except the six ground-truth pixels.

Location is taken once, on request, and never leaves the device.

## Lists and finds — the user's own data

The catalogue is read-only, bundled and checked at build time. Lists and finds are the opposite:
mutable and per user, so they get their own store (SwiftData) and never enter the repo.

- **Two stores, one boundary.** `SpeciesListsRepository` and `FindsRepository` are protocols over
  `Sendable` snapshots; the `@Model` classes never leave `SwiftDataUserDataRepository`. Stores
  (`ListsStore`, `FindsStore`) read them through the dependency context, like the catalogue.
- **Species are stored as raw strings.** A species can leave the catalogue after someone listed
  it. The row still loads; the list's page shows it under "No longer in the guide" and offers to
  remove it, and a find for it keeps its pin but opens nothing. Writes go through `SpeciesID`.
- **A store that won't open never crashes the app.** `UnavailableUserDataRepository` takes over and
  every screen says lists and finds are unavailable; the field guide is unaffected.
- **iCloud is opt-in.** Off by default; the setting is read when the store opens at launch, so it
  applies the next time the app opens. The models are CloudKit-shaped (defaults everywhere,
  optional relationships, no unique constraints). Real sync has to be checked on a device.
- **Foraging spots are private.** Coordinates are never logged. The map tiles come from Apple, so
  the finds can also be read as a list without a signal.
- **UI tests run in memory** (`-UserDataInMemory`), so they never touch real lists or finds.

## Search

One rule: **a model may read the user's words, never write the guide's.** Search returns catalogue
rows; nothing answers "can I eat this?". The plan is `docs/plans/ai-search.md`.

- **Search reads words, not prose** (`SpeciesSearch`). Macrons, case and hyphens fold away
  ("kanuka" finds kānuka), names outrank the summary, which outranks the identification and habitat
  text, and words match at the start of a word (inside a name, ranked last). Words that are the
  guide's own labels act as filters: "fungi march", "native fruit", "coast", "in season". A test
  holds every such word to a label the app already shows. Habitat synonyms ("stream" → wetland,
  "paddock" → grassland) are the owner-approved list in `Vocabulary.habitatSynonyms`, taken from
  the words `Tools/classify_habitats.py` reads; add one only with the owner's approval. An entry named by the whole query is always found, so
  "bush lawyer" is not read as forest. The line under the search box says which words became
  filters.
- **Plain words, on the device** (`PlainWordsSearch`). In the Field guide, where Apple's model
  can run, a query longer than four characters or a search that found nothing offers a "Search in plain words" button, which asks Apple's on-device model to read it
  into a `SearchReading` — enum cases and the user's own words, nothing else; a word the query does
  not contain is dropped — which becomes an ordinary search. No Private Cloud Compute, no network. A
  wrong reading is a search miss. It needs Apple Intelligence and does not run in the simulator.

## Fixed values

Every closed set in the catalogue lives in `ForageNZ/Catalogue/Model/`, as a `String`-raw-value
enum unless noted. They are closed on purpose: a typo fails to decode, so `species.json` cannot
carry a group or a caution level the app has never heard of, and a `switch` over one is
exhaustive — adding a case is a compile error everywhere it matters rather than a silent
default. The raw value is what the JSON stores; the display name is what the UI shows, and
changing it is a UI change with no migration.

Display names are `LocalizedStringResource`, so they reach the String Catalog. Icons are drawn
artwork resolved in `CatalogueArtwork.swift`, not SF Symbols — `CautionLevel` is the one
classification with no drawing and still uses a symbol.

**`ForageGroup`** — what sort of thing it is, for browsing and cooking. Drives the Field
Guide filter and the row icon. Deliberately neutral about edibility: the death cap's group is
`fungi`, and it is not food.

| Raw value | Display name | Image set |
|---|---|---|
| `greens` | Greens & leaves | `greens` |
| `herbs` | Herbs & flavour | `herbs` |
| `fruit` | Fruit & berries | `fruits` |
| `fungi` | Fungi | `fungi` |
| `seaweed` | Seaweed | `seaweed` |
| `nuts` | Nuts & seeds | `nuts` |
| `useful` | Useful plants | none yet — a system `leaf` symbol, marked needs-design |

**`ForageOrigin`** — where the species sits relative to Aotearoa's own flora, which decides how
freely it can be taken. `isIndigenous` is `endemic || native`, kept as one predicate so the
validation rules and the editor cannot drift apart on it.

| Raw value | Display name | Harvest guidance |
|---|---|---|
| `endemic` | Endemic | Found nowhere else on Earth. Take the least you need; DOC permit on conservation land |
| `native` | Native | Take sparingly; DOC permit on conservation land |
| `introduced` | Introduced | Naturalised and not a pest. Harvest reasonably |
| `pest` | Weed / pest | Harvest as much as you like — you are helping |

**`CautionLevel`** — the most prominent attribute in the UI, and the one the safety tests are
built around.

| Raw value | Display name | Short | Means |
|---|---|---|---|
| `straightforward` | Straightforward | OK | A careful beginner can identify it, and is unharmed if they get it wrong |
| `careRequired` | Care required | Care | Has toxic lookalikes, or needs processing before it is safe |
| `doNotEat` | Do not eat | Danger | Listed so it can be recognised and avoided |
| `psychoactive` | Psychoactive | Psychoactive | Not poisonous, but its active compounds are controlled drugs |

`isHarvestable` is false for the last two and true for the first two. Every screen that asks
"is this food?" asks that, not `!= .doNotEat`: the two reasons not to take something differ in
kind, but no list of what to pick this month cares which one applies. The validation rules for
`psychoactive` are `doNotEat`'s — it must claim no edible parts, and it must carry a warning,
which is where the legal status goes.

**`LookalikeRisk`** — how bad it is to confuse a species with its double. `Comparable`, so
`highestLookalikeRisk` is `max()` and the ordering is the type's, not a caller's.

| Raw value | Display name | Rank |
|---|---|---|
| `deadly` | Deadly | highest |
| `toxic` | Toxic | |
| `psychoactive` | Psychoactive | |
| `unpalatable` | Unpalatable | |
| `edible` | Edible | lowest |

The risk describes the species the card *names*, not the pair — a confusable pair is carded
from both sides, and without `edible` the reverse card had to repeat the dangerous entry's own
risk, so hemlock's page told the reader that wild fennel was deadly. `psychoactive` and
`edible` are the two cases that only exist because of that. A test
(`lookalikeRiskMatchesItsEntry`) holds every card to the caution on the page it opens.

**`Habitat`** — where it grows, as a filterable classification beside the habitat prose. A case
names a **place**, and so does its label: never a thing found in it, a piece of infrastructure
or a land use. A roadside is not a habitat (`disturbed` ground is), and neither is a garden
(`urban` is). Display names read "<habitat> & <example>", never the example alone.
Deliberately coarse — see step 7 of the playbook.

| Raw value | Display name | Chip | Image set |
|---|---|---|---|
| `coastal` | Coast & shore | Coast | `shore` |
| `forest` | Forest & bush | Forest | `forest` |
| `shrubland` | Shrubland & hedgerow | Shrubland | `shrubland` |
| `grassland` | Grassland & pasture | Grassland | `grassland` |
| `wetland` | Wetland & riverbank | Wetland | `wetland` |
| `alpine` | Alpine & tussock | Alpine | `alpine` |
| `urban` | Urban & gardens | Urban | `urban` |
| `disturbed` | Disturbed & waste ground | Disturbed ground | `disturbed` |

Empty means **unclassified**, never "grows nowhere". Of 329 entries, 180 are classified, 101
have no habitat prose to classify from, and 48 have prose that is really a distribution
section. Unclassified is an advisory, never blocking.

**`ForageMonth`** — `Int` raw value, 1–12, January to December. Southern-hemisphere seasons, so
a window routinely wraps the new year and `seasonDescription` treats the calendar as circular
("Nov – Feb", not "Jan, Feb, Nov, Dec"). An **empty** month list means year-round, not unknown.

**`LandStatus`** — an `OptionSet` over `UInt8`, not an enum, because the two can hold at once.

| Value | Bit | Means |
|---|---|---|
| — | `0` | No restriction recorded |
| `conservation` | `1` | DOC public conservation land — harvesting needs a permit |
| `marineReserve` | `2` | Marine reserve — no taking of anything, ever |

**`ValidationField`** — the part of an entry an issue points at: `id`, `commonName`,
`scientificName`, `summary`, `habitat`, `habitats`, `identification`, `edibleParts`,
`preparation`, `caution`, `months`, `lookalikes`, `warnings`, `harvestEthics`, `sources`,
`sourcingNote`, `recipes`, `photos`. An enum rather than a string so the editor's tab-ownership `switch` is
exhaustive: a field no tab claims is a compile error, not an issue the editor silently never
shows. **`ValidationIssue.Severity`** is `blocking` (fails the build) or `advisory`.

**`SpeciesID`** — generated, one case per entry, described in the next section.

### Fixed values that are not enums

| Constant | Value | Why it is fixed |
|---|---|---|
| `ForageSpecies.noEdibleParts` | `"None."` | The one accepted way for a do-not-eat entry to say it has no edible parts. Matched exactly, never as a substring — "Leaves (none for children)" must not pass |
| `CataloguePhotos.maximumPixelSize` | `1000` | Longest edge, sized against what the app draws: the detail strip decodes at 720, thumbnails at 360, and nothing zooms. **This is the lever that makes full coverage fit** — 1,366 photos measure ~154 MB here against ~230 MB at the old 1400. Measure, don't extrapolate: HEIC does not shrink with pixel area (1000 px is 0.68× of 1400, not 0.51×) |
| `CataloguePhotos.compressionQuality` | `0.62` | HEIC quality |
| `CataloguePhotos.maximumBytesPerPhoto` | `220_000` | A photo over this has been mis-encoded. A defect detector, not a size lever — left at 220 KB when the pixel size dropped, so the already-shipped 1400 px photos are not flagged |
| `CataloguePhotos.recommendedCount` | 4, or 6 with a deadly lookalike | There is no signal in a gully, so the embedded photos are all the user gets |
| `CataloguePhotos.imageExtensions` | heic, heif, jpg, jpeg, png, webp | One definition, so orphan detection and the evaluation sets cannot disagree about whether a `.webp` is a photo |
| `CataloguePhotos.directoryName` | `Photos` | |
| `CatalogueLocator.relativePath` | `ForageNZ/Catalogue/species.json` | |
| `LandStatusMap.shippedResourceName` | `land-status` | `<name>.png` and `<name>.json` |
| `LandStatusMap.approximateResolutionMetres` | `300` | The builder emits ≈278 m; "about 300 m" is honest where "278 m" implies precision the raster lacks |

### What is deliberately *not* a fixed set

Prose is prose. `summary`, `habitat`, `identification`, `edibleParts`, `preparation` and
`harvestEthics` are `SourcedText`; `Lookalike.howToTell`, `Recipe.title`/`method`,
`SpeciesPhoto.caption` and `sources` are free text. The recurring temptation is `warnings`,
and the numbers answer it: there are 104 warnings across 56 entries and **103 of them are
distinct**. There is no closed set hiding inside them — the text *is* the safety content, and
an enum in its place would delete it. A `kind` alongside the text is a different proposal and
a reasonable one; replacing the text is not.

## Species are compile-time values

`SpeciesID` (`ForageNZ/Catalogue/Model/Generated/SpeciesID.swift`) has
one case per catalogue entry and is **generated, never edited** — the catalogue project
generates it and its export copies it here with `species.json`. `CatalogueTests` fails unless
the enum and the bundled catalogue are exactly the same set.

What that buys:

- **A lookalike can only name a species that has a page.** `Lookalike.entry` is a `SpeciesID`,
  so `species.json` naming an unknown species fails to decode and the build fails with it. No
  string matching, nothing to drift.
- **One factory, dumb views.** `SpeciesModelFactory` is a protocol; `CatalogueSpeciesModelFactory`
  is injected through `@Environment(\.speciesModels)` and returns plain models —
  `InfoPageModel`, `ListingRowModel`, `LookalikeCardModel`. Screens ask for a model and build
  the view: `SpeciesRow(model:)`, `LookalikeCardView(model:)`, `SpeciesDetailView(model:)`. The
  models are `Equatable`, so `SpeciesModelFactoryTests` checks the factory without rendering.
- **One route.** Every `NavigationStack` installs `speciesDestination()`, which switches over
  `Destination` — and `Destination.species(SpeciesID)` is its only case, so the compiler names
  every place that has to handle a new kind of page. Nothing else pushes a species page.

The cost is a workflow step in the editor: add a species → save (the enum is rewritten and the
status bar says so) → **rebuild** → only then can the new species be chosen as a lookalike's
page. That is what compile-time ids mean.

## Localisation

UI strings live in `ForageNZ/Resources/Localizable.xcstrings`, a String Catalog with English as
the source language. Every `Text("…")` and `LocalizedStringKey` in the app is extracted by the
compiler at build time (`SWIFT_EMIT_LOC_STRINGS`), so there is nothing to register by hand —
write the English in the view and it appears in the catalog. Xcode writes the catalog for you
when you build in the IDE; a terminal build does not, so:

```sh
xcodebuild build -project ForageNZ.xcodeproj -scheme ForageNZ -destination '…'
.venv/bin/python Tools/sync_string_catalog.py      # merge the build's extracted strings into the catalog
```

The sync adds new keys, never touches an existing entry or translation, and lists keys the code
no longer uses so they can be removed deliberately. Only the iOS app's strings go in — the
macOS editor is a developer tool and stays English.

**What is not localised by this:** the catalogue. `species.json` is content, not UI — an entry's
identification text in te reo Māori is a second catalogue, authored and verified separately,
not a translation of a key. That is a real piece of work and a separate decision; the UI
catalog is the prerequisite for it, not a substitute.

To add a language, add it to the catalog in Xcode (Editor → Add Language) and translate; `mi`
(te reo Māori) is the obvious first.

## Dependencies

`DesignLibrary` (`github.com/intiMRA/Desing-Library-SPM`, branch **`foraging-app`**) for
`CommonPadding` spacing tokens. That branch also builds for macOS, so the catalogue's editor uses
the same tokens; the project is pinned to it so library changes can be verified from here as
they land. Move the pin back to `main` once
the branch is merged. It ships no typography or public colour tokens, so text uses SwiftUI semantic
Dynamic Type styles and the caution palette is defined as asset-catalog colour sets
(`cautionSafe` / `cautionCare` / `cautionDanger`).

**`swift-dependencies`** (Point-Free, 1.17.1) carries the app's three injectable collaborators —
`\.speciesRepository`, `\.landStatusRepository`, `\.locationProvider` — plus its built-in
`\.date`, which is what lets a test put the In Season screen in February. Keys are declared in
`ForageNZ/Dependencies/`, each with a `liveValue` and no `testValue` on purpose: a test that
reaches a dependency it has not overridden gets a loud failure instead of the real bundle.

**`swift-navigation`** (Point-Free) supplies `@CasePathable`, so a `Destination` enum can drive
presentation directly — `sheet(item: $destination.adding)` rather than a `Bool` beside its
payload. **Pinned to exactly 2.7.0**, which is not tidiness: from 2.8.0 the library moved its
features behind SwiftPM *traits*, and `CasePaths` is not on by default. Trait selection exists
only in a package manifest — `enabledTraits` appears nowhere in Xcode's own frameworks — so an
Xcode project cannot switch it on, and `@CasePathable` simply does not resolve on 2.8.0+. Revisit
if Xcode gains trait support.

Both use macros, so a command-line build needs `-skipMacroValidation` (see *Building*); Xcode
asks once and remembers. They bring the graph from two pins to thirteen, `swift-syntax` included
— that is the cost, and it lands on clean builds.

`NetworkLayerSPM` is deliberately **not** a dependency — v1 makes no network calls. That still
holds with the land-status map: the boundaries ship in the bundle and `CoreLocation` reads the
GPS, so the whole feature works with the radio off.

**One exception: photo suggestions.** The first time someone opens "Suggest from a photo" the
app offers a one-time download (about 478 MB) of the two image models from this repo's GitHub
release `identifier-models-v1`, using `URLSession` directly (`IdentifierModelStore`). Each file's
size and SHA-256 are checked against the bundled `identifier-models.json`. After that the
feature runs on the phone with no signal, and photos are never uploaded or saved. Nothing else in
the app touches the network. The models' credits (BioCLIP 2, MIT; Aotearoa Species Classifier,
University of Waikato, CC BY-NC 4.0, which keeps the app non-commercial) are on the About page at
the foot of the Safety tab.

## Tools

App-side scripts in `Tools/`, run with `.venv/bin/python Tools/<script>.py` from this folder:

| Script | What it does |
|---|---|
| `build_land_status.py` | Rasterise DOC's conservation and marine-reserve layers into the bundled land-status bitmap (`--degrees 0.005` for a coarser grid) |
| `sync_string_catalog.py` | Merge a terminal build's extracted strings into `Localizable.xcstrings` |
| `build_symbol_catalogue.py` | Rebuild `ForageNZ/Lists/list-symbols.json` |
| `model_bakeoff.py`, `convert_identifier_models.py` | The photo identifier's model evaluation and Core ML conversion (`.venv-bakeoff`; see `docs/plans/plantnet.md`) |

## Building

```sh
xcodebuild build -project ForageNZ.xcodeproj -scheme ForageNZ -skipMacroValidation \
  -destination 'platform=iOS Simulator,name=iPhone 17' | xcbeautify -q
xcodebuild test  -project ForageNZ.xcodeproj -scheme ForageNZ -skipMacroValidation \
  -destination 'platform=iOS Simulator,name=iPhone 17' | xcbeautify -q

# the app-side Python tools (identifier models, bake-off, String Catalog, symbols, land status)
.venv/bin/python -m pytest -q Tools/tests
```

`-skipMacroValidation` is required: swift-dependencies and swift-navigation both ship macro
plugins, and `xcodebuild` refuses to run an unapproved one. Use **iPhone 17** for the
simulator. `Package.resolved` is committed: `DesignLibrary` is branch-pinned with no tags.

## Disclaimer

This app is an aid to learning, not an identification service. Nothing in it should be treated
as confirmation that something is safe to eat. National Poisons Centre: **0800 764 766**.

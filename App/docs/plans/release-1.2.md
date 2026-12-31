# Release 1.2 (iOS)

Last release: 1.1, shipped from `main` at `33087ac` (21/12/2026). This release ships branch
`edible-part-photos`: semantic search, photos of the parts you eat and use, part tags, the link and
check-credit fixes, and the catalogue rounds since then. Android is not part of this release.

Pre-release audit 31/12/2026: 278 unit tests and 38 UI tests pass; the catalogue has 728 entries, no
drafts, no dead species links and no missing photo files.

## Before archiving

| # | Item | State |
|---|---|---|
| 1 | Version 1.2, build 1, on both the app and the widget extension. The widget is still at 1.0 while the app is at 1.1, and App Store Connect may reject an extension whose version differs from the app's | Done 31/12 |
| 2 | Merge `edible-part-photos` into `main` (16 commits), or archive from the branch | Open, owner |
| 3 | CloudKit Dashboard: deploy the schema of `iCloud.nz.co.intialbuquerque.ForageNZ` to Production, then test sync on a TestFlight build. Without it sync fails for every user who turns it on | Open, owner |
| 4 | Time the photo identifier once on a real iPhone (never measured) | Open, owner |
| 5 | App Review notes: the photo identifier downloads about 478 MB of models on demand from the public GitHub release `identifier-models-v1` | Open, owner |

## Should fix

| # | Item | Where |
|---|---|---|
| 6 | **Done 31/12: placing on a country-wide map zooms in on its middle first.**  "Save here" saves the map centre at any zoom: tap + then Save without zooming in and the find lands in Cook Strait. Start placing at the user's location, or keep "Save here" off until the map is zoomed in | `Finds/FindsMapView.swift`, `Finds/FindsMapViewModel.swift` (`startPlacing`) |
| 7 | **Done 31/12: Open Settings button on the Safety page and in the Map's alert.**  "Location is turned off… Turn it on in Settings" has no button to open Settings, on the Safety page and on the Map | `WhereYouAre/WhereYouAreSection.swift`, `Finds/FindsMapView.swift` |
| 8 | **Done 31/12: tick against an empty circle.**  A ticked and an unticked check differ only in colour; use a filled tick against an empty circle (VoiceOver already reads the state) | `FieldGuide/ChecklistView.swift` |
| 9 | **Done 31/12: the progress screen says to keep the app open; Try again resumes.**  The 478 MB model download stops when the app leaves the foreground; say "keep ForageNZ open, Wi-Fi recommended", or use a background session | `Identifier/ModelFileDownloader.swift`, `Identifier/PhotoSuggestionDownloadView.swift` |

## Catalogue

| # | Item |
|---|---|
| 10 | **Done 31/12: P. tarminiana is now Northern banana passionfruit (no NZ source names them apart; Wikipedia gives this NZ name).**  Two entries are both called "Banana passionfruit" (`banana-passionfruit`, Passiflora tarminiana; `banana-passionfruit-tripartita`, P. tripartita): give each its NZ name |
| 11 | 19 food entries have no photo of the part you eat: bluefoot-bolete, chalciporus-aurantiacus, coprosma-distantia, deo-ringaal, downy-birch, dwarf-cabbage-tree, hounds-tongue-fern, lemonwood, new-zealand-milkcap, oakbug-milkcap, peppery-bolete, reindeer-moss, rengarenga, riverine-bolete, tawai-milkcap, umere-milkcap, coprosma-virescens, coprosma-intertexta, leafless-lawyer |
| 12 | 6 fungi and lichens marked "Care required" have no edible parts written: chalciporus-aurantiacus, new-zealand-milkcap, reindeer-moss, riverine-bolete, tawai-milkcap (its summary says its edibility is unknown), umere-milkcap |
| 13 | 7 entries still say text is owed: bush-nettle, common-orache, cut-leaved-deadnettle, native-dandelion, smooth-cats-ear, houttuynia, aromatic-aniseed |
| 14 | Few photos: primrose (2), gingidia-decipiens (1) |

## Nice to have

| # | Item | Where |
|---|---|---|
| 15 | **Kept on purpose: the line is read rather than flashed (owner's design).**  Every launch holds the loading screen at least 2 s, even when the catalogue is ready | `RootView.swift` (`minimumLoadingTime`) |
| 16 | When the search model fails to load, search drops to word matches without saying so | `Catalogue/SpeciesStore.swift` |
| 17 | Offline, the Map shows blank tiles with no hint; point to the list view | `Finds/FindsMapView.swift` |
| 18 | **Done 31/12: camera access is checked first; when off, an alert with Open Settings.**  Camera permission denied: the photo button opens the picker's black screen; check the permission and show the Settings message | `Identifier/CameraCapture.swift` |
| 19 | **Not done: changing the store's schema setup right before a release risks the CloudKit store; do it in 1.3.**  SwiftData has no `VersionedSchema` or migration plan; add one while v1 is the only version | `UserData/SwiftDataUserDataRepository.swift` |
| 20 | **Done 31/12: the message suggests turning iCloud sync off.**  "Your lists and finds can't be opened" gives no next step; suggest turning iCloud sync off | `UserData/UserDataError.swift` |
| 21 | **Done 31/12.**  Plan statuses out of date: `before-you-eat-checklist.md` ("Nothing built"), `ai-search.md` ("built, uncommitted"), `plantnet.md` ("release not yet uploaded", speed "not yet measured") | `App/docs/plans/` |

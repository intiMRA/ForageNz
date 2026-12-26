# Plan: ForageNZ on Android

**Status:** plan only, rewritten 26/12/2026 to follow the Wellington events port ("What's on Welly").
Nothing built. Work starts only when the iOS side is finished (section 2).

## 1. The approach, taken from the Wellington events port

That port is the model. What it did, and what ForageNZ does the same way:

| Wellington events port | ForageNZ on Android |
|---|---|
| A separate repo beside the iOS one: `~/projects/android/personal/WellingtonEventsAndroid` | `~/projects/android/personal/ForageNZAndroid` |
| One `PLAN.md` in the repo is the contract: mapping tables, phases, and a table of every deliberate difference | This file becomes that repo's `PLAN.md` on day one, with an empty differences table (section 9) |
| Rule: behaviour, data, filters, sort order and stored keys follow iOS; look, navigation, loading and permission timing follow Android and Material 3 | Same rule. For ForageNZ the wording also follows iOS exactly, because the wording is the safety content |
| Any deliberate difference gets a row in the differences table in the same change; an unrecorded one is a review finding | Same |
| Native Kotlin + Jetpack Compose, Material 3, one Gradle module (`:app`), version catalog | Same |
| `ViewModel` exposing `StateFlow`; a sealed `Destination`; one `NavHost` per tab | Same |
| No dependency-injection framework: constructor injection and a small `AppContainer` | Same |
| Package layout copies the iOS folder names | Same |
| Design tokens in a `designsystem` package (colour, theme, spacing), not a separate module | Same |
| DataStore holding JSON under the same keys as iOS; Room banned | Same for lists and finds (section 5) |
| Free and keyless only: no Play Services, no Firebase, no Google Maps | Same |
| MapLibre with OpenFreeMap tiles; framework `LocationManager` | Same |
| Strings generated from the iOS String Catalog by `xcstrings-to-strings-xml.py` | Same script |
| JUnit4, `runTest`, hand-written fakes; iOS tests ported case for case, assertions not weakened | Same |
| Android lint plus the harness design lint; no ktlint or detekt | Same |
| Harness project profile with its own `verify.sh`, on the shared `android-kotlin` language tier | New profile `ForageNZAndroid`, same tier |
| Each phase ends with the app building, tests passing and a `/harness` review | Same |
| After the phases, repeated parity sweeps that audit Android against the iOS source and tests | Same; three sweeps found real defects there |
| iOS bugs found while porting are fixed on iOS too, with tests | Same |
| Released as a signed APK on GitHub Releases, updated through Obtainium; no Play Store | Same (section 4) |

Rejected earlier and still rejected: the Skip transpiler and Kotlin Multiplatform. The app leans on
DesignLibrary, Point-Free macros, SwiftData, MapKit, Core ML, Foundation Models and WidgetKit, which
neither carries.

## 2. When work starts

Not before all of these are true on the iOS side:

1. The edible-part and use-part photo rounds are closed: every review page answered and attached.
2. Everything is committed and the open branches (`semantic-search`, then `edible-part-photos`) are merged.
3. The owner has tried search and part photos on his iPhone and has no changes.

The Android port reads the iOS source at one named commit. That commit is written at the top of
`PLAN.md`, as the Wellington port did, so a later sweep knows what it was compared against.

## 3. What is being ported

The iOS app is about 13,000 lines of Swift in 120 files, plus 5,800 lines of tests.

| Kind | Size | Port |
|---|---|---|
| Catalogue data: `species.json`, `Photos/`, `land-status.png/json`, `search-vectors.f16`, `vocab.txt` | about 480 MB | Used as it is. Written by the catalogue export. |
| Plain logic: model types, search, filters, suggestion rules, land-status lookup, tokenizer | about 5,000 lines | Line for line into Kotlin, with its tests. |
| Apple-only parts: SwiftUI screens, DesignLibrary, SwiftData + iCloud, MapKit, Core ML, Foundation Models, WidgetKit, App Intents | about 8,000 lines | Rewritten against the Android counterpart (section 6). |

## 4. Size and distribution

The Wellington app ships as an APK on GitHub Releases, so Play's 200 MB limit does not apply and there
are no asset packs. ForageNZ does the same:

- One signed APK with the catalogue inside as assets, about 500 MB. GitHub allows 2 GB a release file.
- Photos are stored uncompressed in the APK (they are already compressed), so they are read in place.
- Fully offline from first launch, as on iOS.
- Signing values are Gradle properties, all or none, as in the Wellington build. R8 on for release, with
  keep rules for the serialised models.
- The Play Store stays possible later (photos would move to an install-time asset pack). It is not part
  of this plan.

## 5. Data

- **The same file, not a copy.** `catalogue-tool --export <path>` learns a second target and writes the
  data into `ForageNZAndroid/app/src/main/assets/catalogue/`, plus a generated `SpeciesId.kt`. No
  Android-side editing, no second source of wording.
- **Exported data is git-ignored in the Android repo.** The repo holds a manifest of what the export
  wrote (file count, bytes, catalogue commit). A build with no export fails with a message naming the
  command.
- **Lists and finds:** DataStore holding JSON, with the same field names as the iOS models. No Room,
  following the Wellington rule. No sync: iCloud does not exist on Android and a cross-platform sync
  needs a server. Android's device backup carries the file to a new phone.
- **Photos are HEIC.** Android decodes HEIC from Android 9, so the minimum is Android 9 (API 28); the
  Wellington app's API 26 cannot be kept. Phase 0 checks decoding on an emulator and one real phone. If
  it is unreliable, the export writes WebP for Android instead; that is the only allowed change to the
  data.

## 6. Apple part to Android part

| iOS | Android | Note |
|---|---|---|
| SwiftUI | Jetpack Compose, Material 3, adaptive navigation suite | Screen for screen in behaviour; Material in look. |
| DesignLibrary (owner's package) | `designsystem` package: `Color.kt`, `Theme.kt`, `Spacing.kt` | Material colour roles; caution colours as named brand extras. |
| `Router` + `Destination` enum, one stack per tab | Navigation Compose with type-safe routes, one `NavHost` per tab | |
| swift-dependencies | Constructor injection, `AppContainer` | |
| `@Observable` stores | `ViewModel` + `StateFlow`, collected with `collectAsStateWithLifecycle` | |
| `SpeciesRepository` actor reading the bundle | Same interface with `suspend` functions, reading assets on an injected IO dispatcher | kotlinx.serialization. |
| SwiftData + CloudKit | DataStore with JSON | See section 5. |
| MapKit | MapLibre Compose, OpenFreeMap tiles | Attribution button required. List fallback for no signal ports as it is. |
| Core Location one-shot fix | Framework `LocationManager`, one fresh fix with a time limit | Android often has no cached fix: lesson from the Wellington port. |
| Core ML text encoder for search | ONNX Runtime Mobile (MIT, no key) | `convert_search_model.py` gains an ONNX export. The vectors file is shared, so a test compares 50 queries against the iOS output, cosine at least 0.999. |
| Accelerate (cosine over 728 vectors) | Plain Kotlin loop | |
| `land-status.png` via ImageIO | Raw byte file written by the export, or `BitmapFactory` with premultiply off | The six ground-truth places are ported as a test: a flipped map must fail the build. |
| `Localizable.xcstrings` | `strings.xml` from `xcstrings-to-strings-xml.py` | ViewModels expose state or string ids, not strings. |
| `Catalogue.xcassets` drawings | Vector drawables from the same sources | 20 drawings. |
| Photos | Coil 3 reading from assets | |
| Open-source notices | AboutLibraries screen | As in the Wellington app. |
| Swift Testing + XCUITest | JUnit4 unit tests | No instrumented tests, as in the Wellington port. |

## 7. Left out of version 1

1. **Photo suggestions** (camera, BioCLIP 2 and Waikato models, 320 MB download). Both models need
   converting and re-checking against the bake-off numbers. A later phase, only if wanted.
2. **Plain-words search** (Apple's on-device model). iOS hides the button when the model is missing, so
   Android never shows it. The Wellington plan also deferred on-device models.
3. **Widget and quick-settings tile.** They only open the photo flow, so they come with it.

Each is a row in the differences table from day one.

## 8. Phases

Each phase ends with the app building, tests passing and a `/harness` review. Code for a later phase is
allowed early only where this plan names it.

0. **Foundation.** New repo and Gradle project copied in shape from the Wellington one (version catalog,
   same AGP, Kotlin and Compose versions, configuration cache, JDK 21). Harness profile `ForageNZAndroid`
   with standards for iOS parity, free dependencies, architecture, strings, phasing and the local
   toolchain, and its `verify.sh`. Design system and theme. The export target. Kotlin model types decode
   the real `species.json`. **Every catalogue safety test passes on Android before any screen exists.**
   HEIC check.
1. **Field guide.** Tabs, In Season, Field Guide list with filters, word search (exact tier).
2. **Species page.** Photos, part tags, lookalike cards, recipes, uses, sources.
3. **Safety and where you are.** Ground rules, do-not-eat list, deadly lookalikes, the before-you-eat
   checklist, land-status lookup with location permission asked in context.
4. **Lists, finds and map.** DataStore store, bookmark menu, lists, finds on the map, list fallback.
5. **Search by meaning.** ONNX encoder and the shared vectors, with the 50-query comparison test.
6. **Parity sweeps.** Audit every screen and every ported test against the iOS source at the named
   commit. Repeat until a sweep finds nothing. iOS bugs found go back to iOS with tests.
7. **Release.** Icons, signing, R8, licences screen, privacy page naming Android, APK on GitHub Releases.

Rough size: about 9,000 lines of Kotlin for phases 0 to 5.

## 9. What must not be lost

The app's rule is that no unsubstantiated claim reaches a safety surface. On Android:

- **Safety tests first.** A deadly lookalike marked straightforward, a do-not-eat entry with edible
  parts, a lookalike with no check, a native with no harvest guidance: each fails the Android build as it
  fails the iOS one. They are ported in phase 0.
- **Wording is never changed on Android.** The Wellington port fixed copy and typos on the Android side.
  Here a wording fix is made in the catalogue or the iOS String Catalog and flows to both. This is the
  one place ForageNZ is stricter than the model.
- **Caution colours and badges match exactly.** Same names and values, with a test that maps every
  `CautionLevel` to its colour. Land status is never green.
- **Unreviewed part tags never ship.** Enforced by the export, so Android inherits it.
- **Parity check before release.** A script walks every entry through both apps' model layers and
  compares what each would show (title, caution, parts, warnings, lookalikes). Any difference blocks the
  release.

Differences table (starts with these rows, grows with every deliberate difference):

| Area | iOS | Android | Why |
|---|---|---|---|
| Look | DesignLibrary | Material 3 | Platform |
| Sync | iCloud | None; device backup | No iCloud on Android |
| Store | SwiftData | DataStore with JSON | Wellington rule: no Room |
| Map | MapKit | MapLibre, OpenFreeMap | Free and keyless |
| Search encoder | Core ML | ONNX Runtime | Platform |
| Photo suggestions, widget, tile | Present | Absent in version 1 | Section 7 |
| Plain-words search | Shown when the model exists | Never shown | No free on-device model |
| Distribution | App Store | APK on GitHub Releases | Wellington model; no size limit |
| Minimum system | iOS 26 | Android 9 | HEIC decoding |

## 10. Lessons carried over from the Wellington port

- The agent shell has no `JAVA_HOME`: export Homebrew `openjdk@21` first. Gradle otherwise prints only
  "Unable to locate a Java Runtime", and a search for error lines makes a failed build look green. Check
  exit codes.
- Duplicate ids crash lazy lists: every list gets stable, unique keys, with a test over the real catalogue.
- The system can stop the app and restore it days later: In Season must recompute the month on resume,
  and search text is kept in saved state.
- Android often has no cached location: take one fresh fix with a time limit.
- Expect the sweeps to find real defects after the phases look finished. They are part of the plan, not
  a sign something went wrong.

## 11. Not checked yet

- Whether an emulator image is installed (the Android SDK and JDK 21 are on this machine).
- HEIC decoding across phones, and APK install time at about 500 MB.
- Whether the search encoder converts to ONNX without changing its output (the test in section 6 decides).
- The exact tokens and components the app uses from DesignLibrary.

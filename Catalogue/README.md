# ForageNZ catalogue

The catalogue behind the ForageNZ app: the species data and photographs, the macOS editor
that maintains them, and the tools that source and check them.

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

This folder is self-contained so it can become its own repository. The iOS app lives in
`../App`; the only link is the export (the editor's **Export**, or `catalogue-tool --export`).

| Path | What's in it |
|---|---|
| `Data/species.json`, `Data/Photos/` | The master catalogue and its photographs. The app ships copies, refreshed by the export. |
| `catalogue.json` | The catalogue's settings: its name, the region its photos come from, and the app it exports to. |
| `Model/` | The catalogue model (`ForageSpecies`, `ForageMonth`, `ForageGroup`/`ForageOrigin`, `Habitat`, `CautionLevel`, `Lookalike`, `Recipe`), `CatalogueFile` for load/save, `SpeciesValidation`, `PhotoMark` and its rules, survey and review queue, `PhotoImporter`, `PhotoAudit`, `CatalogueLayout`/`CatalogueSettings`, `CatalogueReferences`, `AppExport`/`AppTarget`/`PublicSources`, `SpeciesIDGenerator` and `CatalogueLocator`. Compiled into the editor and, through `Package.swift`, into `catalogue-tool`. |
| `CatalogueEditor.xcodeproj`, `CatalogueEditor/` | The macOS editor app, with `CatalogueEditorTests/` and `CatalogueEditorUITests/`. |
| `Shared/` | The editor's copies of the app's `Layout`, `CautionPalette`, `CatalogueArtwork`, `Colors.xcassets` and `Catalogue.xcassets`. Duplicated on purpose: the two projects share no files. |
| `Package.swift`, `Tools/Catalogue/` | `catalogue-tool` (`--normalise`, `--check`, `--export`) and the model tests (`swift test`, ~2 s, no simulator). |
| `Tools/` | The content tools (sources, photos, report, uses, NRW, GloBI…) and their tests. |
| `docs/` | Catalogue plans and generated reports (`catalogue.html`, `useful-plants.md`, associations, habitat review). |

## Shipping content to the app

In the editor: **Export** in the toolbar (⇧⌘E). It shows what would change in the app, or
the blocking issues that stop it, before anything is written. **File > Choose Export App…**
picks the app; the choice is kept in `catalogue.json`.

From the command line:

```sh
swift run catalogue-tool --export ../App            # the app's folder
swift run catalogue-tool --export ../App --dry-run  # what would change
```

Nothing is exported while any entry, drafts included, has a blocking issue or a lookalike or
partner names an entry the catalogue lacks — the app does not carry the validation rules. The
export then writes the app's `species.json` (sources cut to citations, see `PublicSources`),
generates `SpeciesID.swift` and mirrors the photos (adding new ones, deleting ones the
catalogue dropped). Commit the app copy in the app's repository.

The app is expected to have ForageNZ's shape: its folder holds one `<Name>.xcodeproj` and a
`<Name>/Catalogue/` folder. A folder without them is refused.

## More than one catalogue

A catalogue is a folder holding `Data/species.json`, `Data/Photos/` and `catalogue.json`. The
editor opens any such folder (**File > Open Catalogue…**, **Open Recent**) and makes new ones
(**File > New Catalogue…**, which asks for a name and the region's iNaturalist place number).
It reopens the last catalogue on launch. `catalogue-tool --catalogue <folder>` runs the
command line against another catalogue.

The region decides where the photo fetcher looks. The Māori name field, the field hints and
the Python research tools are still written for New Zealand.

## The tooling

Two kinds. `catalogue-tool` is Swift and owns everything that **writes `species.json`'s
shape**; the `Tools/*.py` scripts are Python and own everything that **reaches the network**
or **derives a field from text**. The division matters: the canonical writer of `species.json`
is Swift, so any Python tool that writes must be followed by a normalise pass.

### Setup

Every tool resolves paths from the repo root — run them from there. Python needs 3.11+
(`StrEnum`) and the system `python3` here is 3.8, so use the virtualenv:

```sh
python3.13 -m venv .venv
.venv/bin/pip install -e ".[dev]"
```

Commands below say `.venv/bin/python`; substitute `python3` if yours is already 3.11+.

Two runtime dependencies. `certifi`, because Homebrew Python ships without the macOS trust
store wired up: without it HTTPS fails with `CERTIFICATE_VERIFY_FAILED`, and disabling
verification instead would not be acceptable when fetching into a safety-critical dataset.
`pillow`, to rasterise the DOC boundaries into the land-status map.

### `catalogue-tool` — the Swift CLI

Headless catalogue maintenance, so formatting and checking can run without a window. Run from
the repo root; `swift build` has no simulator to wait for.

| Command | Does |
|---|---|
| `swift run catalogue-tool --normalise` | Rewrite `species.json` in canonical form. **Run after every Python tool that writes** |
| `swift run catalogue-tool --check` | List blocking validation issues and references to entries the catalogue lacks; non-zero exit if any |
| `swift run catalogue-tool --export <app>` | Copy the catalogue into an app; `--dry-run` reports without writing |
| `swift run catalogue-tool --photos` | Photo audit: byte budget, missing files, orphans, entries under their target |
| `swift run catalogue-tool --attach <manifest.json>` | Attach staged photos that have a caption written; skip the rest |
| `swift run catalogue-tool --propose-parts` | Propose part tags from photo captions, unconfirmed, on photos that carry none; `--dry-run` lists them. A rejected tag comes back on a second run |
| `swift run catalogue-tool --part-gaps docs/part-photo-gaps.json` | The parts no confirmed photo shows, for the report |
| `swift run catalogue-tool --index` | Vision feature-print index; reports within-species spread and unreadable files |
| `swift run catalogue-tool --evaluate <dir>` | Closed-set matcher accuracy over a labelled photo directory |
| `swift run catalogue-tool --openset <in-dir> <out-dir>` | Can a distance threshold reject species not in the catalogue? |

`--catalogue <path>` overrides the located `species.json` for any of them.

### The Python tools

Anything that touches `species.json`'s **prose or classification** reports by default and needs
`--write`, because that is safety-critical data. The rest — the description fetcher, the two
photo/raster builders, the catalog sync — writes on a plain run. The **Writes** column below is
the authority; check it before you run something.

| Tool | Does | Writes | Network |
|---|---|---|---|
| `enrich_catalogue.py` | Fill `moreImagesURL` from iNaturalist; report name, origin, season and te reo disagreements; stage CC-licensed photo candidates | `--write` | NZOR, iNaturalist |
| `validate_candidates.py` | Prove a scraped name is a real organism recorded in NZ before it can become an entry | to `--out`, never the catalogue | NZOR, iNaturalist |
| `import_book_stubs.py` | Turn a book index into draft entries — names, months, origin, group, citation, blank prose | unless `--dry-run` | NZOR (skip with `--no-nzor`) |
| `fetch_descriptions.py` | Copy description and habitat prose from Wikipedia (CC BY-SA), falling back to Flora of NZ (CC BY) | **on a plain run**; `--dry-run` to preview | Wikipedia, Flora of NZ |
| `metricate.py` | Convert imperial in copied text to metric, adding the change to each credit | `--write` | — |
| `expand_flora.py` | Spell out Flora of NZ shorthand (♂, fls, Lvs, us., <) in copied text, adding the change to its credit | `--write` | — |
| `classify_habitats.py` | Derive `habitats` labels from each entry's own habitat prose; `--review` writes the evidence sheet | `--write` | — |
| `find_sources.py` | Fetch candidate pages, require each to name the species, then cite it | `--write` | NZPCN, NZOR |
| `link_species.py` | Link the species a warning names to their pages (`[hemlock](forage-species:hemlock)`), first mention per entry; `--skip` leaves out pairs that only look like a name | `--write` | — |
| `audit_names.py` | Check every scientific name against NZOR: real, current, recorded here | never | NZOR |
| `fetch_eval_photos.py` | Download openly licensed photos into a gitignored matcher evaluation set | on a plain run | iNaturalist |
| `fetch_photo_months.py` | Record the month each photo was taken in `docs/photo-months.json`, for the report's part-photo checks | on a plain run | iNaturalist |
| `check_target_membership.py` | Fail if a model source is not compiled by both app targets | never | — |
| `catalogue_report.py` | The one HTML report, `docs/catalogue.html`: every entry by app group then species group, with state, photos, months, gaps, cards, habitat evidence and `OWED` lines | never (writes only the report) | — |

`Tools/sources.py` is a library, not a script: one definition of each endpoint, licence code
and request convention, so two scripts cannot drift on what "an acceptable licence" means.

Flags worth knowing:

| Flag | On | Does |
|---|---|---|
| `--only a,b,c` | enrich, fetch_descriptions, find_sources | Limit to those species ids |
| `--all` | fetch_descriptions | Also fill blanks on finished entries, not only drafts |
| `--drafts-only` | audit_names | Skip the shipped entries |
| `--review [path]` | classify_habitats | Evidence sheet, default `docs/habitat-review.md` |
| `--stage-photos` | enrich | Candidates → `.staged-photos/<id>/`, with `--photos-per-species` |
| `--name-records` | find_sources | Also cite NZOR *name* records. See step 9 for why this is off |
| `--no-nzor` | import_book_stubs | Skip the origin lookup, for offline runs |
| `--set out-of-catalogue` | fetch_eval_photos | The negative set, for `--openset` |
| `--limit N` | validate_candidates | Stop after N candidates |
| `--catalogue <path>` | audit_names, classify_habitats, expand_flora, fetch_descriptions, find_sources, import_book_stubs, metricate | Point at a catalogue other than the located one |

### Recipes

```sh
# after hand-editing species.json, always
swift run catalogue-tool --normalise && swift run catalogue-tool --check

# is the catalogue sound? — the full gate
.venv/bin/python -m pytest -q && .venv/bin/ruff check Tools && .venv/bin/mypy
swift test
.venv/bin/python Tools/check_target_membership.py
xcodebuild test -project CatalogueEditor.xcodeproj -scheme CatalogueEditor -skipMacroValidation \
  -destination 'platform=macOS'

# what is missing, without changing anything
.venv/bin/python Tools/enrich_catalogue.py      # gaps and disagreements
.venv/bin/python Tools/audit_names.py           # names that are wrong or stale
swift run catalogue-tool --photos               # photo size, missing files, orphans and thin entries

# after adding a model file
.venv/bin/python Tools/check_target_membership.py

# ship it to the app
swift run catalogue-tool --export ../App
```

**In PyCharm:** open the repo root as the project, set the interpreter to `.venv/bin/python`
(Settings → Project → Python Interpreter → Add → Existing). Seven run configurations are
committed in `.idea/runConfigurations/` and appear in the run dropdown:

| Configuration | Does |
|---|---|
| Enrich catalogue (dry run) | Reports fills, suggestions and disagreements. Changes nothing |
| Enrich catalogue (write) | Applies the fills, then normalises |
| Stage photos for review | Downloads CC-licensed candidates to `.staged-photos/` |
| Fetch eval photos | Evaluation set for the matcher harness |
| Fetch eval photos (out-of-catalogue) | The negative set, for open-set testing |
| Build land status map | Rebuilds the bundled DOC conservation / marine reserve raster |
| Sync string catalog | Merges the last build's extracted UI strings into `Localizable.xcstrings` |

Each sets the working directory to the repo root.

`mypy` is strict and must be clean; `.venv/bin/ruff format Tools/` is the formatter.
`Tools/tests/` covers nine of the scripts, including a test that **proves
`check_target_membership.py` fails** on an unlisted file, so the check cannot become a rubber
stamp.

## Enriching the catalogue from external sources

`Tools/enrich_catalogue.py` fills gaps from NZOR and iNaturalist. **It never overwrites
anything you wrote.**

```sh
.venv/bin/python Tools/enrich_catalogue.py                 # dry run: reports, changes nothing
.venv/bin/python Tools/enrich_catalogue.py --write         # applies the fills, then normalises
.venv/bin/python Tools/enrich_catalogue.py --stage-photos  # openly licensed, staged not attached
```

It is not a discovery tool either. It iterates the species already in the catalogue and
looks each one up by the scientific name you wrote, so it cannot introduce a species you
have not vetted — a guard aborts the write if the entry set changes. No source it queries
knows what is edible: iNaturalist, NZOR and GBIF carry taxonomy, distribution and
conservation status, not edibility. Deciding something is foragable stays editorial.

Three categories, and the split is the point:

| | Fields | Behaviour |
|---|---|---|
| **Fills when empty** | `moreImagesURL` | Matter of record — an iNaturalist taxon id |
| **Never writes** | `identification`, `warnings`, `lookalikes`, `preparation`, `edibleParts`, `harvestEthics`, `sources`, `recipes`, `caution`, `summary`, `habitat`, `maoriName` | Judgement or safety-critical. From your books, never a script |
| **Reports only** | `scientificName`, `origin`, `months`, conservation status, te reo suggestions | A disagreement is a decision for you |

"Empty" means absent or the empty string, never whitespace — the rule that this script never
overwrites is kept total, because an exception for "looks blank enough" is one somebody has
to remember. A whitespace-only field is reported instead, so a stray space cannot silently
block enrichment. `Tools/tests/` exists to make that invariant fail loudly if it breaks.

### What it reads from iNaturalist

- **`establishment_means`** for the New Zealand place: `endemic` / `native` / `introduced`.
  Finer than the catalogue's `native`, and an endemic species is a stronger reason to
  harvest sparingly than "native" alone conveys — so it suggests saying so.
- **`conservation_status`** — flagged loudly, because presenting a threatened species as
  foragable is a different kind of mistake.
- **Seasonality**: research-grade NZ observations per month. Reported only, and only when
  the observed peak is *narrower* than what the entry claims. Observation counts are not a
  harvest window — a perennial like kawakawa is photographed year-round regardless of when
  its leaves are worth picking, so an all-year peak says nothing and is suppressed.

Dry run is the default, because this touches safety-critical data.

**Why `maoriName` is not auto-filled:** iNaturalist's `preferred_common_name` is
locale-dependent and defaults to English — asked for te reo names it offered "Persian
walnut", "King Bolete" and "garden nasturtium". `locale=mi` is far too patchy, returning
nothing for kawakawa or horopito, whose te reo names *are* their common names. Candidates it
does find are printed as suggestions.

**Photos are staged, never attached.** A photo needs a caption naming the feature it shows,
which is a human judgement; attach and caption them in the editor.

What it found on first run: 26 entries gained an iNaturalist link, and NZOR disagrees with
one name — it accepts **`Feijoa sellowiana`** where the catalogue says `Acca sellowiana`.

## Editing the catalogue

`Data/species.json` is edited with the **CatalogueEditor** app in
`CatalogueEditor.xcodeproj`. Open the project, ⌘R. It edits `Data/species.json` in place;
**Export** then copies the result into the app.

On first launch it finds this repo's catalogue via a compile-time source anchor (`#filePath`
at the call site), because an app bundle launched from Xcode has neither a working directory nor a bundle path
inside the repo. That's fine for a developer tool and wrong for anything shipped — see
`CatalogueLocator`.

The entry is split into four tabs — **Entry**, **Photos**, **Safety**, **Sources** — each
labelled with its own count of unfilled required fields, e.g. "Entry (5)". A single scrolling
form buried the photo importer ten sections down.

In the app: ⌘N adds a species, ⌘S saves. Nothing is written until you save; the sidebar
marks unsaved entries and flags incomplete ones. Entries are grouped by verification
priority, lethal claims first.

Headless maintenance lives in `catalogue-tool` instead, so it can run without a window.

**Formatting is load-bearing.** `CatalogueFileTests` asserts that re-encoding `species.json`
is byte-identical to what's on disk, so a save is a one-entry diff rather than a whole-file
reformat. Foundation's `prettyPrinted` writes `"key" : value` (with a space before the colon),
which is *not* what most formatters produce — after hand-editing the file, run `--normalise`.

## Playbook: adding species from a book you own

The rule this pipeline exists to enforce: **nothing in the catalogue is written by a model,
and nothing is copied from a book.** Facts (names, seasons, which species a book says are
confusable) may come from a book you own. Description text may only come from an openly
licensed, human-written source, copied verbatim and credited beside the paragraph. Safety text
— edible parts, preparation, warnings, how to tell a lookalike apart — is written by a person.

**Edibility text states, it does not report.** Never "Jacobson says they are less bitter than
dandelion leaves" or "one forager found…": write "They are less bitter than dandelion leaves and
are fine to eat if you don't mind their hairiness", and put Jacobson in the field's `sources`.
Hearsay in the prose makes the guide read as unsourced, which is the opposite of the truth. Inline
citations such as "(MasterClass)" or "(restated)" go the same way — the sources list carries them.
What a record does *not* establish is still said, as a statement about the evidence ("Its use as
food rests on a single tasting"). Verbatim licensed text is left as written. Blocking:
`ForageSpecies.attributionPhrases` (owner, 24/10/2026).

**No recipes on an At Risk or Threatened species.** A recipe encourages harvesting, which works
against the "take only a little" on the same page. A recipe written for the genus goes on a common,
Not Threatened or introduced relative, with the move noted in both entries' sources; one written
for the species itself is not kept. The status is read from `harvestEthics`, whose sentence is
chosen by it, so the Threatened sentence must name the status. Blocking:
`ForageSpecies.threatStatusPhrases` (owner, 24/10/2026).

**Verbatim means in the source's own language.** A translation is not a copy: it is new prose in
the target language, and when a model produces it, it is model prose wearing a citation. So an
openly licensed article in another language is a source of *facts* like any book — cite it, do not
render it. Settled 2026-10-07 over French Wikipedia's `Xerocomellus cisalpinus`, which is CC BY-SA;
`bluefoot-bolete` cites it and quotes nothing. The ruling cost nothing in the end — an English
CC BY 4.0 description of that species turned up in a regional new-record paper. **Which is the
lesson: when a species has no Wikipedia article, search the "new record for the mycobiota of X"
literature.** Those papers carry full descriptions and the regional journals that publish them are
very often CC BY.

Every prose field is `{ "text": …, "sources": [...] }` (`SourcedText` in Swift). An empty
`sources` array means the text was written for this guide; otherwise it is the short credit,
e.g. `Wikipedia, 'Agaricus arvensis' (CC BY-SA 4.0)`. The entry-level `sources` array holds the
full citations with URL and retrieval date, prefixed by the fields they supplied
(`Identification, habitat and summary text: …`).

### 1. Index the book (off-repo)

Extract the book's text and build a JSON list of its species entries — one record per entry
with `title`, `scientific`, `maori`, `season` (the seasonality sentence) and `page`. The
Langlands e-book follows a fixed heading structure (SCIENTIFIC NAME / MĀORI NAME / OTHER
NAMES / … / SEASONALITY / CAUTIONARY NOTES), so a small parser does it. **Keep the index out of
the repo**: it contains fragments of a copyrighted book. Use the scratch directory.

### 2. Cross-check species you already have

For each catalogue entry the book covers, compare names, Māori names and months in the index
against `species.json` and correct discrepancies by hand or script. Add the citation
`Langlands, Peter. Foraging New Zealand (Penguin Random House NZ, 2024), '<entry title>' entry.`
to `sources` (cite by entry title, e-book pages don't match print) and remove the id from
`CatalogueTests.pendingVerification`. Lookalikes the book names but you don't card yet go on
the checklist (`docs/langlands-fill-in.md`), not into the JSON — a card needs a `howToTell`
in your words, and validation blocks an empty one.

### 3. Validate the names before stubbing (scanned books)

A book with labelled fields can be stubbed straight from its index. A scan read by OCR cannot:
a heading like "Dandelion coffee" parses as a binomial as readily as *Allium vineale* does, and
an invented species in a safety-critical file is the one failure worth engineering against.

```sh
.venv/bin/python Tools/validate_candidates.py --candidates cands.json --out index.json
```

Each name must be known to **NZOR** *and* carry a New Zealand biostatus — that is what says
the species is real and recorded here, and it supplies the origin. **iNaturalist** then gives
the common name and taxon page, so the entry is named by a register rather than by OCR. On
*A Forager's Treasury* this kept 82 of 238 candidates; 145 of the rejects were names NZOR has
never heard of.

### 4. Stub the species you don't have

`--skip-pages` takes the index pages already covered by step 2; `--seaweed-from` and
`--fungi-from` are the book's own chapter boundaries and are required, because one book's
page numbers mean nothing in another's (pass `0` for a book with no such chapter). Drop
`--dry-run` to write.

```sh
.venv/bin/python Tools/import_book_stubs.py --index /path/to/index.json \
  --skip-pages 421,699 \
  --seaweed-from 683 --fungi-from 726 \
  --citation "Knox, Johanna. A Forager's Treasury: A New Zealand guide to finding and using wild plants (Allen & Unwin, 2013)" \
  --dry-run
```

The citation is the book alone; `import_book_stubs` appends the book's own heading for the
species when the index carries one. It never appends the common name we chose for the entry —
that would assert the book prints a heading it may not.

Each stub gets the title as common name, the first scientific name, Māori names, months
parsed from the seasonality sentence (a stated peak wins; unparseable → year-round and
flagged), an origin from NZOR's biostatus (unknown → `introduced` and flagged), a group
guessed from chapter order and title, `careRequired`, the book citation, blank prose, and
`"draft": true`. The script prints what it could not determine; that list goes into the
checklist. Then:

```sh
swift run catalogue-tool --normalise
```

### 5. Fill descriptions from licensed sources

```sh
.venv/bin/python Tools/fetch_descriptions.py                    # drafts only, blanks only
.venv/bin/python Tools/fetch_descriptions.py --only hosta,oak   # retry a few
.venv/bin/python Tools/fetch_descriptions.py --all              # finished entries too
```

**This one writes on a plain run** — `--dry-run` to preview. Safety fields are out of scope on
purpose: neither source is a foraging text.

Copies the description-like and habitat-like sections of the Wikipedia article for the
scientific name (CC BY-SA 4.0), falling back to the Flora of New Zealand Online factsheet
(CC BY 3.0 NZ) for identification when Wikipedia has no such section. Writes
`{text, sources}` into blank `identification`, `habitat` and `summary`, appends the full
citation to the entry's `sources`, and never touches a field that has text. It backs off on
Wikipedia's 429s; expect ~15 minutes for 200 species. Sources checked and rejected: NZPCN and
Weedbusters, both all rights reserved — their facts may be restated and cited, their sentences
may not be copied.

**Non-commercial prose is admitted**, on the same 2026-09-30 decision that the app will be
free as the one admitting CC BY-NC photos. Te Ara was previously listed here as rejected for
being non-commercial only, which contradicted both the photo rule and the practice in the data
— the three clovers already carry CC BY-NC-SA text. The cost is the same one the photos carry
and is recorded in the same place: an NC source names its licence in the credit beside the
paragraph, so if the app ever stopped being free, `grep 'NC'` finds everything that would have
to come out. Prefer an unrestricted source wherever one exists, so that set stays small.

**Books and guides that are not openly licensed** — Langlands' *Foraging New Zealand* (2024),
Knox's *A Forager's Treasury* (2013), the *Wellington Regional Native Plant Guide* (2010) —
are used the same way:
names, Māori names, seasons and which species they flag as confusable, cited by entry, with no
sentence copied. A species appearing in a guide to a region's indigenous plants is evidence of
origin, too — `native` is the floor to record, since such a guide cannot distinguish endemic.

### 6. Put it in metric

```sh
.venv/bin/python Tools/metricate.py            # report; --write to apply
```

The copied text arrives in feet and inches. Most of it needs no arithmetic — the source
writes metric first with imperial in brackets — and every field it touches gains "units
converted to metric" in its credit, which CC BY-SA requires. It reports anything it will not
convert rather than guessing; fix those by hand.

Then spell out the Flora's shorthand:

```sh
.venv/bin/python Tools/expand_flora.py         # report; --write to apply
```

The Flora writes "Racemes with numerous ♂ and ♀ fls"; the guide says "Racemes with numerous
male and female flowers". Each abbreviation has one meaning in the Flora's conventions, so it
becomes that meaning; botanical terms, taxonomic abbreviations and region codes stay. Every
field it touches gains "abbreviations spelled out" in its Flora credit, which CC BY requires.

### 7. Classify where it grows

```sh
.venv/bin/python Tools/classify_habitats.py    # report; --write to apply, then --normalise
.venv/bin/python Tools/classify_habitats.py --review   # docs/habitat-review.md: the evidence per label
```

Reads each entry's own `habitat` prose and files it under the `Habitat` cases the text
already supports, so the app can filter by place without parsing sentences. It adds no claim:
an entry with no habitat prose gets no labels, and prose that only gives a native range
("native to Europe") is reported as unmatched rather than guessed at. Denials are dropped —
the field mushroom's "Not in woodland." must not file it under forest — and ambiguous words
need their context, so a national park is not urban and "sea celery" in a cross-reference is
not the coast.

`--review` writes `docs/habitat-review.md`: every entry, its labels, **the literal phrase
that earned each one**, and whether the prose is yours or credited. Review the evidence, not
the verdict — both defects found so far were invisible in the label and obvious in the
phrase behind it (`urban` on a mushroom whose prose mentioned *sea celery*; `shrubland` on a
pine-plantation fungus because a shelter belt sat with the hedgerows). A wrong label is a
rule to fix in the tool, never a value to hand-edit: the file is regenerated every run.

**Where habitat can and cannot come from.** Checked, with porcini as the test case:
Wikipedia carries habitat only as prose under a heading and its scope is global — its
*Boletus edulis* section yields `coastal` and `alpine` from **California**, and `urban` from
a sentence about the Bordeaux *cèpe* trade, while never mentioning New Zealand. Wikidata has
no habitat property (`P2974` absent). iNaturalist has no habitat field or annotation, though
its georeferenced NZ observations are real evidence — 873 for porcini, concentrated in
Wellington, Christchurch and Dunedin — biased towards where people live. GBIF exposes a
Darwin Core `habitat` field that is ~1% populated (1 of 300 records for kawakawa). NZPCN has
the best NZ habitat statements but is all-rights-reserved, so cite it, never copy it. **For a
shipped entry, the owner's own NZ-specific prose beats every one of them.**

### 8. Finish a draft by hand

In the editor, a draft is a normal entry with the **Draft** toggle on. Write `edibleParts`,
`preparation`, at least one warning or lookalike, `harvestEthics` for natives and endemics;
check the guessed group and origin; then clear the toggle. `CatalogueTests` requires every
draft to be sourced *and* still fail validation — so a finished stub left as a draft, or an
unsourced stub, both fail the build. The app never lists a draft (`SpeciesStore` drops them),
so a half-written entry cannot reach the field.

### 9. Source what is left

```sh
.venv/bin/python Tools/find_sources.py            # report; --write to apply
.venv/bin/python Tools/audit_names.py             # is every scientific name real, current, and here?
```

`find_sources.py` fetches each candidate page and requires it to name the species before
citing it, so no URL is guessed. It will not write an NZOR name record into `sources`: a name
record says the name exists and nothing about the plant, and writing one would flip
`isVerified`, taking the entry off the pending list on the strength of a check nobody made.

**When an entry is still owed something, say so on it.** Write a `sourcingNote` in the editor's
Sources tab — which book to check, or which sentence a person still has to write. It raises an
advisory, never a blocking issue: work still owed is not a defect in what the entry already says.

### 10. Verify

Run the full gate — the second recipe under *The tooling*. `CatalogueTests` is what the
pipeline is aimed at: byte-identical re-encoding, one `SpeciesID` case per entry,
every lookalike opens a page, no shipped entry with blocking issues, drafts sourced and
unfinished, pending-verification list current.

## Photos

**There is no signal where this app gets used.** That is the constraint everything else
follows from: the embedded photos are all a forager will ever have, so they carry the whole
identification load. `moreImagesURL` is a planning aid for before you leave — the app labels
it as needing a connection, and `CatalogueTests` asserts no entry depends on it for anything
needed in the field.

The photo target scales with how badly a mistake ends: **four** normally, **six** for
anything with a deadly lookalike, since those are the calls where a forager most needs
another angle and can least afford to guess.

They ship inside the app, so size is a constraint rather than an afterthought:

| | |
|---|---|
| Format | HEIC, quality 0.62 |
| Longest edge | 1400 px |
| Per photo | ≤ 215 KB |
| Target per entry | 4, or 6 with a deadly lookalike |
| Whole catalogue | ≤ 40 MB |

**Lossless is not an option.** A lossless PNG of a photograph at this size is 1.5–3 MB, so
four per species would be 190–370 MB embedded. HEIC at 0.62 is visually indistinguishable
for identification and roughly 30× smaller. Every number above is a constant in
`CataloguePhotos`, so retune it in one place.

Two ways in, one encoder. `PhotoImporter` lives in the model and downscales and re-encodes
on the way in, so an untouched 6 MB phone photo can't land in the repo whichever route it takes:

- **The editor**, for your own photos — drag in, caption, credit.
- **The staging pipeline**, for openly licensed photos from iNaturalist research-grade
  observations — CC0 and CC BY preferred, CC BY-NC accepted as a fallback because the app will
  be free (see `Licence` in `Tools/sources.py`):

```sh
.venv/bin/python Tools/enrich_catalogue.py --stage-photos              # candidates → .staged-photos/<id>/
# look at them; write a caption for each one you accept in .staged-photos/manifest.json
swift run catalogue-tool --attach .staged-photos/manifest.json
swift run catalogue-tool --photos                             # budget, missing files, orphans, thin entries
```

**The caption is the review.** `--attach` takes only photos whose `caption` you have filled in
and skips the rest, so nothing gets into the app that nobody has looked at. The first pass
through this rejected a black bear, a camera on a tripod, a hillside in Hawaii, and a brown
alga that was not bull kelp — research-grade is a community vote on the *species*, not on
whether the frame shows anything useful. Photos that are still over the per-photo ceiling
after compression fail loudly; shrink them and retry, or drop them. The budget does not bend.

**Observations are New Zealand ones.** A research-grade photo from California says nothing
about what a species looks like in a gully here, and the habitat prose is written about here.
The exception is an introduced species that looks the same wherever it grows and has almost no
local records: `fetch_catalogue_photos.py --worldwide`, or untick **New Zealand only** beside
the editor's *Fetch more…*. New Zealand frames are still taken first and only the shortfall
goes abroad; every overseas candidate is flagged `inNewZealand: false` in the manifest and
badged in the staged tray. `giant-timber-bamboo` is the precedent — iNaturalist holds one New
Zealand observation of it, `needs_id`, and an unconfirmed local plant is worse on an
identification page than a confirmed French one. **Keeping such a frame means saying why in
that entry's `sources`**, where a reader of the catalogue can see it.

The stager cannot resolve compound names (`Sonchus oleraceus / Sonchus kirkii`, `Ulva spp.`),
so blackberry, karengo and sea lettuce get nothing from it and need
the editor route.

`PhotoAuditTests` fails the build on a missing file, an oversized file, an orphaned file, or a
photo with no caption or credit.

`CatalogueEditorUITests` drives the real window: every tab reachable, the photo importer one
click from the Photos tab, prose fields accepting typed text, and the derived identifier
shown before a new species is committed. **macOS gates UI testing behind a one-time system
authentication prompt**, so run it yourself the first time (⌘U in Xcode, or
`xcodebuild test -scheme CatalogueEditor -destination 'platform=macOS'`) and approve the
prompt.

A caption is required because "the stem base" is the entire reason a photo helps, and a
credit is required because CC BY obliges it — the app displays both. The credit is also the
only record of a photo's licence: iNaturalist's attribution names it, so the CC BY-NC set the
app would have to strip if it ever stopped being free is `grep 'CC BY-NC'` away.

### Part tags

A photo can say which part it shows: an edible part, or the part gathered for a use, in the words of
that text, with an ellipse around it if needed. Tag one under the photo in the **Photos** tab, or work
through the proposals with **Review parts** in the toolbar. **Confirm** is the only thing that sends a
tag to the app; export drops the rest. The rules are in `docs/plans/edible-part-photos.md`.

## Photo matching — measured, then removed from the app

There is no photo matcher in the app. It was built, measured, and taken out. The measurement
code (`Tools/Catalogue/Tooling`, linked only by the CLI) and the evaluation harness remain,
because the measurement is the useful artifact and the basis for retrying with a better model.

**Why it was removed: it cannot refuse.** Nearest-neighbour ranking always returns the
closest catalogue entries, however far away they are. For a foraging guide that is not a
quality problem, it is a safety one — the dangerous case is photographing something that
isn't in the guide at all.

`catalogue-tool --openset` measures whether a distance threshold could tell "in the
catalogue" from "not in the catalogue", using 112 photos of 14 catalogue species against 48
photos of six NZ plants deliberately left out (foxglove, hemlock, ragwort, agapanthus, arum
lily, buttercup):

```
in catalogue      n=112  min 0.27  p10 0.41  median 0.54  p90 0.72  max 0.82
NOT in catalogue  n=48   min 0.47  p10 0.52  median 0.66  p90 0.88  max 1.00

Best threshold 0.64: accepts 84% of known, rejects 58% of unknown
```

The distributions overlap almost entirely. The best achievable threshold still hands a
shortlist to **42% of plants that are not in the guide**. Photograph hemlock and there is a
good chance it points at wild fennel — the exact fatal confusion the guide exists to
prevent.

Closed-set accuracy was respectable (`--evaluate`: top-1 78.6%, top-3 94.6% over the same
112 photos), and irrelevant next to the above. A matcher that is usually right about species
it knows, and confidently wrong about everything else, is worse than no matcher.

**What would change the decision:** a plant-specific backbone (PlantCLEF DINOv2) with wide
enough margins that in-catalogue and unknown distances separate. `--openset` is the test it
would have to pass first — and rejecting unknowns matters more than closed-set accuracy.

```sh
.venv/bin/python Tools/fetch_eval_photos.py                                  # gitignored
.venv/bin/python Tools/fetch_eval_photos.py --set out-of-catalogue --out .eval-photos-negative
swift run catalogue-tool --evaluate .eval-photos
swift run catalogue-tool --openset .eval-photos .eval-photos-negative
```

## Fixed values

Every closed set in the catalogue lives in `Model/`, as a `String`-raw-value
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
| `CatalogueLocator.relativePath` | `Data/species.json` | |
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

In the app, `SpeciesID` (`Model/Generated/SpeciesID.swift`) has one case per catalogue entry
and is **generated, never edited** — the export writes it. The app's `CatalogueTests` fails
unless the enum and the catalogue are exactly the same set.

The catalogue itself holds ids as text, so the editor can open any catalogue and a new
species can be picked as a lookalike's page at once. `CatalogueReferences` makes a lookalike
or partner that names a missing entry a blocking issue, and the export refuses while one
exists, so the app's copy always decodes.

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

The cost is on the app side only: a new species reaches the app's code when the catalogue is
exported and the app rebuilt.

## Other uses — fibre, dye, craft, cosmetics

An entry can carry what it is gathered for besides food (`SpeciesUse` in `uses`; the plan is
`docs/plans/useful-plants.md`). The food use is not one of them: it stays in `edibleParts`,
`preparation`, `warnings` and `recipes`, so food recipes and each use's own recipes sit side by
side. `caution` still means "can I eat it"; a use's own `warnings` say what handling it asks of
you, so a dye plant can be "do not eat" and "wear gloves" at once. A plant nobody eats that nothing
says is poisonous is `caution: notFood` ("Not food", 27/11/2026): never harvestable, edible parts
exactly "None.", no food recipes, and a use written or planned (blocking); its colour and leaf
badge borrow the lookalike "Not known" grey and the Useful plants leaf until it is designed. Each use has a kind, the part
gathered, its harvest window, how it is processed, its warnings and recipes.

- **Every part and method carries its source** (blocking). A use has no "written for this
  guide" case; taonga species are sourced from Māori-authored pages first, and the owner reviews.
- **No medical claims, on any use** (owner, 26/11/2026). A healing or medicinal claim ("heals",
  "remedy", "first aid", "splinters", "eczema"…) blocks on every kind, and "treat" on cosmetics;
  recipe pages that sell a balm on healing claims give the preparation only. Medicinal use is out
  of scope, and cosmetics make no medical claim.
- **Lye or a toxic mordant needs a warning** (copper, chrome, tin; alum and iron do not count),
  and cosmetics on a plant nobody may eat needs one too.
- The species page shows an *Other Uses* section with each use's recipes on their own sheet; the
  filter menu offers a use only once some shipped entry has it.
- **Every entry that will get a use is a draft until the owner reviews it** (owner, 26/11/2026),
  food page included. `plannedUses` records the kinds the plan's lead tables name for it;
  `Tools/use_leads.py --draft` reads those tables, sets `plannedUses` and drafts each entry (it only
  adds; only the owner clears a draft). Such a draft may be complete and shipped cards may open it
  (`ForageSpecies.awaitsUseReview`). A draft whose `sourcingNote` says a person owes it text (candelabra
  aloe's preparation, 27/11/2026) may also be complete, but no shipped card may open it
  (`ForageSpecies.awaitsPerson`); UI tests launch with the debug drawer's "show unverified" switch
  on so they do not depend on which entries are shipped. The report's *Other uses next* section
  batches the drafts still waiting by app group with every lead from the plan (a reviewed entry
  drops out), and splits each group by species or similar use: two or more entries of one genus
  make a sub-batch, every other entry goes by its leading kind (fibre, dye, cosmetics, craft).

## Validation

Per-entry rules live in `ForageSpecies.validationIssues`, split into blocking (fails the
build) and advisory. The editor shows them at the top of each entry, and `CatalogueTests`
enforces the same rules — one definition, so the tool and the build can't disagree.

### Bright magenta means nobody designed it

The owner designs this app. A view built without them, wearing a look nobody chose, reads as
settled once it ships — so anything added to the interface that the owner has not drawn or
asked for is painted bright magenta until they have, via `View.needsDesign()`
(`ForageNZ/Components/NeedsDesign.swift`). The colour is identical in light and dark, so
neither appearance lets it pass. `grep -rn "needsDesign" ForageNZ` is the complete outstanding
list, which is the other half of the point: a placeholder nobody can enumerate is a
placeholder that stays. The psychoactive banner on the species detail screen is the first one.

## Verification status

Every entry carries `sources`. Entries with none are unverified, and
`CatalogueTests.pendingVerification` lists them: a new entry with no sources fails the build
unless declared there, and an id left on the list after being sourced also fails — so the list
can only shrink. The detail screen shows a "Not yet checked" banner until an entry is sourced.

Verified is not the same as finished: 271 entries are sourced **drafts** (see the playbook),
hidden from the app until their safety fields are written and the draft flag cleared.

A third, separate thing: `sourcingNote` says what an entry is still owed and by whom.

## Dependencies

`DesignLibrary` (`github.com/intiMRA/Desing-Library-SPM`, branch **`foraging-app`**) for
`CommonPadding` spacing tokens. That branch is the one that builds for macOS, which is what lets
the CatalogueEditor target link it and use the same tokens as the app; the project is pinned to
it so library changes can be verified from here as they land. Move the pin back to `main` once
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

## Catalogue data

`species.json` is hand-authored. Adding an entry means satisfying `CatalogueTests`, which is
the point: the schema encodes the safety rules.

Known gaps, in rough priority order:

- **Photo coverage is uneven.** 50 of 58 entries carry reviewed CC0/CC-BY photos (198 in
  all, 23 MB of the 40 MB budget), but many are below their target and eight have none. Several are missing the one
  feature that matters most: karaka has no fruit, sweet chestnut has no burr or nut, porcini
  has no pore surface or stem net, hemlock has no shot of its blotched stem, gorse has no
  flower close-up, and kareao has no shoot tip. Those need photographs taken on purpose.
- **Every shipped entry is now sourced**, down from 58 unsourced this morning. Langlands (2024) covers 39, Knox (2013) three more, `Tools/find_sources.py` found
  institutional references for eight, six were sourced by hand, and the last two — group
  pages rather than species — are sourced by the register's answer to what species they
  cover. `pendingVerification` is empty.
- **271 drafts await their safety text** — 187 cite Langlands, 110 cite Knox (35 both), and
  9 came from the registers alone; 255 carry a licensed description. `docs/langlands-fill-in.md` lists what each still needs; the
  Knox drafts have no season at all, because that book states none. Two disagreements with
  Langlands were left conservative on purpose: it treats water celery and ripe black nightshade
  berries as edible; the catalogue says do not eat.
- **No location awareness.** Several entries are regional (cherry guava is northern, rosehip is
  dry-eastern). Region filtering needs a region field on each entry.
- **No live overlays.** Rāhui, MPI biotoxin warnings and LAWA algal-bloom status are all
  referenced in warning copy but not yet fetched. Rāhui in particular should not be aggregated
  without mana whenua involvement. DOC land and marine reserves are now embedded (see
  *Where you are*), but as a static snapshot — boundaries change and the map does not.
- **Seaweed and shellfish are under-served.** The catalogue lists seaweed but the biotoxin
  warning is static text; it should be a live MPI feed.

## Building

```sh
# the macOS editor
xcodebuild test -project CatalogueEditor.xcodeproj -scheme CatalogueEditor -skipMacroValidation \
  -destination 'platform=macOS'

# the model and the CLI — no window, ~2s
swift test
swift run catalogue-tool --normalise && swift run catalogue-tool --check

# the Python tools
.venv/bin/python -m pytest -q Tools/tests
```

`-skipMacroValidation` is required: swift-navigation ships macro plugins, and `xcodebuild`
refuses to run an unapproved one. `Package.resolved` is committed: `DesignLibrary` is
branch-pinned with no tags.

## Disclaimer

This app is an aid to learning, not an identification service. Nothing in it should be treated
as confirmation that something is safe to eat. National Poisons Centre: **0800 764 766**.

# Plan: show the part you use in a photo

**Status:** steps 1–5 done on branch `edible-part-photos` (built 22/12/2026, reviewed by the owner 22–23/12/2026).
842 tags on 342 entries are confirmed and in the app. Of the 903 proposals he said yes to 773 and no to 130; 108
new photos were added for the 50 parts that were left with none ("find better photos for the nos", all approved
23/12/2026). Open: photos for the other parts nobody has photographed (1,441, listed in the report), and step 6,
ellipses, if he wants them.

**Built differently from the plan below:**
- The survey is `catalogue-tool --propose-parts` (Swift), not `Tools/part_photo_survey.py`. It shares
  its reading of the texts with the editor's tag menu and the validation, so all three agree.
- A label's qualifier must be the one the text gives that part, and a label must name a part of the
  plant: "Leaves, raw; the root, cooked" allows "Root — cooked" and blocks "Root — raw". A label that
  leaves the qualifier out, or whose part is only in a sentence saying what not to use, is questioned
  but can be confirmed: the word lists behind both checks are too blunt to overrule a person.
- The app test checks that every shipped mark is confirmed and that food marks are only on food. The
  full rules run in the catalogue, whose export refuses a confirmed mark that breaks one.
- The rules block only on confirmed marks; on a proposal they are advisory, since it never ships.
- A mark on a use blocks when the entry has two uses of that kind: it could not say which it means.
- Editing a confirmed mark's part or ellipse unconfirms it.
- The ellipse is white with a dark halo, not the accent green, which disappears on leaves.
- Circles are off until asked for (owner, 22/12/2026: "it should be toggled not always circled"). The
  cards show the part's label only; the full-screen viewer has a *Circle the part* button, and the
  credit says "part marked by ForageNZ" while the circle shows.
- Photo months come from iNaturalist (`Tools/fetch_photo_months.py`), as the catalogue has none.

**First survey, 22/12/2026:** 903 proposals on 342 entries, all whole-photo tags, none confirmed.
One was removed by hand: fishpole bamboo's "Canes", which its food text only describes.

## Goal

Edible parts and each use's parts are text only: "Young stems, no thicker than about 1.5 cm… also the
leafy side stalks, the flowering heads, the black seeds, and the root, cooked." A forager on a hillside
has to map each phrase onto the plant in front of them. The page should *show* it:

1. **Part photos** — a photo is tagged with the part it shows, and the Edible parts section (and each
   Other use's parts) carries a strip of those photos, each labelled with the part.
2. **Marked photos** — on top of that, an ellipse can point at the part on a photo of the whole plant.

Part photos come first and may turn out to be enough (decision 2). Marks build on them.

## Where things stand (survey, 17/12/2026)

- **Entries that can carry an edible-part mark:** 576 (496 care required, 80 straightforward), with
  2,326 photos; every one has at least one photo. Not eligible for food marks: 123 do not eat, 5
  psychoactive, 24 not food (these can still carry *use* marks, below).
- **Captions already naming a part** (food entries): flower 641, leaves/leaf 772, fruit 223, stem 141,
  cap 78, shoot 66, seed 65, berries 46, gills 36, frond 32, pod 9, nut 8, bulb 7, root 5, tuber 1.
  412 of the 576 food entries have at least one photo whose caption shares a part word with the
  Edible parts text — the cheap first pass. Roots, tubers, young shoots, pods and seeds are badly
  under-photographed.
- **Uses:** 232 entries carry 413 uses, each with its own `parts` text (e.g. harakeke leaves for muka).
- **Licences:** CC BY 2,064, CC BY-NC 492, CC0 393, public domain 3 (NZPCN, deo-ringaal), **CC BY-SA 2**
  (burdock). No ND.
- **App:** `SpeciesDetailView` draws Edible parts as a `textSection`; photos live in
  `Components/SpeciesPhotoStrip.swift` (horizontal strip, caption + credit under each) and its
  `FullScreenPhotoViewer` (zoomable pager, presented through UIKit so the page shows through on
  dismiss). Images decode through `BundledPhoto` and its cache.
- **Model:** `SpeciesPhoto` (fileName, caption, credit, sourceURL) exists **twice** — in
  `Catalogue/Model/` and `App/ForageNZ/Catalogue/Model/` — because the two folders share no files; both
  copies change together, and `catalogue-tool --export` writes only data.
- **Editor:** photos are managed in `CatalogueEditor/PhotoSectionView.swift` (rows, staging, import).

## ⚠️ Why this is a safety surface

A circle on a photo says "eat this bit" more loudly than any sentence. A wrong one is worse than none:
a circle on unripe fruit, on the raw root of a plant only safe cooked, or on the leaves of a plant whose
leaves are poisonous will be believed. Rules (README; memories: edibility states not reports, checklist
rules, months = harvest window):

1. **A mark only shows what the page already says.** Its `part` is a phrase from the text it belongs to
   — `edibleParts.text` for food, that use's `parts.text` for a use — in the text's own words, with the
   text's qualifier where there is one ("Root — cooked", "Berries — ripe"). No mark adds a part, stage
   or preparation. If the text is wrong, fix the text (with a source) first.
2. **No food marks on do-not-eat, psychoactive or not-food entries.** Use marks are allowed on them,
   only against a use's parts text, and drawn and labelled as that use ("Dye: leaves"), never as food.
3. **The stage must match.** Unripe fruit, flowered-out woody stems, old fronds or mature puffballs do
   not get a food mark even if the organ is right. Proposals carry the photo's observation month; one
   outside the entry's `months` window is flagged for a closer look (report, not blocking — a photo
   can be correct out of season, e.g. leaves).
4. **Right species only.** The shipped photos already meet this (research grade, NZPCN, owner's own).
   A photo whose identification is in any doubt is not marked.
5. **The owner verifies every tag and mark.** Claude and the scripts only propose; the editor's
   Confirm is the only thing that makes a mark live (owner, 26/11).
6. **A mark is not an identification.** On any entry with a lookalike card the strip carries one line:
   "Check How to find it and Lookalikes first."
7. **Licences.** Marks are drawn at run time over the untouched file. Allowed on CC0, CC BY, CC BY-NC
   and public domain, with the credit gaining "part marked by ForageNZ" (CC BY's "indicate if changes
   were made"). **Not allowed on CC BY-SA or ND** (share-alike on an annotated rendering is unclear;
   the two burdock frames stay unmarked). Validation enforces this.

## Model (both copies)

```swift
public nonisolated struct PhotoMark: Codable, Sendable, Hashable {
    /// Which text the label comes from: food (`edibleParts`) or one of the entry's uses.
    public enum Scope: Codable, Sendable, Hashable { case food, use(UseKind) }
    public let scope: Scope
    /// The part this photo shows, in the words of that text (folded match, see Validation).
    public let part: String
    /// Ellipse around the part in unit image coordinates (0…1, origin top-left); nil = the whole photo
    /// shows the part (a part photo).
    public let region: UnitRect?
    /// false until the owner confirms it in the editor; every proposal lands as false.
    public let reviewed: Bool
}
// SpeciesPhoto gains: public let marks: [PhotoMark]   (decodeIfPresent, omitted from JSON when empty)
```

- **Unreviewed marks never ship, and never block.** The old plan made `reviewed: false` on a shipped
  entry a blocker — with hundreds of proposals sitting in species.json that would block every export.
  Instead `catalogue-tool --export` drops unreviewed marks from the app copy, and the report counts
  them as the review queue. Validation still blocks an *unreviewed mark in the app copy* (a test, so an
  export bug can't leak one).
- Existing photos keep their bytes: `marks` is omitted when empty, and the JSON writer round-trip test
  (`sources.dump_catalogue` / the Swift normaliser) must stay byte-identical for unmarked photos.
- Marks belong to the photo, so they follow reordering and re-captioning; deleting a photo deletes them.

## Validation (`SpeciesValidation`, both targets)

Blocking:
- a food mark on a doNotEat, psychoactive or notFood entry;
- a use mark whose `UseKind` the entry has no use for;
- a `part` not found in its text after folding (case, macrons, hyphens, plural "-s/-es", the same
  folding as search);
- a region outside 0…1, with zero size, or covering more than ~90% of the photo (use "whole photo");
- a mark on a CC BY-SA, ND or unknown-licence photo;
- (app copy only) any mark with `reviewed: false`.

Report only (`catalogue_report.py`, new "Part photos" section):
- review queue: proposals per group, waiting for the owner;
- parts named in a text with no reviewed photo — the to-do list for staging;
- proposals whose photo month falls outside the entry's harvest window;
- the same part marked on several photos of one entry (fine, worth a look).

## App (design needs the owner's go before it ships)

- **Edible parts section:** a horizontal strip under the text, built from `SpeciesPhotoStrip`'s card
  (same size tokens from `Layout`, same caption/credit, same `BundledPhoto` cache), filtered to photos
  with a reviewed food mark. The label chip shows the part ("Young stems"). Tapping opens
  `FullScreenPhotoViewer` on that photo, with the mark drawn.
- **Other uses:** each use with marked photos gets the same strip under its Parts line.
- **Mark drawing:** a SwiftUI `Canvas`/`Shape` overlay (not baked into pixels): a 3 pt ellipse stroke in
  a design-library accent with a dark halo so it reads on pale flowers and dark leaves in light and dark
  mode; no fill. In the full-screen viewer the overlay must zoom and pan with the image (it sits inside
  the zoomed content, not over the scroll view).
- **Main photo strip:** shows marks too (owner 26/11) with the same overlay and chip, so a marked photo
  looks the same everywhere.
- **Accessibility:** VoiceOver reads "Photo, part shown: young stems" (food) or "Photo, dye: leaves"
  (use); the chip text is the label. Dynamic Type for the chip.
- **SwiftUI only** for the new views (memory: SwiftUI over UIKit); view state in the existing view model.
- **Before you eat:** no change in this plan. A later option is a "see the part" thumbnail next to an
  identify check — not proposed here.

## Editor (CatalogueEditor)

- In `PhotoSectionView`, each photo row gets **Tag part**: a menu of phrases taken from the entry's
  Edible parts text and each use's parts text (split on commas, "and", semicolons), plus free text
  validated as above. "Whole photo" creates a part photo with no region.
- **Mark** opens the photo larger; drag to draw the ellipse, drag handles to adjust.
- A **review mode** lists the entry's unreviewed proposals one at a time with Confirm / Edit / Reject;
  Confirm is the only thing that sets `reviewed: true`. A group filter makes group-by-group review easy.
- Mark blockers show in the Safety tab with the other edibility blockers.

## Content work (after the code ships)

1. **Caption survey script** (`Tools/part_photo_survey.py`): for each eligible entry, split the Edible
   parts and use parts text into phrases and propose a *whole-photo tag* where a caption names the
   part in the text's own words ("Ripe fruit" ↔ "ripe fruit"). Writes proposals with `reviewed: false`;
   no image is looked at. Expected yield: tags on roughly 400 entries.
2. **Owner review, group by group** (memory: group-by-group review) in the editor's review mode —
   confirm, edit or reject each tag. Nothing ships unconfirmed.
3. **Missing parts:** for parts with no photo (roots, tubers, young shoots, pods, seeds), stage frames
   through `Tools/fetch_catalogue_photos.py` (research grade, CC0/CC BY; never `--write` after review;
   captions in house style). Owner photo curation stands: removed photos are not re-added for this.
4. **Ellipses (only if decision 2 says so):** Claude views each part photo where the part is small or
   shares the frame with inedible parts, and proposes a region; the owner confirms each one. No cheaper
   route is as accurate, so this is the expensive step and is done last, group by group.

## Tests

- `SpeciesValidationTests` (catalogue package): each blocking rule, plus a valid food mark, a valid use
  mark on a do-not-eat entry, and a whole-photo tag.
- Export test: unreviewed marks are dropped from the app copy; reviewed ones survive byte-for-byte.
- JSON round-trip: unmarked photos' bytes unchanged in both copies.
- App `CatalogueTests`: every shipped mark passes validation and none is unreviewed.
- A UI test of the Edible parts strip (one whole-photo tile, one marked tile) and of the overlay in the
  full-screen viewer; design-reviewer gate on the views.
- Targeted runs while building; the full suite before push (memory: test scope).

## Build order and size

| Step | What | Rough size |
|---|---|---|
| 1 | `PhotoMark` model in both copies, validation, export filtering, tests | small |
| 2 | Editor: tag menu, ellipse drawing, review mode | medium |
| 3 | App: Edible parts / use strips, overlay in strip and viewer, accessibility (owner design sign-off) | medium |
| 4 | Survey script + first proposals (tags only) | small |
| 5 | Owner review group by group; staging of missing parts | long, owner time |
| 6 | Ellipses, if decided | long, Claude + owner time |

Steps 1–3 ship together behind no flag: with zero reviewed marks the app looks exactly as today, so the
code can merge before any content.

## Decisions

Settled (owner, 26/11/2026):
1. Claude proposes, the owner verifies every tag and mark; the caption survey is the cheaper way to
   propose tags; ellipses need someone looking at the photo.
2. Circles or part photos only: decided during the build, once part photos are in use.
3. Marks show on the main photo strip too.
4. Poisonous-part marks ("don't eat this bit"): out of this plan.
5. Order: after `useful-plants.md` (done), and only when the owner says to build.

Settled (owner, 22/12/2026):
- **A. Use marks:** food and uses from the start.
- **B. CC BY-SA photos:** kept unmarked.
- **C. Strip placement:** under the Edible parts text, and under each use's parts.
- **D. Review queue:** in species.json as `reviewed: false`, dropped at export.

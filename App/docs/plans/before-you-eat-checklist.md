# Plan: "Before you eat" checklist

Status: built 15/12/2026 (`FieldGuide/ChecklistView.swift`), shipped in 1.2.

## Goal

On a species page, a checklist the forager works through with the plant in front of them:
the identification checks, then one check per lookalike, then the safety points. Every box
must be ticked before the list says "done", and "done" never means "safe to eat": it means
"you have checked everything this guide knows to check".

This fits the app's rule better than anything else: it tells you what to check and never
what the plant is.

## Why it needs catalogue work first

Today `identification` is one paragraph of sourced prose and each `Lookalike.howToTell` is
prose comparing two plants. A checklist needs short, single-feature checks ("leaflets 3–7,
pale underneath"). Splitting prose into checks by code would turn a sourced sentence into an
unsourced one, so the checks are written in the catalogue, each carrying the source of the
prose it comes from.

## Catalogue changes

- New optional field `checks: [Check]` on an entry, where `Check` is `{ text, kind, sources }`
  and `kind` is `identify`, `lookalike(entryID)` or `safety`.
- Every check restates a phrase already in the entry's sourced text (identification,
  lookalike card, warnings). No new claims, so no new research per check.
- Validation (blocking): a lookalike check must name an entry that is one of the species'
  lookalikes; an entry whose worst lookalike risk is deadly must have at least one lookalike
  check per deadly lookalike; a `doNotEat` entry gets no checklist (there is nothing to clear).
- Editor: a Checks section with an "add from this text" helper that pre-fills a check from a
  selected sentence.

## App

- A "Before you eat" button on species pages that have checks, under the caution badge.
- A sheet with grouped toggles (Identify, Not a lookalike, Safety), the lookalike rows naming
  and linking the other species. Progress shown, not a score.
- Finished state text: "You've checked everything this guide lists. If any check was
  uncertain, don't eat it." Plus the Poisons Centre line.
- State is per session only (not saved): a ticked list from last week must not carry over to
  a different plant.
- View model `ChecklistViewModel` (`@Observable @MainActor`), sheet case on the species
  screen's `Sheet` enum.

## Order of work

1. Model + validation + editor field (catalogue).
2. Write checks for the deadly-lookalike pairs first (hemlock / wild carrot, tutu, death cap,
   karaka…), then care-required entries. Group by group, owner review per group.
3. App sheet, unit tests on the view model, one UI test.
4. Ship with only the entries that have checks; the button is hidden elsewhere.

## Questions for the owner

- Wording of the finished state.
- Whether straightforward entries with no lookalikes get a checklist at all (proposal: no).
- Size: the deadly pairs alone are about 40 entries of writing.

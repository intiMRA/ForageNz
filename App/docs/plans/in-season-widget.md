# Plan: In season widget

Status: proposal for the owner's review (15/12/2026). Nothing built.

## Goal

A home-screen and lock-screen widget showing what's in season this month: a few species with
their photo, name and caution badge. Tapping a species opens its page; tapping elsewhere
opens the In season tab.

## Design

- A WidgetKit extension target. The catalogue (`species.json` and the photos it needs) is read
  from the app bundle through an App Group container: the app copies a small widget snapshot
  (ids, names, caution, months, one thumbnail per species) on launch when the catalogue
  version changes. The widget never loads the full catalogue (memory limits).
- Timeline: one entry per month boundary, so the widget changes on the 1st without the app
  running.
- Sizes: small (one species, rotating daily among the month's), medium (three), large (six),
  lock-screen rectangular (names only).
- Choice of species: straightforward and care-required entries with this month in their
  window, excluding year-round ones; do-not-eat entries never shown (the widget is a
  prompt to go looking, not a safety surface). Optional configuration (App Intents): limit to
  one of the user's lists.
- Caution badge always visible on every species shown.
- Deep links through the existing router (`forage://species/<id>`, `forage://inseason`).
- Tests: snapshot builder unit-tested (month selection, exclusions, size limits); widget
  previews checked on iPhone and iPad.

## Order of work

1. App Group, snapshot builder and tests.
2. Widget target with medium size, deep links.
3. Other sizes and the list configuration.
4. Screenshots for the owner (design sign-off).

## Questions for the owner

- Show care-required species, or only straightforward ones (proposal: both, with badges)?
- Does the extra target's size matter (photos are thumbnails only, small)?

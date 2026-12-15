# Plan: "Check again" on a find

Status: proposal for the owner's review (15/12/2026). Nothing built.

## Goal

When you log a find that isn't ready (fruit still green, too early), mark it "check again"
and pick a month, defaulting to the species' next harvest month. In that month you get one
reminder for that spot, and the map shows the pin as "due". After you visit, clear it or set
the next month.

## Design

- `StoredFind.checkAgainMonth: Int?` and `checkAgainYear: Int?` (additive, optional,
  CloudKit-safe; no migration).
- Find card: a "Check again" button opening a month picker. The picker suggests the next
  month in the species' harvest window and shows the window, but any month can be chosen.
  Year-round species default to next month.
- Map: due finds get a distinct pin treatment (design change, screenshots before/after for
  the owner). The list fallback sorts due finds first.
- Reminder: shares the local-notification scheduler from `season-reminders.md` (one
  notification per month listing due finds by species name; no locations in the
  notification text, since lock screens are visible to others). Tap opens the Map tab
  filtered to due finds.
- Nothing about the spot leaves the device beyond the user's own optional iCloud sync.
- Tests: view model tests for the default month, year wrap, clearing; scheduler tests.

## Order of work

Best built after season reminders (shared scheduler and permission flow).

1. Model fields, find card button and picker.
2. Due pin style (owner sign-off), list fallback ordering.
3. Notification via the shared scheduler.

## Questions for the owner

- Should a due find also appear on the In season tab (proposal: a small "Your spots due this
  month" section, only when there are any)?

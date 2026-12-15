# Plan: season reminders for listed species

Status: proposal for the owner's review (15/12/2026). Nothing built.

## Goal

A list can be set to remind you: on the 1st of a month, one local notification names the
species on that list coming into season that month ("Elderflower and wild fennel are in
season this month"). Tapping it opens the list. Off by default.

## Design

- Local notifications only (`UNUserNotificationCenter`), scheduled on device from the
  catalogue's months. No server, no network, nothing leaves the phone (privacy page stays
  true).
- Per list toggle "Remind me when these come into season", stored on the list
  (`StoredSpeciesList.remindsOfSeason: Bool = false`, a CloudKit-safe additive field).
- A `SeasonReminderScheduler` computes the next 12 months of notifications for all lists
  with reminders on and replaces the pending set whenever a list, its entries or the toggle
  changes, and on launch. One notification per month at most across all lists, 9:00 local.
- Year-round species (empty months) are never mentioned: they don't "come into season".
- Permission asked only when the first toggle is switched on, with a plain explanation; if
  denied, the toggle shows how to enable it in Settings.
- Notification text names species only; no "ready to eat" wording.
- Tests: the scheduler is pure (lists + catalogue + calendar → requests), unit-tested for
  month boundaries, year-round species, December→January and several lists sharing a species.

## Order of work

1. Model field + scheduler + tests.
2. List toggle, permission flow, notification tap routing to the list.
3. Privacy page and App Privacy answers re-checked (still "Data Not Collected").

## Questions for the owner

- Day and time (proposal: the 1st at 9:00)?
- Per list, or one global switch for all lists (proposal: per list)?

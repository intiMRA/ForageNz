# Plan: species cross-links in text

Status: proposal for the owner's review (15/12/2026). Nothing built. Expands
`App/TEXT-LINKS-IDEAS.md` §3.

## Goal

Where a species page's text names another entry, the name is a link to that entry. The case
that matters is safety: a lookalike card or warning that says "unlike hemlock" takes the
reader straight to hemlock's page.

## Catalogue

- Links are written in the text as markdown with an app scheme:
  `[hemlock](forage-species:hemlock)`. The id is the catalogue's string id.
- Validation (blocking): every `forage-species:` id must exist (`CatalogueReferences`
  already checks ids in lookalikes and associations; add text links to it).
- A tool pass proposes links: for each entry, find other entries' common names in its
  lookalike, warning, identification and summary text. It reports; the owner (or I, after
  his go) accepts per group. Lookalike cards and warnings first.
- `PublicSources` export keeps the markdown; nothing else in the export changes.
- Editor shows links as links and has an "insert species link" picker.

## App

- Render those fields with `AttributedString(markdown:)` (runtime strings don't parse
  markdown in `Text`), tinted from the design system.
- On the species page, `.environment(\.openURL, OpenURLAction { … })`: a `forage-species:`
  URL calls `router.push(.species(id))` and returns `.handled`; anything else
  `.systemAction`. Same pattern as the existing web links.
- Unit test: every link in the shipped catalogue resolves. UI test: tapping the hemlock link
  on wild carrot opens hemlock.

## Order of work

1. Model support and validation, editor rendering.
2. Proposal tool; lookalike cards and warnings across the catalogue (owner review).
3. App rendering and routing, tests.
4. Later, optionally, identification and summary text.

## Questions for the owner

- Link only the first mention per field (proposal: yes, less noise)?
- Link entries in recipe text too (proposal: no)?

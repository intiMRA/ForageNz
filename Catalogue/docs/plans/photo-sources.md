# Plan: more places to get photos from

**Status:** plan only, written 25/12/2026 (owner: "add a plan to add those sites as sources for more
photos if they are actually good"). Nothing built. Step 1 is already running as the part-photo search
of 25/12/2026; its results decide which sources go further.

## Why

`Tools/fetch_catalogue_photos.py` reads one place: research-grade iNaturalist observations under
CC0, CC BY or CC BY-NC. The part-photo rounds (22–25/12/2026) kept finding photos that this tool
cannot see, from throwaway scripts in `.part-review/`. Each time a source looked used up, a wider one
had more. The sources that prove good should be in the tool, so every future photo search uses them.

## The sources

| Source | What it adds | Species checked by | Licences | Known cost |
|---|---|---|---|---|
| iNaturalist, share-alike photos | The same site, a pool never read (alexanders: 517 photos) | Community (research grade) | CC BY-SA, CC BY-NC-SA | None beyond the share-alike terms |
| iNaturalist, notes and tags search | Photos whose observer wrote "root", "seed", "resin" | Community | All five | One call a word |
| iNaturalist, older photos | Past the newest 2,500 a plant | Community | CC0, BY, BY-NC | Slow: thousands of thumbnails a plant |
| Wikimedia Commons | Cut wood, resin, roots, seeds, market produce: parts off the plant | Nobody: the uploader's word | CC0, BY, BY-SA, public domain | 10 calls a minute; search often answers "too busy" |
| Pl@ntNet (through GBIF) | European plants, with an organ tag | Nobody: the app's guess, accepted by the user | CC BY-SA | Species errors are common |
| Other observation sites through GBIF (Arter.dk, naturgucker, NatureMapr, Artsobservasjoner) | European and Australian records | The site's own review, which varies | Per photo, mostly CC BY | Small numbers a plant |
| Flickr, through Openverse | Garden, food and craft photos | Nobody: the photographer's caption | CC BY, BY-SA, BY-NC | Needs a free key registered with an email |
| Observation.org | Large European pool | Site validators | **No-derivatives: cannot be used** | Not a candidate |

## Step 1 — measure them (running now)

For each source, from the round of 25/12/2026, record in this file:

- photos offered, photos picked, photos I refused at full size, photos the owner approved;
- **wrong species** found among the picks (the number that matters most);
- parts it filled that no earlier source had filled;
- hours it took.

**A source is "actually good" when** the owner approves at least one in five of its picks, no approved
photo is later found to be the wrong species, and it fills parts nothing else did. A source that fails
stays a one-off script and this plan says why.

## Step 2 — the rules each source must meet

These apply to every source that goes into the tool. They are the catalogue's existing rules, not new
ones.

1. **Licence is checked per photo**, never per site. No-derivatives is refused. Share-alike is used
   only where no CC0, CC BY or CC BY-NC photo shows the same thing (owner, 24/12/2026).
2. **The credit names the photographer, the licence and the site**, and the entry's sources line has
   the photo's own page. A share-alike or non-commercial photo must be findable by a text search of
   the credits.
3. **Species.** Community-checked sources (iNaturalist) can be offered as they are. For every other
   source the candidate is shown beside the entry's own photos and offered only when the plant plainly
   matches; for a part off the plant, where that cannot be judged, the photo's own page must name the
   species and the owner sees that title on the review page.
4. **New Zealand first.** Overseas photos fill what New Zealand records do not show, and the caption
   names the country when it is known.
5. **Nothing ships unreviewed.** Every photo from every source goes through the owner's review page.
6. **An error is not an empty result.** A throttle, a timeout or a "too busy" answer is retried and, if
   it still fails, reported as a failure. It is never recorded as "no photos" (this happened twice,
   with Commons on 23/12 and iNaturalist on 24/12).

## Step 3 — build

For the sources that pass step 1:

1. `Tools/sources.py`: a `PhotoSource` case per source, and a second licence set for share-alike,
   separate from `Licence`, so the ordinary fetch keeps preferring the three free licences. The
   existing enum is not widened.
2. One module per source under `Tools/photo_sources/`, each with the same small interface: given a
   species and a part, return candidates (`url`, `thumb`, `licence`, `attribution`, `page`, `place`,
   `species_checked`). The throttle and the retry live in the module.
3. `fetch_catalogue_photos.py --sources inat,inat-sa,commons,…`: default stays iNaturalist free
   licences. The wider sources are asked only for an entry or part that the default left empty, in the
   order of the table above, so the best-checked source is always tried first.
4. Ranking by part (the CLIP ranking from `.part-review/rank.py`) moves into `Tools/part_photos.py`
   as an optional step, since it needs the bake-off environment.
5. The staging manifest records the source of every candidate, so the same photo is never offered
   twice and the step-1 numbers can be kept up to date.
6. Tests: licence parsing for each site's wording, the "error is not empty" rule, the fallback order,
   the credit format. No network in tests; recorded responses only.
7. The review page (`.part-review/page3.py`, `page4.py`) becomes one tool in `Tools/`, showing the
   source, the licence and, for unchecked sources, the photo's own title.

## Step 4 — use it

- Re-run for the entries with fewest photos and for the draft entries waiting on photos.
- Flickr only if the owner registers a key.
- Record in `README.md` which sources the tool reads and what each one's species check is worth.

## Calls for the owner

- **Flickr:** register a free Openverse key, and with which email?
- **Pl@ntNet:** on the first uses round I refused every Pl@ntNet pick, because nobody confirms the
  species. If step 1 shows the same, I recommend leaving it out for good.
- **Where the new photos may go:** part photos only (as now), or the main photo strip too? I recommend
  part photos only until step 1 has a wrong-species count.

## Step 1 results

To be filled in when the round of 25/12/2026 is reviewed.

| Source | Offered | Picked | Refused by me | Approved | Wrong species | New parts filled |
|---|---|---|---|---|---|---|
| iNaturalist share-alike + notes search | 3,786 | 64 | 34 | 30 | 0 | 28 |
| iNaturalist older photos | 3,600 | 65 | 10 | 51 (2 no) | 1 | 41 |
| Commons text search | 610 | 27 | 4 | 24 | 2 | 20 |
| GBIF other sites | 1,654 | 11 | 6 | 2 | 1 suspected | 2 |
| Flickr and others through Openverse (26/12, 98 part groups) | 163 | 2 | 1 | 1 | 0 | 1 |
| iNaturalist observations awaiting identification (26/12) | about 1,900 | 38 | 16 | 22 | 0 found; species is the observer's word | 21 |
| Commons text search in German, French, Spanish, Russian (27/12) | 92 | 0 | 0 | 0 | – | 0 |

Counted on 26/12/2026 from the review rounds of 25–26/12. "Offered" is what reached the contact sheets (the best 24 a part after ranking), not everything read. Six food picks, four of them from GBIF, still wait on the owner's review.

Verdict by the rule above (at least 1 in 5 picks approved, no wrong species, parts nothing else filled):

- **iNaturalist older photos: good.** 51 of 65 picks approved, 41 parts filled. The one wrong plant was a misidentified research-grade record.
- **iNaturalist share-alike and notes search: good.** 30 of 64 approved, 28 parts filled, no wrong species. Half of its picks were refused by me, mostly green needles and leaves on labels that ask for something else.
- **Commons text search: good, with a species check.** 24 of 27 approved and it is the only source of parts off the plant (cut wood, resin, dug roots, seeds). Two wrong or unnamed species were caught before review, so every Commons pick needs its file title read.
- **Flickr through Openverse: not worth building.** 163 photos for 30 of 98 part groups, and one showed the part (a Canary Island palm tapped for sap). The rest are whole trees, outer bark, flowers and garden shots. The free key (registered 26/12) allows 10,000 searches a day; without one the limit is 10.
- **iNaturalist observations awaiting identification: good, with a warning.** 22 of 38 picks approved, 21 parts filled, from photos the research-grade searches never see. The species is unconfirmed, so each pick must be compared with confirmed photos and the owner told.
- **Commons in other languages: nothing.** 92 photos, none showing a part the English search had missed.
- **GBIF other sites: not worth building.** 2 approved from 1,654 offered. The photos are whole plants in the field, and species are unconfirmed.

Found while measuring: iNaturalist answers with a server error when one broken record is in the page. Seven common plants failed every round at the same record until the search read smaller pages and stepped over it. Any module built from this plan needs that handling.

Earlier rounds (24–25/12/2026) used Commons categories and Pl@ntNet too. Their counts are to be
compiled from `.part-review/decisions-7..10.json` and `drop.txt` at the same time. Two things are
already known: one Commons pick was filed under a different species than the entry (mountain grape,
caught before review), and I refused every Pl@ntNet pick in the two uses rounds.

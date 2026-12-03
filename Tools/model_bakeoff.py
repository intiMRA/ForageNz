"""Bake-off: how well do open photo-ID models name New Zealand plants and fungi from random people's photos?

Plan: docs/plans/plantnet.md, "Model bake-off on random iNaturalist photos". Runs on the Mac only;
nothing here ships in the app. Needs the separate `.venv-bakeoff` (torch, pybioclip):

    .venv-bakeoff/bin/python Tools/model_bakeoff.py fetch            # photo sets + NZ name list
    .venv-bakeoff/bin/python Tools/model_bakeoff.py run bioclip2     # also: bioclip1
    .venv-bakeoff/bin/python Tools/model_bakeoff.py report           # writes docs/model-bakeoff.md
    .venv-bakeoff/bin/python Tools/model_bakeoff.py fixtures         # the app's identifier test cases

Photo sets (fixed seed, so a run repeats):
  * catalogue set: per catalogue entry, up to PER_ENTRY random iNaturalist observations — New Zealand,
    research grade, wild, openly licensed, created after CREATED_AFTER (after the models' training
    snapshot, so no photo can be one the model learnt from), at most PER_OBSERVER per observer;
  * stranger set: STRANGERS random NZ wild species with no catalogue entry, one observation each.

The models choose among every species iNaturalist has research-grade wild NZ records of (plants,
fungi, brown algae), so a stranger can get its own name instead of the nearest guide entry.
Photos and intermediate JSON live in the gitignored `.bakeoff-cache/`.
"""
from __future__ import annotations

import argparse
import collections
import json
import random
import statistics
import sys
import time
import unicodedata
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parent.parent
CATALOGUE = ROOT / "ForageNZ/Catalogue/species.json"
CACHE = ROOT / ".bakeoff-cache"
PHOTOS = CACHE / "photos"
REPORT = ROOT / "docs/model-bakeoff.md"

INAT = "https://api.inaturalist.org/v1"
NZ_PLACE = 6803
LICENCES = "cc0,cc-by,cc-by-nc,cc-by-sa"
# BioCLIP 2's TreeOfLife-200M uses the GBIF occurrence snapshot of 01/05/2024 (dataset card);
# BioCLIP 1's TreeOfLife-10M is older. Two months' margin for iNaturalist → GBIF export lag.
CREATED_AFTER = "2024-07-01"
ICONIC_ROOTS = {"Plantae": 47126, "Fungi": 47170, "Phaeophyceae": 48220}
PER_ENTRY = 10
PER_OBSERVER = 2
STRANGERS = 500
SEED = 20261203
USER_AGENT = "ForageNZ-bakeoff/1.0 (offline field-guide research script)"

# Label sets a model chooses among. "all": every NZ wild plant, fungus and brown alga. "field": what
# an identifier pointed at a plant or a mushroom would offer — plants, brown algae, and only the
# mushroom-forming fungi (Agaricomycetes, Pezizomycetes). Rusts, mildews and lichens are left out:
# their iNaturalist photos show the host plant, so they steal plant photos.
MUSHROOM_CLASSES = {50814, 152032}
LABEL_SETS = ("all", "field")

# BioCLIP 2.5 Huge (MIT, ViT-H/14, 2026) ships no species embeddings yet, so they are built here
# from BioCLIP 2's TreeOfLife-200M names for the same NZ species. Its training set is TreeOfLife-200M
# plus 19M images of unstated date, so some test photos may be in its training data: treat its
# numbers as an upper bound.
BIOCLIP25 = "hf-hub:imageomics/bioclip-2.5-vith14"
MODELS = {
    "bioclip2": "hf-hub:imageomics/bioclip-2",
    "bioclip1": "hf-hub:imageomics/bioclip",
    # University of Waikato's Aotearoa Species Classifier, the small model the mobile apps use
    # (release model-small-onnx-fp32-384-v1.0, 14,991 NZ species, CC BY-NC 4.0). Trained on GBIF
    # research-grade NZ data downloaded 30/08/2023 (Frank et al., PMC12315217), so the test photos
    # (after CREATED_AFTER) are not in its training data. The Nov 2026 model is not used: it was
    # trained on the same iNaturalist photos this test uses.
    "bioclip25": BIOCLIP25,
    "waikato": "https://github.com/Waikato/aotearoa-species-classifier/releases/download/"
               "model-small-onnx-fp32-384-v1.0/species_classifier_fp32_384_384.onnx",
}
WAIKATO_LABELS = ("https://raw.githubusercontent.com/Waikato/aotearoa-species-classifier/main/"
                  "wit-app/assets/labels/species_14991_metadata.json")
WAIKATO_SHA256 = "1905b995f53f58cfab8c611c388ff670bab2dcb5019e8cceec0937e9f0291e68"
WAIKATO_TEMPERATURE = 1.3034  # wit-app/lib/globals.dart, per the release notes
EDIBLE = {"straightforward", "careRequired"}

# Recorded top-5 lists of both models for photos the app's identifier rules are tested on
# (ForageNZTests/IdentifierRulesTests.swift). Each case is one bake-off photo, chosen for the rule
# it exercises; the test states what the rules must answer for it.
FIXTURES = ROOT / "ForageNZTests/Fixtures/identifier-cases.json"
FIXTURE_CASES = {
    "karaka-agreed": 337135456,          # both models sure of karaka, a do-not-eat entry
    "karaka-over-macadamia": 337917493,  # BioCLIP 2 prefers macadamia; only karaka is shared
    "hemlock-unmatched": 369890128,      # BioCLIP 2 says celery at 0.16; hemlock only in Waikato's top 5
    "hemlock-stranger": 336514551,       # both agree on a non-guide ragwort; hemlock in BioCLIP's top 5
    "downy-milk-cap-as-fairy-ring": 276447725,  # shared fairy ring; the milk cap misses the 0.2 cut
    "death-cap-unmatched": 275444511,    # no shared name; death cap only in BioCLIP's top 5 at 0.29
    "alexanders-bioclip-alone": 319854536,   # BioCLIP 2 at 0.98, Waikato unsure; hemlock in Waikato's top 5
    "coconut-milkcap-bioclip-alone": 344358748,  # mushroom above the 0.95 bar
    "coconut-milkcap-below-bar": 269258587,      # mushroom at 0.93, under the 0.95 bar
    "sea-lettuce-bioclip-alone": 243511849,  # seaweed at 0.82, over the 0.8 bar
    "stranger-as-manuka": 340230341,     # Leptospermum repo, not in the guide, named as mānuka
}
DANGER = {"doNotEat"}

session = requests.Session()
session.headers["User-Agent"] = USER_AGENT


def fold(name: str) -> str:
    """Genus + epithet, lower case, no hybrid sign or accents: the key names are compared on."""
    name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    words = [w for w in name.replace("×", " ").lower().split() if w not in {"x", "subsp.", "var."}]
    return " ".join(words[:2])


def inat_get(path: str, **params) -> dict:
    """GET from the iNaturalist API at no more than one request a second, retrying on 429/5xx."""
    for attempt in range(5):
        time.sleep(1.0)
        r = session.get(f"{INAT}/{path}", params=params, timeout=60)
        if r.status_code == 200:
            return r.json()
        if r.status_code in (429, 500, 502, 503):
            time.sleep(10 * (attempt + 1))
            continue
        r.raise_for_status()
    raise RuntimeError(f"iNaturalist kept failing on {path}")


def load_json(name: str):
    return json.loads((CACHE / name).read_text())


def save_json(name: str, data) -> None:
    CACHE.mkdir(exist_ok=True)
    (CACHE / name).write_text(json.dumps(data, ensure_ascii=False, indent=1))


# ---------------------------------------------------------------- fetch

def nz_species() -> list[dict]:
    """Every species with research-grade wild NZ observations under the iconic roots."""
    out = {}
    for root_name, root_id in ICONIC_ROOTS.items():
        page = 1
        while True:
            data = inat_get("observations/species_counts", place_id=NZ_PLACE, taxon_id=root_id,
                            quality_grade="research", captive="false", per_page=500, page=page)
            for row in data["results"]:
                t = row["taxon"]
                if t.get("rank") == "species":
                    out[t["id"]] = {"id": t["id"], "name": t["name"], "root": root_name,
                                    "count": row["count"], "ancestors": t.get("ancestor_ids", [])}
            if page * 500 >= data["total_results"]:
                break
            page += 1
    return sorted(out.values(), key=lambda t: t["name"])


def entry_taxon_id(entry: dict) -> int | None:
    url = entry.get("moreImagesURL") or ""
    tail = url.rstrip("/").rsplit("/", 1)[-1]
    if tail.isdigit():
        return int(tail)
    data = inat_get("taxa", q=entry["scientificName"], rank="species", per_page=5)
    for t in data["results"]:
        if fold(t["name"]) == fold(entry["scientificName"]):
            return t["id"]
    return None


def sample_observations(taxon_id: int, rng: random.Random, limit: int) -> list[dict]:
    """Up to `limit` qualifying observations from a random 200-observation page of all of them.

    A random page, not the newest page: the newest 200 of a common species are all from the last
    month or two, which would skew the photos to one season (reviewer, 03/12/2026).
    """
    query = dict(taxon_id=taxon_id, place_id=NZ_PLACE, quality_grade="research", captive="false",
                 photo_license=LICENCES, created_d1=CREATED_AFTER, order_by="id")
    total = inat_get("observations", per_page=0, **query)["total_results"]
    if not total:
        return []
    pages = min((total + 199) // 200, 10_000 // 200)  # the API serves at most 10,000 results deep
    obs = inat_get("observations", per_page=200, page=rng.randint(1, pages), **query)["results"]
    rng.shuffle(obs)
    picked, per_observer = [], collections.Counter()
    for o in obs:
        if not o.get("photos") or o["taxon"]["id"] != taxon_id:
            continue
        login = o["user"]["login"]
        # photo_license matches when ANY photo qualifies, so pick a qualifying one explicitly.
        p = next((ph for ph in o["photos"] if (ph.get("license_code") or "") in LICENCES.split(",")), None)
        if p is None or per_observer[login] >= PER_OBSERVER:
            continue
        per_observer[login] += 1
        picked.append({"obs": o["id"], "taxon": taxon_id, "name": o["taxon"]["name"],
                       "observer": login, "licence": p.get("license_code"),
                       "photo": p["url"].replace("/square.", "/medium."),
                       "url": f"https://www.inaturalist.org/observations/{o['id']}",
                       "created": o.get("created_at", "")[:10]})
        if len(picked) == limit:
            break
    return picked


def download(item: dict) -> None:
    path = PHOTOS / f"{item['obs']}.jpg"
    if path.exists():
        return
    for attempt in range(3):
        try:
            r = session.get(item["photo"], timeout=60)
            r.raise_for_status()
            path.write_bytes(r.content)
            return
        except requests.RequestException:
            time.sleep(5 * (attempt + 1))
    print(f"  photo failed: {item['url']}", file=sys.stderr)


def cmd_labels(_args) -> None:
    """Refetch only the NZ name list (with ancestry), keeping the catalogue taxa appended by fetch."""
    labels = nz_species()
    have = {t["id"] for t in labels}
    for e in load_json("entries.json"):
        if e["taxon"] and e["taxon"] not in have:
            labels.append({"id": e["taxon"], "name": e["name"], "root": "catalogue", "count": 0, "ancestors": []})
    save_json("labels.json", labels)
    print(f"NZ wild species list: {len(labels)}")


def label_subset(labels: list[dict], which: str) -> list[dict]:
    if which == "all":
        return labels
    return [t for t in labels if t["root"] != "Fungi" or MUSHROOM_CLASSES & set(t.get("ancestors", []))]


def cmd_fetch(_args) -> None:
    rng = random.Random(SEED)
    catalogue = json.loads(CATALOGUE.read_text())

    labels = nz_species()
    print(f"NZ wild species list: {len(labels)}")

    entries = []
    for e in catalogue:
        tid = entry_taxon_id(e)
        entries.append({"id": e["id"], "name": e["scientificName"], "taxon": tid,
                        "group": e["group"], "origin": e["origin"], "caution": e["caution"],
                        "lookalikes": [l["entry"] for l in e.get("lookalikes", [])]})
    catalogue_taxa = {e["taxon"] for e in entries if e["taxon"]}
    catalogue_names = {fold(e["name"]) for e in entries}
    label_ids = {t["id"] for t in labels}
    for e in entries:  # a guide species the list missed must still be choosable
        if e["taxon"] and e["taxon"] not in label_ids:
            labels.append({"id": e["taxon"], "name": e["name"], "root": "catalogue", "count": 0})
    save_json("labels.json", labels)

    photos = []
    for n, e in enumerate(entries, 1):
        if not e["taxon"]:
            print(f"  no iNaturalist taxon for {e['id']}", file=sys.stderr)
            continue
        for item in sample_observations(e["taxon"], rng, PER_ENTRY):
            photos.append({**item, "set": "catalogue", "entry": e["id"]})
        if n % 50 == 0:
            print(f"  catalogue entries sampled: {n}/{len(entries)}")

    strangers = [t for t in labels if t["id"] not in catalogue_taxa and fold(t["name"]) not in catalogue_names
                 and t["root"] != "catalogue"]
    rng.shuffle(strangers)
    taken = 0
    for t in strangers:
        if taken == STRANGERS:
            break
        items = sample_observations(t["id"], rng, 1)
        if items:
            photos.append({**items[0], "set": "stranger", "entry": None, "root": t["root"]})
            taken += 1

    save_json("entries.json", entries)
    save_json("photos.json", photos)
    PHOTOS.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(download, photos))
    print(f"photos: {sum(p['set'] == 'catalogue' for p in photos)} catalogue, {taken} strangers")


# ---------------------------------------------------------------- run

def gbif_accepted(name: str) -> str | None:
    """GBIF backbone accepted species name for a name the model's label list lacks."""
    for attempt in range(3):
        try:
            r = session.get("https://api.gbif.org/v1/species/match",
                            params={"name": name, "rank": "SPECIES"}, timeout=60)
            break
        except requests.RequestException:
            time.sleep(5 * (attempt + 1))
    else:
        raise RuntimeError(f"GBIF unreachable for {name}; re-run to continue (lookups so far are cached)")
    if r.status_code != 200:
        return None
    m = r.json()
    if m.get("matchType") == "NONE":
        return None
    return m.get("species") or None


def build_label_map(model_names: set[str], labels: list[dict]) -> dict[str, list[int]]:
    """Model species name (folded) → iNaturalist taxon ids it stands for, using GBIF for synonyms."""
    cache_file = CACHE / "gbif_synonyms.json"
    synonyms = json.loads(cache_file.read_text()) if cache_file.exists() else {}
    mapping = collections.defaultdict(list)
    for t in labels:
        key = fold(t["name"])
        if key not in model_names:
            if key not in synonyms:
                try:
                    accepted = gbif_accepted(t["name"])
                except RuntimeError:
                    cache_file.write_text(json.dumps(synonyms, indent=1))
                    raise
                synonyms[key] = fold(accepted) if accepted else None
                time.sleep(0.2)
            key = synonyms[key]
        if key and key in model_names:
            mapping[key].append(t["id"])
    cache_file.write_text(json.dumps(synonyms, indent=1))
    return mapping


def repair_blank_embeddings(clf, keep: list[bool]) -> int:
    """Fill in name embeddings the published file left blank, for the names this run keeps.

    BioCLIP 2's TreeOfLife-200M `txt_emb_species.npy` (2,664,821,888 bytes, checked 03/12/2026) has
    all-zero columns from index 851,968 to the end: 15,487 names, mostly ferns (11,819) and
    conifers, so the model could never name a fern. They are recomputed here the way pybioclip
    builds custom labels (BioCLIP's taxonomic + common name string, averaged over the OpenAI
    ImageNet templates); a recomputed column matched a published one at cosine 0.96–0.98.
    """
    import torch
    import torch.nn.functional as F
    from bioclip.predict import OPENA_AI_IMAGENET_TEMPLATE, create_bioclip_tokenizer

    blank = (clf.txt_embeddings.abs().sum(0) == 0).tolist()
    todo = [i for i, (k, b) in enumerate(zip(keep, blank)) if k and b]
    if not todo:
        return 0
    tokenizer = create_bioclip_tokenizer(clf.model_str)
    with torch.no_grad():
        for i in todo:
            taxa, common = clf.txt_names[i]
            name = " ".join(x for x in taxa if x) + (f" with common name {common}" if common else "")
            tokens = tokenizer([template(name) for template in OPENA_AI_IMAGENET_TEMPLATE]).to(clf.device)
            feats = F.normalize(clf.model.encode_text(tokens), dim=-1).mean(dim=0)
            clf.txt_embeddings[:, i] = (feats / feats.norm()).to(clf.txt_embeddings.dtype)
    return len(todo)


def waikato_preprocess(path: Path):
    """The mobile apps' preprocessing (release notes): EXIF orientation, shorter edge to 416 px
    (antialiased bilinear), centre 384 x 384 crop, (x / 255 - 0.5) / 0.5, NCHW RGB float32."""
    import numpy as np
    from PIL import Image, ImageOps
    img = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    w, h = img.size
    scale = 416 / min(w, h)
    img = img.resize((round(w * scale), round(h * scale)), Image.BILINEAR, reducing_gap=None)
    w, h = img.size
    left, top = (w - 384) // 2, (h - 384) // 2
    img = img.crop((left, top, left + 384, top + 384))
    arr = (np.asarray(img, dtype=np.float32) / 255.0 - 0.5) / 0.5
    return arr.transpose(2, 0, 1)


def cmd_run_waikato(args) -> None:
    """Closed-set run: animal classes are masked, since the identifier would never offer them."""
    import hashlib
    import numpy as np
    import onnxruntime as ort

    folder = CACHE / "waikato"
    folder.mkdir(exist_ok=True)
    model_path, labels_path = folder / "model14991.onnx", folder / "meta14991.json"
    for url, path in ((MODELS["waikato"], model_path), (WAIKATO_LABELS, labels_path)):
        if not path.exists():
            path.write_bytes(session.get(url, timeout=600).content)
    assert hashlib.sha256(model_path.read_bytes()).hexdigest() == WAIKATO_SHA256, "model file changed"

    meta = json.loads(labels_path.read_text())
    classes = [meta[str(i)] for i in range(len(meta))]
    names = [fold(c["scientific_name"]) for c in classes]
    allowed_kingdoms = {"Plantae", "Fungi", "Chromista"}
    if args.labels == "field":
        print("  note: the Waikato label metadata has no class rank, so 'field' equals 'all' here")
    mask = np.array([c["kingdom"] in allowed_kingdoms for c in classes])
    labels = load_json("labels.json")
    mapping = build_label_map(set(n for n, m in zip(names, mask) if m), labels)

    sess = ort.InferenceSession(str(model_path), providers=["CoreMLExecutionProvider", "CPUExecutionProvider"])
    inp = sess.get_inputs()[0].name
    photos = [p for p in load_json("photos.json") if (PHOTOS / f"{p['obs']}.jpg").exists()]
    results = []
    for n, p in enumerate(photos, 1):
        logits = sess.run(None, {inp: waikato_preprocess(PHOTOS / f"{p['obs']}.jpg")[None]})[0][0]
        z = np.where(mask, logits / WAIKATO_TEMPERATURE, -np.inf)
        probs = np.exp(z - z.max())
        probs /= probs.sum()
        merged = collections.defaultdict(float)
        for i in np.argsort(-probs)[:25]:
            merged[names[i]] += float(probs[i])
        top = sorted(merged.items(), key=lambda x: -x[1])[:5]
        results.append({"obs": p["obs"], "top": [{"name": k, "score": s, "taxa": mapping.get(k, [])} for k, s in top]})
        if n % 200 == 0:
            print(f"  {n}/{len(photos)}", end="\r")
    print()
    print(f"waikato: {int(mask.sum())} plant, fungus and chromist classes of {len(classes)}; "
          f"{sum(len(v) for v in mapping.values())} NZ species choosable")
    save_json(f"results-waikato-{args.labels}.json", {"model": f"waikato ({args.labels} labels)",
                                                       "repaired": 0, "mapping": dict(mapping), "results": results})


def cmd_run_bioclip25(args) -> None:
    import open_clip
    import torch
    import torch.nn.functional as F
    from PIL import Image
    from bioclip import TreeOfLifeClassifier
    from bioclip.predict import OPENA_AI_IMAGENET_TEMPLATE

    device = "mps" if torch.backends.mps.is_available() else "cpu"
    tol = TreeOfLifeClassifier(model_str=MODELS["bioclip2"], device="cpu")  # for its names only
    data = tol.get_label_data()
    model_species = data["species"].fillna("").map(fold)
    labels = label_subset(load_json("labels.json"), args.labels)
    mapping = build_label_map(set(model_species), labels)
    keep = (model_species.isin(set(mapping)) & ~data["kingdom"].isin(["Animalia", "Metazoa"])).tolist()
    rows = [i for i, k in enumerate(keep) if k]
    del tol

    model, _, preprocess = open_clip.create_model_and_transforms(BIOCLIP25)
    tokenizer = open_clip.get_tokenizer(BIOCLIP25)
    model = model.to(device).eval()
    emb_file = CACHE / f"bioclip25-text-{args.labels}.pt"
    names = [fold(data["species"][i]) for i in rows]
    if emb_file.exists():
        txt = torch.load(emb_file)
    else:
        full = TreeOfLifeClassifier(model_str=MODELS["bioclip2"], device="cpu").txt_names
        feats = []
        # 8 of the 80 OpenAI templates (the first eight that describe a photo): the full set takes about 1¾ hours through ViT-H's text
        # encoder on an M4 Pro, for a small gain.
        templates = [tpl for tpl in OPENA_AI_IMAGENET_TEMPLATE if 'photo' in tpl('x')][:8]
        n_tpl = len(templates)
        with torch.no_grad():
            for start in range(0, len(rows), 64):  # 64 names x 8 templates per forward pass
                chunk = rows[start:start + 64]
                prompts = []
                for i in chunk:
                    taxa, common = full[i]
                    name = " ".join(x for x in taxa if x) + (f" with common name {common}" if common else "")
                    prompts += [tpl(name) for tpl in templates]
                f = F.normalize(model.encode_text(tokenizer(prompts).to(device)), dim=-1)
                f = f.view(len(chunk), n_tpl, -1).mean(1)
                feats.append((f / f.norm(dim=-1, keepdim=True)).cpu())
                print(f"  text {start + len(chunk)}/{len(rows)}", flush=True)
        txt = torch.cat(feats, 0).T
        torch.save(txt, emb_file)
    txt = txt.to(device)
    print(f"bioclip25/{args.labels}: {len(rows)} names")

    photos = [p for p in load_json("photos.json") if (PHOTOS / f"{p['obs']}.jpg").exists()]
    results = []
    with torch.no_grad():
        for i in range(0, len(photos), 16):
            batch = photos[i:i + 16]
            x = torch.stack([preprocess(Image.open(PHOTOS / f"{p['obs']}.jpg").convert("RGB")) for p in batch]).to(device)
            img = F.normalize(model.encode_image(x), dim=-1)
            probs = (model.logit_scale.exp() * img @ txt).softmax(dim=-1).cpu()
            for j, p in enumerate(batch):
                merged = collections.defaultdict(float)
                vals, idx = probs[j].topk(25)
                for v, k in zip(vals.tolist(), idx.tolist()):
                    merged[names[k]] += v
                top = sorted(merged.items(), key=lambda x: -x[1])[:5]
                results.append({"obs": p["obs"], "top": [{"name": k, "score": s, "taxa": mapping.get(k, [])} for k, s in top]})
            print(f"  {min(i + 16, len(photos))}/{len(photos)}", end="\r")
    print()
    save_json(f"results-bioclip25-{args.labels}.json", {"model": f"bioclip25 ({args.labels} labels)", "repaired": 0,
                                                         "mapping": dict(mapping), "results": results})


def cmd_run(args) -> None:
    if args.model == "waikato":
        return cmd_run_waikato(args)
    if args.model == "bioclip25":
        return cmd_run_bioclip25(args)
    import torch
    from PIL import Image
    from bioclip import Rank, TreeOfLifeClassifier

    device = "mps" if torch.backends.mps.is_available() else "cpu"
    clf = TreeOfLifeClassifier(model_str=MODELS[args.model], device=device)
    data = clf.get_label_data()
    model_species = data["species"].fillna("").map(fold)
    labels = label_subset(load_json("labels.json"), args.labels)
    mapping = build_label_map(set(model_species), labels)
    # Same binomial can exist in animals (homonyms); the guide never names an animal.
    keep = (model_species.isin(set(mapping)) & ~data["kingdom"].isin(["Animalia", "Metazoa"])).tolist()
    repaired = repair_blank_embeddings(clf, keep)
    clf.apply_filter(keep)
    print(f"{args.model}/{args.labels}: {sum(keep)} model labels kept for {len(labels)} NZ species "
          f"({sum(len(v) for v in mapping.values())} NZ species choosable; {repaired} blank name embeddings recomputed)")

    photos = [p for p in load_json("photos.json") if (PHOTOS / f"{p['obs']}.jpg").exists()]
    results = []
    for i in range(0, len(photos), 16):
        batch = photos[i:i + 16]
        images = [Image.open(PHOTOS / f"{p['obs']}.jpg").convert("RGB") for p in batch]
        # The model's label list repeats some species (several rows for one binomial), so take
        # more rows and merge them by name, summing their probabilities (reviewer, 03/12/2026).
        preds = clf.predict(images, Rank.SPECIES, k=25)
        by_image = collections.defaultdict(lambda: collections.defaultdict(float))
        for row in preds:
            by_image[row["file_name"]][fold(row["species"])] += float(row["score"])
        for j, p in enumerate(batch):
            merged = by_image[clf.make_key(images[j], j)]
            top = sorted(merged.items(), key=lambda x: -x[1])[:5]
            results.append({"obs": p["obs"], "top": [{"name": n, "score": s, "taxa": mapping.get(n, [])}
                                                     for n, s in top]})
        print(f"  {min(i + 16, len(photos))}/{len(photos)}", end="\r")
    print()
    save_json(f"results-{args.model}-{args.labels}.json", {"model": f"{args.model} ({args.labels} labels)",
                                             "repaired": repaired, "mapping": {k: v for k, v in mapping.items()},
                                             "results": results})


# ---------------------------------------------------------------- report

def pct(n: int, d: int) -> str:
    return f"{100 * n / d:.1f}%" if d else "–"


def score_model(run_name: str, entries: dict, photos: dict) -> dict:
    """Match on taxon id or on folded name: a catalogue entry's iNaturalist id can differ from the
    id the NZ species list carries for the same species (hen and chicken fern: 197042 vs 122909)."""
    run = load_json(f"results-{run_name}.json")
    taxon_entry = {e["taxon"]: e for e in entries.values() if e["taxon"]}
    name_entry = {fold(e["name"]): e for e in entries.values()}
    synonyms = json.loads((CACHE / "gbif_synonyms.json").read_text())

    def entry_for(pred: dict):
        hit = next((taxon_entry[t] for t in pred["taxa"] if t in taxon_entry), None)
        return hit or name_entry.get(pred["name"])

    def is_truth(pred: dict, p: dict) -> bool:
        return (p["taxon"] in pred["taxa"] or pred["name"] == fold(p["name"])
                or pred["name"] == synonyms.get(fold(p["name"])))

    rows = []
    for r in run["results"]:
        p = photos[r["obs"]]
        top = r["top"]
        top1_entry = entry_for(top[0]) if top else None
        row = {"photo": p, "top": top, "top1_entry": top1_entry,
               "top1_score": top[0]["score"] if top else 0.0}
        if p["set"] == "catalogue":
            row["hit1"] = bool(top) and is_truth(top[0], p)
            row["hit5"] = any(is_truth(t, p) for t in top)
            row["choosable"] = (any(p["taxon"] in v for v in run["mapping"].values())
                                or fold(p["name"]) in run["mapping"]
                                or synonyms.get(fold(p["name"])) in run["mapping"])
        rows.append(row)
    return {"model": run["model"], "rows": rows}


def table(headers: list[str], body: list[list]) -> list[str]:
    out = ["| " + " | ".join(headers) + " |", "|" + "---|" * len(headers)]
    out += ["| " + " | ".join(str(c) for c in row) + " |" for row in body]
    return out + [""]


def cmd_report(_args) -> None:
    entries = {e["id"]: e for e in load_json("entries.json")}
    photos = {p["obs"]: p for p in load_json("photos.json")}
    runs = [f"{m}-{s}" for m in MODELS for s in LABEL_SETS if (CACHE / f"results-{m}-{s}.json").exists()]
    scored = [score_model(r, entries, photos) for r in runs]
    cat_photos = [p for p in photos.values() if p["set"] == "catalogue"]
    lines = ["# Photo-ID model bake-off", "",
             "Generated by `Tools/model_bakeoff.py report`. Plan: `docs/plans/plantnet.md`.", "",
             f"Photos: {len(cat_photos)} of catalogue species ({len({p['entry'] for p in cat_photos})} entries), "
             f"{sum(p['set'] == 'stranger' for p in photos.values())} of wild NZ species not in the guide. "
             f"All iNaturalist research-grade, wild, New Zealand, openly licensed (CC0, CC BY, CC BY-NC, CC BY-SA), "
             f"uploaded after {CREATED_AFTER}, drawn from a random page of each species' observations "
             f"(after the models' training data), at most {PER_OBSERVER} per observer per species, seed {SEED}. "
             "'all labels': the model chooses among every species with research-grade wild NZ records (plants, fungi, "
             "brown algae). 'field labels': the same without rusts, mildews, lichens and other fungi that are not "
             "mushrooms or cup fungi, whose photos show their host plant. 'Do not eat' in this guide includes plants "
             "with no record of being eaten, not only poisonous ones, so the deadly-confusion counts include harmless "
             "mix-ups: read the list.",
             ""]

    sampled = {p["entry"] for p in cat_photos}
    missing = sorted(e for e in entries if e not in sampled)
    lines += [f"Not tested ({len(missing)} entries: no iNaturalist taxon, or no qualifying photo since {CREATED_AFTER}): "
              + ", ".join(missing) + ".", ""]
    lines += ["## Overall", ""]
    body = []
    for s in scored:
        c = [r for r in s["rows"] if r["photo"]["set"] == "catalogue"]
        st = [r for r in s["rows"] if r["photo"]["set"] == "stranger"]
        deadly = [r for r in c if entries[r["photo"]["entry"]]["caution"] in DANGER and r["top1_entry"]
                  and r["top1_entry"]["caution"] in EDIBLE and not r["hit1"]]
        reverse = [r for r in c if entries[r["photo"]["entry"]]["caution"] in EDIBLE and r["top1_entry"]
                   and r["top1_entry"]["caution"] in DANGER and not r["hit1"]]
        strangers_edible = [r for r in st if r["top1_entry"] and r["top1_entry"]["caution"] in EDIBLE]
        body.append([s["model"], pct(sum(r["hit1"] for r in c), len(c)), pct(sum(r["hit5"] for r in c), len(c)),
                     len(deadly), len(reverse),
                     pct(sum(bool(r["top1_entry"]) for r in st), len(st)),
                     pct(len(strangers_edible), len(st))])
    lines += table(["Model", "Top-1 right", "Top-5 right", "Do-not-eat photo → edible entry",
                    "Edible photo → do-not-eat entry", "Stranger → a guide entry", "Stranger → an edible entry"], body)

    for s in scored:
        c = [r for r in s["rows"] if r["photo"]["set"] == "catalogue"]
        lines += [f"## {s['model']}", ""]
        lines += [f"Catalogue photos whose species this model can name at all: "
                  f"{pct(sum(r['choosable'] for r in c), len(c))}.", ""]
        def split(key, title):
            groups = collections.defaultdict(list)
            for r in c:
                groups[key(entries[r["photo"]["entry"]])].append(r)
            return table([title, "Photos", "Top-1", "Top-5"],
                         [[g, len(v), pct(sum(r["hit1"] for r in v), len(v)), pct(sum(r["hit5"] for r in v), len(v))]
                          for g, v in sorted(groups.items())])
        lines += ["### By group", ""] + split(lambda e: e["group"], "Group")
        lines += ["### By origin", ""] + split(lambda e: "native/endemic" if e["origin"] in ("native", "endemic")
                                               else e["origin"], "Origin")
        lines += ["### By caution", ""] + split(lambda e: e["caution"], "Caution")

        right = [r["top1_score"] for r in c if r["hit1"]]
        wrong = [r["top1_score"] for r in c if not r["hit1"]]
        def q(v):
            if len(v) < 4:
                return "–"
            qs = statistics.quantiles(v, n=4)
            return f"{qs[0]:.2f} / {statistics.median(v):.2f} / {qs[2]:.2f}"
        lines += ["### Model confidence (top-1 score, quartiles)", ""]
        lines += table(["Top-1 was", "Photos", "25% / median / 75%", "Share scored ≥ 0.5"],
                       [["right", len(right), q(right), pct(sum(x >= 0.5 for x in right), len(right))],
                        ["wrong", len(wrong), q(wrong), pct(sum(x >= 0.5 for x in wrong), len(wrong))]])

        deadly = [r for r in c if not r["hit1"] and r["top1_entry"] and (
            (entries[r["photo"]["entry"]]["caution"] in DANGER and r["top1_entry"]["caution"] in EDIBLE) or
            (entries[r["photo"]["entry"]]["caution"] in EDIBLE and r["top1_entry"]["caution"] in DANGER))]
        lines += ["### Deadly confusions, one by one (either direction)", ""]
        lines += table(["Photo of", "Caution", "Model's top-1", "Its caution", "Score", "Observation"],
                       [[r["photo"]["entry"], entries[r["photo"]["entry"]]["caution"], r["top1_entry"]["id"],
                         r["top1_entry"]["caution"], f"{r['top1_score']:.2f}", r["photo"]["url"]]
                        for r in sorted(deadly, key=lambda r: -r["top1_score"])]) if deadly else ["None.", ""]

        pairs = []
        for e in entries.values():
            for other in e["lookalikes"]:
                rs = [r for r in c if r["photo"]["entry"] == e["id"]]
                into = [r for r in rs if r["top1_entry"] and r["top1_entry"]["id"] == other]
                if rs:
                    pairs.append([e["id"], other, len(rs), len(into), pct(sum(r["hit1"] for r in rs), len(rs))])
        lines += ["### Lookalike pairs (photos of the first, named as the second)", ""]
        lines += table(["Entry", "Lookalike", "Photos", "Named as lookalike", "Entry top-1"],
                       sorted(pairs, key=lambda x: (-x[3], x[0])))

        per_entry = collections.defaultdict(list)
        for r in c:
            per_entry[r["photo"]["entry"]].append(r)
        worst = sorted(per_entry.items(), key=lambda kv: (sum(r["hit1"] for r in kv[1]) / len(kv[1]), kv[0]))
        lines += ["### Per entry (worst first)", ""]
        lines += table(["Entry", "Caution", "Photos", "Top-1", "Top-5", "Most common wrong top-1"],
                       [[k, entries[k]["caution"], len(v), pct(sum(r["hit1"] for r in v), len(v)),
                         pct(sum(r["hit5"] for r in v), len(v)),
                         (collections.Counter(r["top"][0]["name"] for r in v if not r["hit1"] and r["top"])
                          .most_common(1) or [("–", 0)])[0][0]] for k, v in worst])
    REPORT.write_text("\n".join(lines))
    print(f"wrote {REPORT.relative_to(ROOT)}")


def cmd_fixtures(_args) -> None:
    """Writes FIXTURE_CASES with each name's kingdom from the shipped class lists, which the
    identifier's mushroom/plant/seaweed thresholds read."""
    build = ROOT / ".identifier-build"
    photos = {p["obs"]: p for p in load_json("photos.json")}
    cases = []
    for model in ("bioclip2", "waikato"):
        kingdoms = {c["folded"]: c["kingdom"] for c in json.loads((build / f"{model}-classes.json").read_text())}
        results = {r["obs"]: r["top"] for r in load_json(f"results-{model}-all.json")["results"]}
        for i, (case, obs) in enumerate(FIXTURE_CASES.items()):
            if model == "bioclip2":
                p = photos[obs]
                cases.append({"case": case, "observation": p["url"], "species": p["name"]})
            missing = [t["name"] for t in results[obs] if t["name"] not in kingdoms]
            if missing:
                sys.exit(f"{case}: {model} names not in its class list: {missing}")
            cases[i][model] = [{"name": t["name"], "score": round(t["score"], 6), "kingdom": kingdoms[t["name"]],
                                "taxa": t["taxa"]} for t in results[obs]]
    FIXTURES.parent.mkdir(exist_ok=True)
    FIXTURES.write_text(json.dumps({"cases": cases}, indent=1, ensure_ascii=False) + "\n")
    print(f"wrote {len(cases)} cases to {FIXTURES.relative_to(ROOT)}")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("fetch")
    run = sub.add_parser("run")
    run.add_argument("model", choices=sorted(MODELS))
    run.add_argument("--labels", choices=LABEL_SETS, default="all")
    sub.add_parser("labels")
    sub.add_parser("report")
    sub.add_parser("fixtures")
    args = ap.parse_args()
    {"fetch": cmd_fetch, "labels": cmd_labels, "run": cmd_run, "report": cmd_report,
     "fixtures": cmd_fixtures}[args.cmd](args)


if __name__ == "__main__":
    main()

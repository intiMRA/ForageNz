"""Convert the photo identifier's two models to Core ML and check the conversion on bake-off photos.

Plan: docs/plans/plantnet.md, "Implementation steps", step 1. Runs on the Mac only, in the bake-off's
`.venv-bakeoff` (plus coremltools, onnx, onnx2torch), after `model_bakeoff.py fetch`:

    .venv-bakeoff/bin/python Tools/convert_identifier_models.py convert   # writes .identifier-build/
    .venv-bakeoff/bin/python Tools/convert_identifier_models.py check     # the equivalence gate
    .venv-bakeoff/bin/python Tools/convert_identifier_models.py release   # release assets + the app's list
    .venv-bakeoff/bin/python Tools/convert_identifier_models.py phone-cases  # photos for the app's own check

Outputs (gitignored `.identifier-build/`, later uploaded as a ForageNZ GitHub release):
  * BioCLIP2.mlpackage — image (224 x 224 RGB, already resized and centre-cropped) → `embedding`, the
    unit-length image embedding (768 values); 8-bit weights, fp16 compute;
  * bioclip2-names.f16 — the NZ name embeddings (NZ wild plant, fungus and brown-alga species, blank
    columns recomputed), little-endian float16, one row of 768 per class;
  * Waikato.mlpackage — image (384 x 384 RGB, the apps' resize and crop) → `logits` for the plant,
    fungus and chromist classes only, already divided by the release's temperature; fp32;
  * <model>-classes.json — per output index: model name, folded name, kingdom, iNaturalist taxon ids;
  * manifest.json — inputs, preprocessing, sizes, SHA-256 and the gate result.

On the phone, BioCLIP 2's logits are logit_scale x (embedding · name row), computed in Float32 (in fp16,
close names collapse); both models' logits then go through a Float32 softmax, and rows sharing a folded
name are merged by summing their probabilities, as the bake-off did. The app applies EXIF orientation
before resizing. Measurements and the reasons for each choice are in the plan, step 1.

The gate's reference is a fresh fp32 CPU run of the original models (PyTorch for BioCLIP 2, ONNX for
Waikato) and reads the shipped class lists and names file, so it checks what the app will download.
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
import random
import shutil
import sys
from pathlib import Path

import model_bakeoff as bake

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / ".identifier-build"
GATE_PHOTOS = 300
GATE_SEED = 20261204
GATE_TOP1 = 0.99
# Float16 compute gives an all-zero embedding in the iOS Simulator, and Metal cannot compile the
# 8-bit weights with Float32 compute (an MLIR assertion that aborts), so BioCLIP 2 runs on the CPU.
BIOCLIP_COMPUTE_UNITS = "cpuOnly"
BIOCLIP_RESIZE, BIOCLIP_CROP = 224, 224
WAIKATO_RESIZE, WAIKATO_CROP = 416, 384
RELEASE_TAG = "identifier-models-v1"
RELEASE_URL = f"https://github.com/intiMRA/ForageNz/releases/download/{RELEASE_TAG}/"
APP_RELEASE_FILE = ROOT / "ForageNZ" / "Identifier" / "identifier-models.json"
PHONE_CASES = 20
KINGDOMS = {"Plantae", "Fungi", "Chromista"}
NAMES_FILE = "bioclip2-names.f16"
SHA256_SCHEME = ("file: SHA-256 of its bytes; package folder: SHA-256 over its files in sorted relative-path "
                 "order, each fed as the UTF-8 relative path (/ separators) then the file bytes, no delimiters")


def sha256(path: Path) -> str:
    """Digest of a file, or of a package folder's relative paths and contents in sorted order."""
    h = hashlib.sha256()
    if path.is_dir():
        for f in sorted(p for p in path.rglob("*") if p.is_file()):
            h.update(f.relative_to(path).as_posix().encode())
            h.update(f.read_bytes())
    else:
        h.update(path.read_bytes())
    return h.hexdigest()


def size_mb(path: Path) -> float:
    files = path.rglob("*") if path.is_dir() else [path]
    return round(sum(f.stat().st_size for f in files if f.is_file()) / 1e6, 1)


def save(name: str, data) -> None:
    (OUT / name).write_text(json.dumps(data, ensure_ascii=False, indent=1))


def image_input(size: int):
    import coremltools as ct
    return [ct.ImageType(name="image", shape=(1, 3, size, size), color_layout=ct.colorlayout.RGB, scale=1 / 255)]


def trace(module, size: int):
    import torch
    with torch.no_grad():
        return torch.jit.trace(module.eval(), torch.rand(1, 3, size, size))


# ---------------------------------------------------------------- BioCLIP 2

def bioclip_names():
    """The bake-off's BioCLIP 2 name rows (`model_bakeoff.cmd_run`, all labels): NZ wild species, no
    animal homonyms, blank embeddings recomputed. Returns the classifier, the [768, n] name matrix and
    the classes."""
    from bioclip import TreeOfLifeClassifier

    clf = TreeOfLifeClassifier(model_str=bake.MODELS["bioclip2"], device="cpu")
    data = clf.get_label_data()
    folded = data["species"].fillna("").map(bake.fold)
    mapping = bake.build_label_map(set(folded), bake.load_json("labels.json"))
    keep = (folded.isin(set(mapping)) & ~data["kingdom"].isin(["Animalia", "Metazoa"])).tolist()
    repaired = bake.repair_blank_embeddings(clf, keep)
    rows = [i for i, k in enumerate(keep) if k]
    classes = [{"name": data["species"][i], "folded": folded[i], "kingdom": data["kingdom"][i],
                "taxa": mapping[folded[i]]} for i in rows]
    print(f"bioclip2: {len(rows)} name rows ({repaired} blank embeddings recomputed)")
    return clf, clf.txt_embeddings[:, rows].float().numpy(), classes


def bioclip_encoder(clf):
    """open_clip's normalisation (from the model's own preprocess config),
    then the image encoder, then unit length."""
    import torch

    class Encoder(torch.nn.Module):
        def __init__(self, visual):
            super().__init__()
            self.visual = visual
            cfg = visual.preprocess_cfg
            self.register_buffer("mean", torch.tensor(cfg["mean"]).view(1, 3, 1, 1))
            self.register_buffer("std", torch.tensor(cfg["std"]).view(1, 3, 1, 1))

        def forward(self, x):
            f = self.visual((x - self.mean) / self.std)
            return f / f.norm(dim=-1, keepdim=True)

    return Encoder(clf.model.visual.float()).eval()


def convert_bioclip(weights: str, precision: str) -> dict:
    import coremltools as ct
    import numpy as np

    clf, txt, classes = bioclip_names()
    ml = ct.convert(trace(bioclip_encoder(clf), 224), inputs=image_input(224),
                    outputs=[ct.TensorType(name="embedding")], minimum_deployment_target=ct.target.iOS17,
                    compute_precision=ct.precision.FLOAT16 if precision == "fp16" else ct.precision.FLOAT32)
    if weights == "int8":
        config = ct.optimize.coreml.OpLinearQuantizerConfig(mode="linear_symmetric")
        ml = ct.optimize.coreml.linear_quantize_weights(ml, ct.optimize.coreml.OptimizationConfig(config))
    ml.short_description = "BioCLIP 2 image encoder (Imageomics Institute, MIT)"
    path = OUT / "BioCLIP2.mlpackage"
    shutil.rmtree(path, ignore_errors=True)
    ml.save(str(path))
    (OUT / NAMES_FILE).write_bytes(np.ascontiguousarray(txt.T).astype("<f2").tobytes())
    save("bioclip2-classes.json", classes)
    return {"file": path.name, "names": NAMES_FILE, "classes": "bioclip2-classes.json", "weights": weights,
            "precision": precision, "compute_units": BIOCLIP_COMPUTE_UNITS,
            "embedding_size": int(txt.shape[0]), "logit_scale": float(clf.model.logit_scale.exp()),
            "input": {"size": 224, "orientation": "EXIF applied first",
                      "resize": "shorter edge to 224, bicubic, antialiased", "crop": "centre 224",
                      "normalisation": "in the model"},
            "source": bake.MODELS["bioclip2"], "licence": "MIT"}


# ---------------------------------------------------------------- Waikato

def waikato_classes() -> tuple[list[int], list[dict]]:
    meta = json.loads((bake.CACHE / "waikato" / "meta14991.json").read_text())
    all_classes = [meta[str(i)] for i in range(len(meta))]
    names = [bake.fold(c["scientific_name"]) for c in all_classes]
    kept = [i for i, c in enumerate(all_classes) if c["kingdom"] in KINGDOMS]
    mapping = bake.build_label_map({names[i] for i in kept}, bake.load_json("labels.json"))
    classes = [{"name": all_classes[i]["scientific_name"], "folded": names[i], "kingdom": all_classes[i]["kingdom"],
                "taxa": mapping.get(names[i], [])} for i in kept]
    return kept, classes


def waikato_onnx_path() -> Path:
    path = bake.CACHE / "waikato" / "model14991.onnx"
    if sha256(path) != bake.WAIKATO_SHA256:
        sys.exit(f"{path} is not the release file model_bakeoff.py checked; re-download it")
    return path


def convert_waikato(precision: str) -> dict:
    import coremltools as ct
    import onnx
    import onnx2torch
    import torch

    kept, classes = waikato_classes()

    class Kept(torch.nn.Module):
        """Map [0, 1] pixels to the apps' [-1, 1], run the classifier, keep plant/fungus/chromist logits."""

        def __init__(self, net, kept):
            super().__init__()
            self.net = net
            self.register_buffer("kept", torch.tensor(kept))

        def forward(self, x):
            return self.net(x * 2 - 1).index_select(1, self.kept) / bake.WAIKATO_TEMPERATURE

    net = onnx2torch.convert(onnx.load(str(waikato_onnx_path()))).eval()
    ml = ct.convert(trace(Kept(net, kept), 384), inputs=image_input(384), outputs=[ct.TensorType(name="logits")],
                    minimum_deployment_target=ct.target.iOS17,
                    compute_precision=ct.precision.FLOAT16 if precision == "fp16" else ct.precision.FLOAT32)
    ml.short_description = "Aotearoa Species Classifier, small 2023 model (University of Waikato, CC BY-NC 4.0)"
    path = OUT / "Waikato.mlpackage"
    shutil.rmtree(path, ignore_errors=True)
    ml.save(str(path))
    save("waikato-classes.json", classes)
    print(f"waikato: {len(kept)} plant, fungus and chromist classes")
    return {"file": path.name, "classes": "waikato-classes.json", "precision": precision,
            "temperature": bake.WAIKATO_TEMPERATURE,
            "input": {"size": 384, "orientation": "EXIF applied first",
                      "resize": "shorter edge to 416, bilinear, antialiased", "crop": "centre 384",
                      "normalisation": "in the model"},
            "source": bake.MODELS["waikato"], "source_sha256": bake.WAIKATO_SHA256, "licence": "CC BY-NC 4.0"}


# ---------------------------------------------------------------- commands

def cmd_convert(args) -> None:
    OUT.mkdir(exist_ok=True)
    manifest = {"bioclip2": convert_bioclip(args.bioclip_weights, args.bioclip_precision), "waikato": convert_waikato(args.waikato_precision)}
    for entry in manifest.values():
        for key in ("file", "names", "classes"):
            if key in entry:
                path = OUT / entry[key]
                entry[f"{key}_size_mb"], entry[f"{key}_sha256"] = size_mb(path), sha256(path)
    manifest["sha256_scheme"] = SHA256_SCHEME
    save("manifest.json", manifest)
    print(json.dumps({k: manifest[k]["file_size_mb"] for k in ("bioclip2", "waikato")}))


def bioclip_input(path: Path):
    """open_clip's BioCLIP 2 transform without the normalisation (which is in the model)."""
    from PIL import Image
    from torchvision import transforms
    resize = transforms.Compose([transforms.Resize(224, interpolation=transforms.InterpolationMode.BICUBIC),
                                 transforms.CenterCrop(224)])
    return resize(Image.open(path).convert("RGB"))


def waikato_input(path: Path):
    """The apps' resize and crop as an 8-bit image (the model maps it to [-1, 1] itself)."""
    from PIL import Image
    arr = (bake.waikato_preprocess(path).transpose(1, 2, 0) * 0.5 + 0.5) * 255
    return Image.fromarray(arr.round().clip(0, 255).astype("uint8"))


def top5(logits, classes: list[dict]) -> list[str]:
    """Float64 softmax, then merge the top 25 rows by folded name, as model_bakeoff does."""
    import numpy as np
    z = np.asarray(logits, dtype="float64").ravel()
    p = np.exp(z - z.max())
    p /= p.sum()
    merged = collections.defaultdict(float)
    for i in np.argsort(-p)[:25]:
        merged[classes[i]["folded"]] += float(p[i])
    return [k for k, _ in sorted(merged.items(), key=lambda x: -x[1])[:5]]


def shipped_classes(manifest: dict, expected: int) -> list[dict]:
    """The class list the app will download, checked against the model output width."""
    classes = json.loads((OUT / manifest["classes"]).read_text())
    if len(classes) != expected:
        sys.exit(f"{manifest['classes']} has {len(classes)} classes; the model has {expected}")
    return classes


def bioclip_scorers(manifest: dict):
    """(reference, Core ML) top-5 functions for BioCLIP 2. The reference uses the fp32 name matrix; the
    Core ML side uses the shipped float16 names file, scored in Float32 as the phone will."""
    import coremltools as ct
    import numpy as np
    import torch
    from torchvision.transforms.functional import to_tensor

    clf, txt, rebuilt = bioclip_names()
    classes = shipped_classes(manifest, txt.shape[1])
    if [c["folded"] for c in classes] != [c["folded"] for c in rebuilt]:
        sys.exit("bioclip2-classes.json no longer matches the model's name rows; re-run convert")
    encoder = bioclip_encoder(clf)
    scale = manifest["logit_scale"]
    shipped = np.frombuffer((OUT / manifest["names"]).read_bytes(), dtype="<f2").astype("float32")
    shipped = shipped.reshape(len(classes), manifest["embedding_size"])
    model = ct.models.MLModel(str(OUT / manifest["file"]), compute_units=ct.ComputeUnit.CPU_ONLY)

    def reference(path: Path) -> list[str]:
        with torch.no_grad():
            return top5(scale * encoder(to_tensor(bioclip_input(path))[None]).numpy()[0] @ txt, classes)

    def converted(path: Path) -> list[str]:
        emb = model.predict({"image": bioclip_input(path)})["embedding"].astype("float32").ravel()
        return top5(scale * shipped @ emb, classes)

    return reference, converted


def waikato_scorers(manifest: dict):
    import coremltools as ct
    import onnxruntime as ort

    kept, rebuilt = waikato_classes()
    classes = shipped_classes(manifest, len(kept))
    if [c["folded"] for c in classes] != [c["folded"] for c in rebuilt]:
        sys.exit("waikato-classes.json no longer matches the model's kept classes; re-run convert")
    session = ort.InferenceSession(str(waikato_onnx_path()), providers=["CPUExecutionProvider"])
    name = session.get_inputs()[0].name
    model = ct.models.MLModel(str(OUT / manifest["file"]))

    def reference(path: Path) -> list[str]:
        logits = session.run(None, {name: bake.waikato_preprocess(path)[None]})[0][0]
        return top5(logits[kept] / bake.WAIKATO_TEMPERATURE, classes)

    def converted(path: Path) -> list[str]:
        return top5(model.predict({"image": waikato_input(path)})["logits"], classes)

    return reference, converted


def cmd_check(_args) -> None:
    manifest = json.loads((OUT / "manifest.json").read_text())
    photos = [p for p in bake.load_json("photos.json") if (bake.PHOTOS / f"{p['obs']}.jpg").exists()]
    sample = [bake.PHOTOS / f"{p['obs']}.jpg" for p in random.Random(GATE_SEED).sample(photos, GATE_PHOTOS)]
    passed = True
    for key, scorers in (("bioclip2", bioclip_scorers), ("waikato", waikato_scorers)):
        reference, converted = scorers(manifest[key])
        same_top1 = overlap = 0
        for n, path in enumerate(sample, 1):
            want, got = reference(path), converted(path)
            same_top1 += got[0] == want[0]
            overlap += len(set(got) & set(want))
            print(f"  {key} {n}/{len(sample)}", end="\r", flush=True)
        print()
        rate = same_top1 / len(sample)
        ok = rate >= GATE_TOP1
        manifest[key]["gate"] = {"photos": len(sample), "seed": GATE_SEED, "reference": "fp32 CPU original",
                                 "same_top1": round(rate, 4), "mean_top5_overlap": round(overlap / len(sample), 2),
                                 "passed": ok}
        passed &= ok
        print(f"{key}: same top-1 {same_top1}/{len(sample)} ({rate:.1%}), "
              f"mean top-5 overlap {overlap / len(sample):.2f} of 5, {manifest[key]['file_size_mb']} MB")
    save("manifest.json", manifest)
    if not passed:
        sys.exit(f"gate failed: same top-1 must be at least {GATE_TOP1:.0%} for both models")


def release_assets(manifest: dict) -> list[tuple[str, str]]:
    """(release asset name, path under the install folder) for every file the app downloads. A
    release is flat, so a package's files are named after the package and their path inside it."""
    assets = []
    for key in ("bioclip2", "waikato"):
        package = OUT / manifest[key]["file"]
        for f in sorted(p for p in package.rglob("*") if p.is_file()):
            relative = f.relative_to(OUT).as_posix()
            assets.append((f"{package.name}.{f.relative_to(package).as_posix().replace('/', '.')}", relative))
        for extra in ("names", "classes"):
            if extra in manifest[key]:
                assets.append((manifest[key][extra], manifest[key][extra]))
    return assets


def cmd_release(_args) -> None:
    """Copies the files to .identifier-build/release/ under their asset names and writes the list the
    app checks every download against (asset, install path, size, SHA-256) plus the models' settings."""
    manifest = json.loads((OUT / "manifest.json").read_text())
    if not all(manifest[k]["gate"]["passed"] for k in ("bioclip2", "waikato")):
        sys.exit("the equivalence gate has not passed; run check first")
    staging = OUT / "release"
    shutil.rmtree(staging, ignore_errors=True)
    staging.mkdir()
    files = []
    for asset, relative in release_assets(manifest):
        source = OUT / relative
        shutil.copyfile(source, staging / asset)
        files.append({"asset": asset, "path": relative, "bytes": source.stat().st_size, "sha256": sha256(source)})
    bioclip, waikato = manifest["bioclip2"], manifest["waikato"]
    app = {
        "releaseURL": RELEASE_URL,
        "files": files,
        "bioclip": {"package": bioclip["file"], "names": bioclip["names"], "classes": bioclip["classes"],
                    "embeddingSize": bioclip["embedding_size"], "logitScale": bioclip["logit_scale"],
                    "resizeShorterEdge": BIOCLIP_RESIZE, "cropSize": BIOCLIP_CROP},
        "waikato": {"package": waikato["file"], "classes": waikato["classes"],
                    "resizeShorterEdge": WAIKATO_RESIZE, "cropSize": WAIKATO_CROP},
    }
    APP_RELEASE_FILE.write_text(json.dumps(app, indent=1) + "\n")
    total = sum(f["bytes"] for f in files) / 1e6
    print(f"{len(files)} assets ({total:.1f} MB) in {staging.relative_to(ROOT)}; "
          f"upload them to the {RELEASE_TAG} release. Wrote {APP_RELEASE_FILE.relative_to(ROOT)}")


def cmd_phone_cases(_args) -> None:
    """Writes .identifier-build/phone-cases.json: bake-off photos with the Mac Core ML top 5 of each
    model, which the app's inference test (run on the simulator, which can read Mac paths) compares
    against to catch a resize, crop or scoring difference on the phone side."""
    manifest = json.loads((OUT / "manifest.json").read_text())
    photos = [p for p in bake.load_json("photos.json") if (bake.PHOTOS / f"{p['obs']}.jpg").exists()]
    sample = [bake.PHOTOS / f"{p['obs']}.jpg" for p in random.Random(GATE_SEED + 1).sample(photos, PHONE_CASES)]
    cases = [{"photo": str(path)} for path in sample]
    for key, scorers in (("bioclip2", bioclip_scorers), ("waikato", waikato_scorers)):
        _, converted = scorers(manifest[key])
        for case, path in zip(cases, sample):
            case[key] = converted(path)
    save("phone-cases.json", {"cases": cases})
    print(f"wrote {len(cases)} cases to {(OUT / 'phone-cases.json').relative_to(ROOT)}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    convert = sub.add_parser("convert")
    convert.add_argument("--bioclip-weights", choices=["fp16", "int8"], default="int8")
    convert.add_argument("--bioclip-precision", choices=["fp16", "fp32"], default="fp32")
    convert.add_argument("--waikato-precision", choices=["fp16", "fp32"], default="fp32")
    convert.set_defaults(func=cmd_convert)
    sub.add_parser("check").set_defaults(func=cmd_check)
    sub.add_parser("release").set_defaults(func=cmd_release)
    sub.add_parser("phone-cases").set_defaults(func=cmd_phone_cases)
    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()

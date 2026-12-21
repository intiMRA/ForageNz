"""Convert all-MiniLM-L6-v2 to the Core ML text encoder the field guide's search ranks with.

Runs on the Mac only, in `.venv-bakeoff` (torch, coremltools, transformers):

    .venv-bakeoff/bin/python Tools/convert_search_model.py convert   # writes the app's model + vocab
    .venv-bakeoff/bin/python Tools/convert_search_model.py check     # the equivalence gate
    .venv-bakeoff/bin/python Tools/convert_search_model.py vectors   # after every catalogue export

Outputs, in ForageNZ/Catalogue/SearchModel/ (shipped in the app bundle, so search works offline):
  * TextEncoder.mlpackage — `input_ids` and `attention_mask` (1 x 16, 32, 64 or 128, Int32,
    padded with 0; the app picks the shortest that fits, so a query costs little) →
    `embedding`, the mask-weighted mean of the last hidden states scaled to unit length (384
    values), as sentence-transformers computes it; 8-bit weights, Float32 compute;
  * vocab.txt — the model's WordPiece vocabulary, one token per line, line number = token id;
  * search-vectors.f16 — every catalogue entry's embedding, little-endian float16, one row of 384
    per entry, encoded with TextEncoder.mlpackage itself so entries and queries share one model;
  * search-vectors.json — per row: the entry id and the SHA-256 of the text embedded, which
    `SemanticSearchTests` compares with `SemanticSearch.text(for:)` to catch a stale file.

The embedded text is the entry's names, then ". ", then its summary — `SemanticSearch.text(for:)`.

The model (Apache-2.0) is read from the Hugging Face cache; set HF_HUB_OFFLINE=0 to download it.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import sys
from pathlib import Path

import coremltools as ct
import numpy as np
import torch
from coremltools.optimize.coreml import (
    OpLinearQuantizerConfig,
    OptimizationConfig,
    linear_quantize_weights,
)
from transformers import AutoModel, AutoTokenizer

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "ForageNZ" / "Catalogue" / "SearchModel"
MODEL_FILE = OUT / "TextEncoder.mlpackage"
VOCAB_FILE = OUT / "vocab.txt"
VECTORS_FILE = OUT / "search-vectors.f16"
VECTORS_INDEX_FILE = OUT / "search-vectors.json"
CATALOGUE_FILE = ROOT / "ForageNZ" / "Catalogue" / "species.json"
MODEL_ID = "sentence-transformers/all-MiniLM-L6-v2"
# The input lengths the model accepts; the app pads a text to the shortest that fits
# (`CoreMLSentenceEncoder.sequenceLengths`). A catalogue summary runs to about 90 tokens, a query to
# a handful; the model was trained at up to 256. Masked mean pooling makes the padding length
# irrelevant to the result.
SEQUENCE_LENGTHS = [16, 32, 64, 128]
SEQUENCE_LENGTH = SEQUENCE_LENGTHS[-1]
# The converted model must point the same way as the original on every check sentence.
GATE_MIN_COSINE = 0.995
CHECK_SENTENCES = [
    "berry",
    "berries",
    "Blackberry. A thorny bramble with black juicy fruit.",
    "Field mushroom. White cap with pink gills turning chocolate brown.",
    "Kawakawa (Piper excelsum). Heart-shaped leaves used for tea.",
    "seaweed on rocks at low tide",
    "white flowers by a stream",
]


class PooledEncoder(torch.nn.Module):
    """MiniLM followed by sentence-transformers' mean pooling and normalisation.

    Runs the embeddings and encoder layers directly with an additive mask built here: the mask
    helpers in BertModel.forward (transformers 5) trace to ops coremltools cannot convert.
    """

    # Added to the attention scores of padding; large enough that softmax gives them nothing,
    # small enough not to overflow Float32 when added to a score.
    PADDING_SCORE = -1e4

    def __init__(self, model: torch.nn.Module) -> None:
        super().__init__()
        self.model = model
        self.register_buffer("position_ids", torch.arange(SEQUENCE_LENGTH).unsqueeze(0))

    def forward(self, input_ids: torch.Tensor, attention_mask: torch.Tensor) -> torch.Tensor:
        position_ids = self.position_ids[:, : input_ids.shape[1]]
        hidden = self.model.embeddings(
            input_ids=input_ids, token_type_ids=torch.zeros_like(input_ids), position_ids=position_ids
        )
        scores_mask = (1.0 - attention_mask[:, None, None, :].to(hidden.dtype)) * self.PADDING_SCORE
        for layer in self.model.encoder.layer:
            output = layer(hidden, attention_mask=scores_mask)
            hidden = output[0] if isinstance(output, tuple) else output
        mask = attention_mask.unsqueeze(-1).to(hidden.dtype)
        summed = (hidden * mask).sum(dim=1)
        counts = mask.sum(dim=1).clamp(min=1e-9)
        return torch.nn.functional.normalize(summed / counts, p=2, dim=1)


def load() -> tuple[AutoTokenizer, PooledEncoder]:
    os.environ.setdefault("HF_HUB_OFFLINE", "1")
    tokenizer = AutoTokenizer.from_pretrained(MODEL_ID)
    model = AutoModel.from_pretrained(MODEL_ID, attn_implementation="eager").eval()
    return tokenizer, PooledEncoder(model).eval()


def encode_inputs(tokenizer: AutoTokenizer, text: str, length: int = SEQUENCE_LENGTH) -> dict[str, np.ndarray]:
    tokens = tokenizer(text, padding="max_length", truncation=True, max_length=length, return_tensors="np")
    return {
        "input_ids": tokens["input_ids"].astype(np.int32),
        "attention_mask": tokens["attention_mask"].astype(np.int32),
    }


def convert() -> None:
    tokenizer, encoder = load()
    example = encode_inputs(tokenizer, CHECK_SENTENCES[2])
    with torch.no_grad():
        traced = torch.jit.trace(
            encoder,
            (torch.from_numpy(example["input_ids"]).long(), torch.from_numpy(example["attention_mask"]).long()),
        )
    shape = ct.EnumeratedShapes(shapes=[[1, length] for length in SEQUENCE_LENGTHS], default=[1, SEQUENCE_LENGTH])
    mlmodel = ct.convert(
        traced,
        inputs=[
            ct.TensorType(name="input_ids", shape=shape, dtype=np.int32),
            ct.TensorType(name="attention_mask", shape=shape, dtype=np.int32),
        ],
        outputs=[ct.TensorType(name="embedding", dtype=np.float32)],
        convert_to="mlprogram",
        compute_precision=ct.precision.FLOAT32,
        minimum_deployment_target=ct.target.iOS18,
    )
    mlmodel = linear_quantize_weights(
        mlmodel, OptimizationConfig(global_config=OpLinearQuantizerConfig(mode="linear_symmetric"))
    )
    mlmodel.short_description = f"{MODEL_ID} (Apache-2.0): mean-pooled, unit-length sentence embedding"

    OUT.mkdir(parents=True, exist_ok=True)
    if MODEL_FILE.exists():
        shutil.rmtree(MODEL_FILE)
    mlmodel.save(str(MODEL_FILE))
    vocab = sorted(tokenizer.get_vocab().items(), key=lambda item: item[1])
    if [index for _, index in vocab] != list(range(len(vocab))):
        sys.exit("vocabulary ids are not contiguous; vocab.txt would misnumber tokens")
    VOCAB_FILE.write_text("\n".join(token for token, _ in vocab) + "\n", encoding="utf-8")
    print(f"wrote {MODEL_FILE.relative_to(ROOT)} and {VOCAB_FILE.relative_to(ROOT)} ({len(vocab)} tokens)")


def check() -> None:
    tokenizer, encoder = load()
    mlmodel = ct.models.MLModel(str(MODEL_FILE), compute_units=ct.ComputeUnit.CPU_ONLY)
    worst = 1.0
    for sentence in CHECK_SENTENCES:
        inputs = encode_inputs(tokenizer, sentence)
        with torch.no_grad():
            reference = encoder(
                torch.from_numpy(inputs["input_ids"]).long(), torch.from_numpy(inputs["attention_mask"]).long()
            )[0].numpy()
        for length in SEQUENCE_LENGTHS:
            if int(inputs["attention_mask"].sum()) > length:
                continue
            converted = np.asarray(mlmodel.predict(encode_inputs(tokenizer, sentence, length))["embedding"]).reshape(-1)
            cosine = float(np.dot(reference, converted) / (np.linalg.norm(reference) * np.linalg.norm(converted)))
            worst = min(worst, cosine)
            print(f"{cosine:.5f}  [{length:>3}] {sentence}")
    if worst < GATE_MIN_COSINE:
        sys.exit(f"FAIL: worst cosine {worst:.5f} < {GATE_MIN_COSINE}")
    print(f"PASS: worst cosine {worst:.5f} >= {GATE_MIN_COSINE}")


def entry_text(entry: dict[str, object]) -> str:
    """The text an entry is embedded from; mirrors `SemanticSearch.text(for:)` exactly, an empty
    Maori name included (Swift joins every non-nil name)."""
    names = [entry.get(key) for key in ("commonName", "maoriName", "scientificName")]
    summary = entry["summary"]
    summary_text = summary["text"] if isinstance(summary, dict) else str(summary)
    return " ".join(str(name) for name in names if name is not None) + ". " + summary_text


def vectors() -> None:
    tokenizer, _ = load()
    mlmodel = ct.models.MLModel(str(MODEL_FILE), compute_units=ct.ComputeUnit.CPU_ONLY)
    catalogue = json.loads(CATALOGUE_FILE.read_text(encoding="utf-8"))
    rows: list[np.ndarray] = []
    index: list[dict[str, str]] = []
    for entry in catalogue:
        text = entry_text(entry)
        embedding = np.asarray(mlmodel.predict(encode_inputs(tokenizer, text))["embedding"]).reshape(-1)
        rows.append(embedding.astype("<f2"))
        index.append({"id": str(entry["id"]), "textSHA256": hashlib.sha256(text.encode("utf-8")).hexdigest()})
    VECTORS_FILE.write_bytes(np.stack(rows).tobytes())
    VECTORS_INDEX_FILE.write_text(
        json.dumps({"model": MODEL_ID, "dimension": int(rows[0].size), "entries": index}, indent=1) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(rows)} vectors to {VECTORS_FILE.relative_to(ROOT)}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("step", choices=["convert", "check", "vectors"])
    {"convert": convert, "check": check, "vectors": vectors}[parser.parse_args().step]()


if __name__ == "__main__":
    main()

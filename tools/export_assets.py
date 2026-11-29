#!/usr/bin/env python3
"""Bundle the tiny-voca assets the app ships inside the APK.

The reproducible build's Docker context excludes `models/` (weights are
gitignored), so everything the runtime needs is mirrored into `assets/`.

The device bundles the **f32** model, not the int8 one: quantize_dynamic emits
ConvInteger nodes, which the pinned ORT 1.15.1 Android AAR (a minimal mobile
build) does not implement. The int8 model remains available for host tests
with a full onnxruntime build.

Inputs (produced by model_pipeline.py):
  models/raw/tiny-voca/onnx/model.onnx
  models/raw/tiny-voca/phonemizer/{lexicon.tsv,homographs.json,align.json,
                                   g2p.json,g2p.npz,lexicon.json}
Outputs:
  assets/tiny_voca/model.onnx          f32 acoustic model (21.4 MB)
  assets/tiny_voca/lexicon.tsv         word -> CMUdict phones
  assets/tiny_voca/homographs.json     POS/spelling disambiguation data
  assets/tiny_voca/align.json          homograph alignment scores
  assets/tiny_voca/g2p.json            G2P hyper-parameters + symbols
  assets/tiny_voca/g2p.bin             flat float32 weights, row-major
  assets/tiny_voca/g2p_manifest.json   name -> {offset, shape}

Run: .venv/bin/python tools/export_assets.py
"""
import json
import shutil
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
PROCESSED = ROOT / "models" / "raw" / "tiny-voca" / "onnx" / "model.onnx"
PHON = ROOT / "models" / "raw" / "tiny-voca" / "phonemizer"
OUT = ROOT / "assets" / "tiny_voca"

NPZ_ARRAYS = [
    "slot", "embed__weight",
    "gru__weight_ih_l0", "gru__weight_hh_l0",
    "gru__bias_ih_l0", "gru__bias_hh_l0",
    "gru__weight_ih_l0_reverse", "gru__weight_hh_l0_reverse",
    "gru__bias_ih_l0_reverse", "gru__bias_hh_l0_reverse",
    "gru__weight_ih_l1", "gru__weight_hh_l1",
    "gru__bias_ih_l1", "gru__bias_hh_l1",
    "gru__weight_ih_l1_reverse", "gru__weight_hh_l1_reverse",
    "gru__bias_ih_l1_reverse", "gru__bias_hh_l1_reverse",
    "out__weight", "out__bias",
]


def main() -> None:
    if not PROCESSED.exists():
        sys.exit(f"missing {PROCESSED} — run tools/model_pipeline.py first")
    if not PHON.exists():
        sys.exit(f"missing {PHON} — run tools/model_pipeline.py first")

    OUT.mkdir(parents=True, exist_ok=True)

    shutil.copyfile(PROCESSED, OUT / "model.onnx")
    for name in ("lexicon.tsv", "homographs.json", "align.json", "g2p.json"):
        shutil.copyfile(PHON / name, OUT / name)

    # dizione's small hand-written rule tables drive function-word stress,
    # phrases, exceptions and letter naming.
    tables = ROOT / "models" / "raw" / "dizione" / "src" / "dizione" / "data"
    for name in (
        "function_words.txt", "phrases.txt", "exceptions.txt",
        "letters.txt", "abbreviations.txt", "units.txt", "chat.txt",
        "endings.txt",
    ):
        shutil.copyfile(tables / name, OUT / name)
    print(f"  ok    model + phonemizer data + rule tables -> "
          f"{OUT.relative_to(ROOT)}")

    # Flatten the NPZ into one float32 buffer + a tiny JSON index. NPY parsing
    # in Dart would need an extra zip dependency and byte-order handling; this
    # way the runtime just reads a Float32List with seek offsets.
    z = np.load(PHON / "g2p.npz")
    missing = [n for n in NPZ_ARRAYS if n not in z.files]
    if missing:
        sys.exit(f"g2p.npz missing arrays: {missing}")
    blob = bytearray()
    manifest = {}
    for name in NPZ_ARRAYS:
        arr = np.ascontiguousarray(z[name], dtype=np.float32)
        manifest[name] = {
            "offset": len(blob) // 4,
            "shape": list(arr.shape),
        }
        blob += arr.tobytes(order="C")
    (OUT / "g2p.bin").write_bytes(blob)
    (OUT / "g2p_manifest.json").write_text(json.dumps(manifest, separators=(",", ":")))
    print(f"  ok    g2p weights: {len(blob)/1e6:.1f} MB, {len(manifest)} arrays")


if __name__ == "__main__":
    main()

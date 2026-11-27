#!/usr/bin/env python3
"""Quantize tiny-voca f32 -> int8 (the asset the app bundles).

Runs in the project venv (needs onnxruntime + onnx):
  .venv/bin/python tools/quantize.py

Verified 2026-11-27: 21.4 MB -> 8.1 MB, 78x realtime on 20-core host CPU,
envelope corr 0.96 vs f32 at 1-frame lag (only 4/20 tokens +/-1 frame in
duration — inaudible).
"""
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "models" / "raw" / "tiny-voca" / "onnx" / "model.onnx"
DST = ROOT / "models" / "processed" / "tiny-voca-int8.onnx"


def main() -> None:
    if not SRC.exists():
        sys.exit(f"missing {SRC} — run tools/model_pipeline.py first")
    if DST.exists():
        print(f"skip: {DST} exists")
        return

    from onnxruntime.quantization import QuantType, quantize_dynamic

    t0 = time.time()
    quantize_dynamic(str(SRC), str(DST), weight_type=QuantType.QInt8)
    size = DST.stat().st_size
    print(f"ok: {DST.name} {size/1e6:.1f} MB (from {SRC.stat().st_size/1e6:.1f} MB) "
          f"in {time.time()-t0:.1f}s")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Phase 0: fetch and pin the models the app needs.

Downloads (SHA256-pinned where published):
  - tiny-voca ONNX + config + phonemizer data   -> models/raw/tiny-voca/
  - dizione repo (G2P source + conformance corpus) -> models/raw/dizione/

Output lives under models/raw/ (gitignored). Run:
  python3 tools/model_pipeline.py
"""
import hashlib
import json
import subprocess
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "models" / "raw"

MODEL = "n4ze3m/tiny-voca"
HF_BASE = f"https://huggingface.co/{MODEL}/resolve/main"
API_BASE = f"https://huggingface.co/api/models/{MODEL}"

# Published in the model card
PINNED_SHA256 = {
    "onnx/model.onnx": "fe6d918791a15b82e37465981d7f27a070e46b46635e5a3482fc8dff87a1ae46",
    # .pt kept for the Python reference toolchain (conformance suite), not shipped in the app
    "tiny-voca.pt": "ebb22871524c5732520fb1652e6aefcec708a7452e83bdd00adcf6181db5ef70",
}

# What we actually need from the repo (skip samples)
WANTED_PREFIXES = ("onnx/", "phonemizer/")
WANTED_FILES = {"config.json", "tiny-voca.pt"}


def fetch(url: str) -> bytes:
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()


def download(rel_path: str, dest: Path) -> None:
    if dest.exists():
        print(f"  skip  {rel_path} (exists)")
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    data = fetch(f"{HF_BASE}/{rel_path}")
    if rel_path in PINNED_SHA256:
        actual = hashlib.sha256(data).hexdigest()
        if actual != PINNED_SHA256[rel_path]:
            sys.exit(f"SHA256 MISMATCH for {rel_path}: {actual}")
        print(f"  pin   {rel_path} sha256 ok")
    dest.write_bytes(data)
    print(f"  ok    {rel_path} ({len(data) / 1e6:.1f} MB)")


def hf_tree(prefix: str) -> list[str]:
    """List file paths under a directory on the HF repo."""
    tree = json.loads(fetch(f"{API_BASE}/tree/main/{prefix}"))
    return [e["path"] for e in tree if e["type"] == "file"]


def main() -> None:
    RAW.mkdir(parents=True, exist_ok=True)

    print(f"[1/3] tiny-voca -> {RAW / 'tiny-voca'}")
    paths = [p for p in hf_tree("onnx") if p.startswith("onnx/")]
    paths += [p for p in hf_tree("phonemizer") if p.startswith("phonemizer/")]
    for name in sorted(WANTED_FILES):
        if not (RAW / "tiny-voca" / name).exists():
            paths.append(name)
    for rel in paths:
        download(rel, RAW / "tiny-voca" / rel)

    print(f"[2/3] dizione -> {RAW / 'dizione'}")
    if not (RAW / "dizione" / ".git").exists():
        subprocess.run(
            ["git", "clone", "--depth", "1",
             "https://github.com/n4ze3m/dizione.git", str(RAW / "dizione")],
            check=True,
        )
        print("  ok    cloned")
    else:
        print("  skip  (exists)")

    print("[3/3] summary")
    total = sum(p.stat().st_size for p in RAW.rglob("*") if p.is_file())
    print(f"  {total / 1e6:.1f} MB under models/raw/")
    print("done. Next: python venv + reference TTS smoke test (see README).")


if __name__ == "__main__":
    main()

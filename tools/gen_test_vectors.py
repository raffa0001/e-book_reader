#!/usr/bin/env python3
"""Generate phonemizer conformance test vectors for the Dart port.

Runs the reference dizione (Python) on its own tricky-sentence corpus and a
plain-prose sample, saving (text, ids, stress, symbols) so the Dart port can
be validated byte-for-byte against the reference.

Run: python3 tools/gen_test_vectors.py
Out: models/reference/test_vectors.json
"""
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "models" / "raw"
OUT = ROOT / "models" / "reference" / "test_vectors.json"

os.environ["DIZIONE_DATA"] = str(RAW / "tiny-voca" / "phonemizer")
sys.path.insert(0, str(RAW / "dizione" / "src"))
import dizione  # noqa: E402

def parse_blocks(path: Path) -> list[dict]:
    """Parse the TEXT/SAID/PHONES blocks of tricky_sentences.txt."""
    blocks, current = [], {}
    for line in path.read_text().splitlines():
        line = line.strip()
        if line.startswith("#"):
            continue
        if not line:
            if current:
                blocks.append(current)
                current = {}
            continue
        for key in ("TEXT", "SAID", "PHONES"):
            if line.startswith(key + ":"):
                if key == "TEXT" and current:
                    blocks.append(current)  # new block starts
                    current = {}
                current[key.lower()] = line[len(key) + 1:].strip()
                break
    if current:
        blocks.append(current)
    return [b for b in blocks if "text" in b]

# Extra plain-prose sentences covering the cases a book reader meets:
# names, numbers, dates, money, units, abbreviations, URLs, code-ish text.
EXTRA = [
    "The meeting moved to 3:30 pm on March 14th, so we have about 45 minutes left.",
    "Dr. Patel paid $12.99 on 3/14 for the 500 ml bottle.",
    "Version 2.4.1 of Python 3.12 shipped on 15.11.2026.",
    "She never saw the sea before and stood at the edge of the water.",
    "I read the book you read yesterday and recorded what I heard.",
    "The temperature rose to 21,5 degrees over 3.5 m of water.",
    "Call 020 7946 0018 or write to help@shop.example.co.uk.",
    "Order #A7-4419 was delivered by RTX 4070 Ti on Mon.-Fri.",
    "Kayleigh was well-read and co-authored a paper on coronaviruses.",
    "The file sales_2026-Q3.xlsx weighs 1.299,50 MB and is 3,5% larger.",
]


def main() -> None:
    blocks = parse_blocks(RAW / "dizione" / "tests" / "data" / "tricky_sentences.txt")
    entries = [(b.get("text"), b.get("said"), b.get("phones")) for b in blocks]
    entries += [(t, None, None) for t in EXTRA]

    vectors = []
    skipped = 0
    for i, (text, said, phones) in enumerate(entries):
        try:
            r = dizione.phonemize(text)
        except ValueError:
            skipped += 1
            print(f"  skip #{i}: nothing to pronounce: {text[:60]!r}")
            continue
        vectors.append({
            "id": i,
            "text": text,
            "expected_words": said,      # from the corpus (normaliser output)
            "expected_phones": phones,   # token stretch that must appear
            "ids": list(r.ids),
            "stress": list(r.stress),
            "symbols": str(r),
        })

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(vectors, indent=1))
    print(f"{len(vectors)} vectors ({skipped} skipped) -> {OUT.relative_to(ROOT)}")
    # Show a couple for eyeballing
    for v in vectors[:2] + vectors[-2:]:
        print(f"  #{v['id']}: {v['text'][:60]!r} -> {v['symbols'][:80]}")


if __name__ == "__main__":
    main()

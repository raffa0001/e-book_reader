#!/usr/bin/env python3
"""Generate word-level conformance vectors for the G2P unknown-word model.

The ONNX export route was abandoned (verified 2026-11-27): torch's GRUCell
blends its gates differently than dizione's reference GRU (max diff ~1.2
on hidden states; 99.6% word-prediction mismatch), so an export built on
nn.GRUCell would encode a different function. The author of g2p.py marks
its NumPy arithmetic "the reference for the portable implementation", so
the Dart port implements g2p.py directly (embed + slots -> 2-layer bidir
GRU (standard Cho blend) -> linear -> log-softmax -> CTC greedy) and is
verified against these vectors.

Vector: {word, plain (spellable form), ids (letter indices), symbols
(predicted CMUdict symbols with stress)}. Deterministic seed.

Run: .venv/bin/python tools/gen_g2p_vectors.py
Out: models/reference/g2p_vectors.json
"""
import json
import os
import random
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PHON = ROOT / "models" / "raw" / "tiny-voca" / "phonemizer"
OUT = ROOT / "models" / "reference" / "g2p_vectors.json"
DICT = Path("/usr/share/dict/words")

os.environ["DIZIONE_DATA"] = str(PHON)
sys.path.insert(0, str(ROOT / "models" / "raw" / "dizione" / "src"))
from dizione.g2p import Model  # noqa: E402  (NumPy reference)


def main() -> None:
    settings = json.loads((PHON / "g2p.json").read_text())
    model = Model(PHON)
    lexicon = {line.split("\t")[0].lower()
               for line in (PHON / "lexicon.tsv").read_text().splitlines()
               if line.strip()}
    letters = {c: i + 1 for i, c in enumerate(settings["letters"])}

    rng = random.Random(20261127)

    known = [w for w in lexicon if re.fullmatch(r"[a-z']{3,24}", w)]
    rng.shuffle(known)
    words = known[:1000]

    unknown = []
    if DICT.exists():
        pool = [w.lower() for w in DICT.read_text().splitlines()
                if re.fullmatch(r"[a-z']{3,20}", w.lower())
                and w.lower() not in lexicon]
        rng.shuffle(pool)
        unknown = pool[:1000]
    else:
        print(f"WARN: {DICT} missing — using pseudo-words instead")
        abc = "abcdefghijklmnopqrstuvwxyz"
        while len(unknown) < 1000:
            w = "".join(rng.choice(abc) for _ in range(rng.randint(3, 12)))
            if w not in lexicon and w not in unknown:
                unknown.append(w)
    words += unknown

    vectors = []
    empty = 0
    for w in words:
        plain = model.spellable(w)
        if not plain:
            empty += 1
            continue
        symbols = model.predict(w)
        vectors.append({
            "word": w,
            "plain": plain,
            "ids": [letters[c] for c in plain],
            "symbols": symbols,
        })

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(vectors, indent=1))
    sizes = [len(v["symbols"]) for v in vectors]
    print(f"{len(vectors)} word vectors ({empty} empty skipped) -> "
          f"{OUT.relative_to(ROOT)}")
    print(f"avg output length: {sum(sizes) / len(sizes):.1f} symbols")
    for v in vectors[:3]:
        print(f"  {v['word']!r} -> {v['symbols']}")


if __name__ == "__main__":
    main()

# E-Books 🦄

Android tablet e-book reader with on-device AI narration, dictionary, and
translation. Flutter app — lives in `python_projects/` by convention,
not actually Python.

## Features (final spec)

- **Library** — import PDF + EPUB, covers, search, collections, continue-where-left
- **Reader** — page mode (faithful PDF) + reflow mode (font family/size/spacing),
  3 themes: light / dark / sepia-brown
- **Audio AI** — [tiny-voca](https://huggingface.co/n4ze3m/tiny-voca) ONNX on-device
  (F2/M2 voices, 0.7–1.5× speed) + dizione phonemizer ported to Dart,
  word-by-word highlight synced to the voice, cached synthesis
- **Dictionary** — tap/long-press word → definition + examples + 🔊 (our TTS); saved words
- **Translator** — NLLB-200-distilled-600M on-device (~600 MB, downloaded on first use,
  200 languages incl. Tagalog) + optional cloud (Google) for quality;
  tap word/paragraph → English; bilingual side-by-side mode; "translate this book" job
- **Everything routes through English** — foreign doc → English on screen →
  dictionary + TTS + highlight all work on the translation

## Stack (approved)

| Layer | Choice |
|---|---|
| Framework | Flutter (Dart 3.x), Material 3, minSdk API 26, target API 35 |
| State | Riverpod |
| Persistence | drift (SQLite) + shared_preferences |
| PDF | pdfx (pdfium) |
| EPUB | `epub_pro` (parse) + `flutter_readium` spike for rendering; fallback: reflow on engine `Paragraph` |
| TTS | tiny-voca `model.onnx` (int8 at build time) + dizione Dart port |
| G2P | **Dart port of `g2p.py` directly** (no ONNX: torch GRUCell gate blend differs from the reference; author marks the NumPy arithmetic as the portable reference) — verified against `models/reference/g2p_vectors.json` (2000 words) |
| Runtime | onnxruntime via Flutter FFI — **vendored at `third_party/onnxruntime`** (upstream 1.4.1 pins compileSdk 33; AAR needs ≥34) |
| Playback | audioplayers (chunk queue); upgrade path: AAudio ring buffer |
| Translation | NLLB-200-distilled-600M ONNX int8 |
| Dictionary | dictionaryapi.dev (free, no key) |
| Import | file_picker (SAF) |

## Dev stack

- Host: Linux, JDK 21, Android SDK 34/36 + build-tools 36 + NDK, Python 3.12
- Flutter 3.50.1 (Dart 3.14.0) at ~/flutter
- Model pipeline: `tools/model_pipeline.py` — SHA256-pinned downloads,
  int8 quantization, G2P ONNX export, dizione reference test-vector generation
- Quality gate: conformance suite — dizione's 229 `tricky_sentences.txt`
  blocks (in `models/reference/test_vectors.json`, 239 vectors incl. expected
  words/phones) + full id/stress/symbol match vs the Python reference
- Tests: `dart test`, `flutter_test` + goldens; device: tablet via USB (emulator until then)
- Python reference TTS: `.venv/bin/python -m tiny_voca.infer ...` with
  `DIZIONE_DATA=models/raw/tiny-voca/phonemizer` (verified 2026-11-27: both
  voices, ONNX parity corr 0.99 vs PyTorch reference)

### Supply-chain note (2026-11-27)

`microsoft/onnxruntime` **left GitHub on 2026-11-18** (repo + releases 404).
Implications and mitigations:

- **Android (the app's path) is safe**: the plugin's AAR
  (`com.microsoft.onnxruntime:onnxruntime-android:1.15.1`) is still served by
  Maven Central (verified 200 OK, 22 MB). `flutter build apk` resolves it.
- Host desktop tests need `libonnxruntime.so.1.15.1` on the system (the
  plugin dlopens that exact name on Linux); no official tarball is downloadable
  anymore. `test/ort_smoke_test.dart` skips when the file/model tree is absent.
- PyPI still publishes onnxruntime wheels (1.32.0 as of 2026-11-13) — the
  Python reference tooling is unaffected.

## Phase 0 status (2026-11-27)

- [x] Flutter + Android toolchain verified on host
- [x] Project scaffold, deps resolved (riverpod 3.5, onnxruntime 1.4.1, pdfx 2.11,
      epub_pro 5.6, drift 2.35, audioplayers 6.8, file_picker 13.4, dio 5.11)
- [x] Models fetched + SHA256-pinned (45.5 MB under models/raw/, gitignored)
- [x] Reference TTS verified (F2/M2), ONNX parity confirmed
- [x] Conformance vectors generated (239)
- [x] flutter build apk (first run) — `libonnxruntime.so` confirmed in APK;
      onnxruntime plugin vendored at third_party/ (compileSdk 33 -> 36 fix)
- [x] int8 quantization of tiny-voca for the app asset
      (21.4 MB -> 8.1 MB, corr 0.96 vs f32, `tools/quantize.py`)
- [x] G2P decision: Dart port (torch GRU semantics differ — verified);
      2000 word conformance vectors generated (`tools/gen_g2p_vectors.py`)
- [x] flutter_readium spike — builds + bundles; on-device render check pending tablet
- [x] reproducible build: `tools/setup.sh` (host) + `docker/Dockerfile`
      (fully pinned); clean-container APK verified (sha256 7d8fd7b0…)

## Phases

0. Setup — toolchain, scaffold, model pipeline, onnxruntime smoke test
1. Library + PDF reader — page mode, reflow, fonts, 3 themes (v0.1)
2. Audio engine — dizione Dart port + ONNX + playback + highlight sync
3. Dictionary + EPUB reader
4. Translator — NLLB, bilingual mode, book-translation job, Tagalog test
5. Polish — bookmarks, caches, saved words, app icon

## Building on a new machine

Everything external is pinned to a checksum, so a clean machine builds the
same APK. Two paths:

**A. Host** (uses the system where possible; installs under `$HOME` unless
`FLUTTER_DIR` / `ANDROID_HOME` are set):

```bash
bash tools/setup.sh          # JDK 21, Flutter 3.50.1, Android SDK 37,
                             # python venv (pinned), SHA256-pinned models
flutter build apk --debug    # -> build/app/outputs/flutter-apk/app-debug.apk
```

Idempotent — re-running verifies and only fills what is missing. If the
machine has stale cmdline-tools that cannot see the new SDK packages, the
script replaces them with the pinned build and retries.

**B. Docker** (ephemeral: fetch → build → copy out → delete; nothing is
left on the host except `dist/app-debug.apk`):

```bash
bash tools/docker_build.sh           # build, keep image for rebuilds
bash tools/docker_build.sh --clean   # also remove the image afterwards
```

Pins (same values in `tools/setup.sh` and `docker/Dockerfile`):

| input | pin |
|---|---|
| base image (Docker) | `debian:trixie-slim@sha256:ab3b3c…a575d` (glibc — the Android build-tools ship glibc-linked native binaries, which is also why this is not Alpine; Debian 13 stable provides the Python 3.13 the pinned venv pins need) |
| JDK | Temurin 21.0.11+10 @ sha256 `4b2220…ca4de` |
| Android SDK | cmdline-tools 23.0 (build 16111833) @ sha1+size (the only hashes Google publishes) + `platforms;android-37`, `build-tools;36.0.0`, `platform-tools` |
| Flutter | 3.50.1-stable @ sha256 `4ad17f…2678` |
| Dart deps | `pubspec.lock` (committed) |
| Gradle / AGP / Kotlin | 9.5.0 (wrapper) / 9.3.1 / 2.4.20 (in `android/`, committed) |
| onnxruntime plugin | vendored at `third_party/` (committed) |
| models | SHA256-pinned by `tools/model_pipeline.py`; int8 quantized with the exact onnxruntime in `tools/requirements.txt` |

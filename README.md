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

## Phase 1.1 status (2026-11-29)

- [x] Reader settings sheet — EPUB pages ↔ vertical scroll, 1/2 columns,
      font size, light/sepia/dark themes; PDF pages ↔ continuous scroll,
      two-page spread; TTS speech speed. Persisted in `SharedPreferences`.
- [x] Clickable previous/next page buttons in both readers (Readium
      `goForward/goBackward`, pdfx `jumpToPage` / spread PageController).
- [x] PDF continuous mode uses `BouncingScrollPhysics` (page-snapping mode uses
      `PageScrollPhysics`) so fast swipes glide instead of stopping dead.
      `PdfView` (PhotoViewGallery) still supports pinch-to-zoom.
- [x] **Read aloud** panel in the EPUB reader (the single volume button opens
      it; it never starts speech on its own). One sheet has an engine switch:
      - **Phone voices** — Readium's native device voices, with readable
        language names (e.g. `English (United States)`), voice picker,
        play/pause/resume/stop, previous/next sentence, speech speed and a
        **Follow narration** switch (turn it off if page-following makes the UI
        stutter). Voices are keyed by the book's language with the chosen locale
        as override; switching mid-speech restarts narration so the new voice
        takes effect. Voice rows that share one native engine ID are collapsed.
      - **On-device voices** — the app's own tiny-voca neural voices (Phase 2).
      Switching engines stops the previous one, so two narrations cannot run
      at once.
- [ ] True two-page spread for EPUB remains Readium's `columnCount.two`
      (works best in landscape); PDF two-up is a rendered spread.

## Phase 2 status (2026-11-29)

- [x] **tiny-voca is now used by the app** — the "On-device voices" tab of the
      Read aloud sheet offers two genuinely distinct voices (F2/M2), speed
      0.7–1.5×, Play/Pause/Resume/Stop and a word-by-word highlight strip. It
      opens without playing and works fully offline. These real voices exist
      precisely because the phone's engine usually exposes only one
      synthesizer per language, so same-language "voice" aliases sound alike.
- [x] The acoustic model and phonemizer data are bundled under
      `assets/tiny_voca/` (built from the pinned, gitignored `models/` tree by
      `tools/export_assets.py`). **The device bundles the f32 model (21 MB),
      not the int8 one**: device testing showed the pinned ORT 1.15.1 Android
      AAR has no `ConvInteger` kernel, which `quantize_dynamic` introduces.
      The int8 asset is still used by host tests with a full ORT build. The
      model is copied once into app-private storage and inference runs on an
      ONNX Runtime isolate, so scrolling is not blocked. Synthesized audio is
      cached by text/voice/speed.
- [x] **G2P port verified**: the Dart port of dizione's NumPy `g2p.py`
      (including the reference GRU gate blend and greedy CTC) matches the
      pinned reference on **1992/2000 words (99.6%)** — the eight outliers are
      ZH/SH/JH ties from float32 rounding.
- [x] **Phonemizer port**: full lexicon (124,926 words), function-word stress
      classes, sentence stress/join rules, word tokenization and a practical
      normalizer (contractions, cardinals, money, dates, times, decimals,
      ordinals, common abbreviations). Every output of the 239-vector
      conformance corpus is a valid 76-symbol model input; 12% are byte-exact
      because that corpus is deliberately adversarial (URLs, phone numbers,
      version strings, homographs) rather than ordinary prose.
- [x] Host tests: `flutter analyze` clean, 23 tests pass, including real
      model inference for both voices (1.76 s / 1.50 s for the same text).
- [x] **On-device verified (2026-11-29)**: chapter text is loaded through
      `getResourceUrl` and stripped of XHTML; Play produces audio (audio focus
      held ~41 s), the highlight strip tracks spoken words ("is", "a",
      "particular" …), and tapping Male/M2 restarts playback in the new voice.
      The f32 model loads with no `ConvInteger` error. The merged read-aloud
      sheet was re-verified: both engine tabs render, on-device Play speaks
      with highlights, and switching back to Phone voices abandons audio focus
      (narration stops).

Remaining: full `normalize.py` regex-port for byte-exact conformance, and
in-book WebView highlight (today the highlight strip is in the panel). The
two voices are demonstrably different models; whether they sound distinct
enough on a given speaker is a listening judgement.

## Phase 3 / 5 status (2026-11-29)

- [x] **Dictionary** — library toolbar opens an English dictionary backed by
      the free keyless `dictionaryapi.dev`, with part of speech, definitions,
      examples, pronunciation through tiny-voca, and saved words persisted in
      `SharedPreferences`. Verified on device: a live "hello" lookup returned
      the full entry and saving wrote `dictionary.saved.v1 = ["hello"]`.
- [x] **Bookmarks** — a bookmark button in both readers saves the current
      Readium locator / PDF page. The library's bookmark sheet lists every
      saved position across books, reopens the reader at that position and
      deletes only the bookmark (not the book). Positions survive a reopen.
- [ ] Phase 4 (translator): cloud engines shipped 2026-12-22, see
      "Phase 4 status" below. The on-device NLLB-200 download and the
      "everything routes through English" layer (dictionary/TTS/highlight on
      translated text) remain future work.

## Biyori feedback round (2026-12-22)

Feedback from the app's tester (biyori), addressed in one round:

- [x] **Select text in the EPUB reader opens a native context menu** with
      Copy / Meaning / Read from here (Readium's `configureSelectionActions`;
      on Android custom actions replace the system menu, so Copy is offered
      explicitly).
- [x] **"Meaning" opens a word popup** — part-of-speech blocks, definitions,
      an example, and tiny-voca pronunciation (`word_meaning_sheet.dart`,
      same service path as the dictionary screen).
- [x] **"Read from here" starts narration at the selected word** (chapter
      text sliced from the word's first occurrence) and opens the read-aloud
      sheet so controls and highlight follow the session.
- [x] **Auto-advance page**: when on-device narration finishes a page it
      turns to the next and keeps reading; end of book stops it. Toggle lives
      in the read-aloud sheet (`ReaderSettings.narrationAutoAdvance`, default
      on).
- [x] **Sentence skip** (previous/next) on the on-device controls; the
      controller tracks sentence word boundaries and seeks the player.
- [x] **Progress percentage** in both readers' bottom control bars (EPUB from
      Readium's totalProgression, PDF from page/pageCount).
- [x] **3D page turn for PDF** (`pdf_page_flip.dart`): the turning page
      rotates around the spine edge with perspective while the neighbour page
      waits underneath; button-driven turns in the snapping-pages layout,
      pre-warmed renders, swipes/zoom untouched.
- [ ] **3D page turn for EPUB: not achievable with the current plugin stack.**
      Research (flutter_readium 0.10.1 + Readium toolkit 3.4.0): swipes live
      inside the native WebView with no hook; the toolkit's "animated turns"
      are plain slides, not curls; button-driven turns already animate.
      Options if the effect becomes a hard requirement: a decorative overlay
      curl on page change (M, cosmetic only), or forking toolkit+plugin for a
      real PageTransformer curl (L, two forks). Not undertaken.

## Appearance & read-aloud defaults (2026-12-22)

- [x] **App-wide dark mode**: an appearance toggle in the library app bar
      (Follow system / Light / Dark), persisted in SharedPreferences.
      `MaterialApp` receives light and dark themes built from the same seed
      colour plus a `themeMode` from the store. The reader's content themes
      (light/sepia/dark) stay independent — they colour the book, not the
      chrome.
- [x] **Read aloud opens on the on-device engine**: segment order is
      On-device voices (left, default) then Phone voices (right); switching
      either way still guarantees only one narration runs at a time.
- [x] **Launcher icon**: unicorn-over-open-book mascot, white head in the
      sepia palette. Drawn programmatically by `tools/make_icon.py`
      (Pillow, 2048px master → five densities); adaptive icon (Android 8+)
      plus legacy PNGs. Re-run the script after tweaking coordinates.

## Phase 4 status (2026-12-22)

- [x] **Two translation backends behind one interface** (`translation_engines.dart`):
      - **Google Cloud Translation** — bring-your-own key; free tier covers
        500k characters/month; auto-detects the source language.
      - **MyMemory free tier** — no key, small daily quota, source language
        must be picked (it cannot auto-detect).
      Engine choice + key live in a settings sheet with step-by-step
      instructions for creating a Google key and a "Test key" button.
- [x] **Translate sheet** from both readers' toolbars (globe icon): the EPUB
      entry prefills the chapter at the current position (Readium resource →
      plain text, same loader as narration); the PDF entry starts empty
      because pdfx exposes no page text — paste into it. Source-language
      picker defaults to the book's language; target is English.
- [x] **Per-book cache** — translations keyed by the SHA-256 of the source
      text in `<documents>/translations/<bookId>.json` (atomic write +
      rename); reopening a translated passage is instant and offline.
- [x] Side-by-side (original | translation) toggle and copy-to-clipboard.
- [x] Host tests: response parsing for both engines, the chunker, cache
      round-trip and corrupt-file resilience, settings persistence, engine
      selection (15 new tests; suite now 39, analyzer clean).
- [ ] Not in this delivery: whole-book translation jobs (Readium's TOC-list
      API unconfirmed), translation-aware highlight/dictionary routing, and
      the on-device NLLB-200 optional download (~600 MB first-use asset).

## Phase 1 status (2026-11-29)

- [x] Library screen — cover grid, search, recency sort, import, delete
- [x] Import EPUB + PDF via `file_picker`; SHA-256 dedupe; app-private copies
- [x] Metadata + cover extraction — `epub_pro` (EPUB), `pdfx` (PDF page 1)
- [x] EPUB reader — Readium, saves/restores a `Locator` per book
- [x] PDF reader — pdfx page mode, saves/restores the page number
- [x] On-device verification: imported both formats, turned pages, reopened at
      the saved position (`app_flutter/library/index.json`)
- [ ] Open-with intent filters, collections, reflow mode, themes, bookmarks

### Library storage

```
<app documents>/library/
  index.json             metadata index (atomic write, quarantined if corrupt)
  books/<sha256>.<ext>   the imported copy
  covers/<sha256>.png    extracted cover, if any
```

Copy-on-import is deliberate: Readium and pdfx both need a real file path, and
a copy survives SAF permission loss, moves and cloud-only files. The index is
plain JSON today (no native SQLite); `LibraryRepository` isolates the store so
drift can replace it when queries outgrow a single file.

## Phases

0. Setup — toolchain, scaffold, model pipeline, onnxruntime smoke test
1. Library + EPUB/PDF readers — page mode, persistence (v0.1)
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

The app's narration assets live in `assets/tiny_voca/` because the Docker
context excludes `models/`. On a dev checkout, regenerate them after changing
models with:

```bash
.venv/bin/python tools/model_pipeline.py
.venv/bin/python tools/quantize.py
.venv/bin/python tools/export_assets.py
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

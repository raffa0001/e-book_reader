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
| G2P | ONNX (1.8 MB) exported from dizione's PyTorch source; fallback: Dart GRU |
| Runtime | onnxruntime via Flutter FFI; fallback: wrapper over onnxruntime Android AAR |
| Playback | audioplayers (chunk queue); upgrade path: AAudio ring buffer |
| Translation | NLLB-200-distilled-600M ONNX int8 |
| Dictionary | dictionaryapi.dev (free, no key) |
| Import | file_picker (SAF) |

## Dev stack

- Host: Linux, JDK 21, Android SDK 34/36 + build-tools 36 + NDK, Python 3.12
- Flutter: install in Phase 0
- Model pipeline: `tools/model_pipeline.py` — SHA256-pinned downloads,
  int8 quantization, G2P ONNX export, dizione reference test-vector generation
- Quality gate: conformance suite — dizione's 229 `tricky_sentences.txt`
  + corpus token comparison (Dart port must match Python reference)
- Tests: `dart test`, `flutter_test` + goldens; device: tablet via USB (emulator until then)

## Phases

0. Setup — toolchain, scaffold, model pipeline, onnxruntime smoke test
1. Library + PDF reader — page mode, reflow, fonts, 3 themes (v0.1)
2. Audio engine — dizione Dart port + ONNX + playback + highlight sync
3. Dictionary + EPUB reader
4. Translator — NLLB, bilingual mode, book-translation job, Tagalog test
5. Polish — bookmarks, caches, saved words, app icon

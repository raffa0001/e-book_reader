// Device-level behaviour (Readium opening an EPUB, TTS) is verified on the
// tablet/emulator; this file guards the pure-Dart parts that can run in a
// host test. Replace as the app grows.
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('placeholder: host-testable unit tests land here (Phase 2: phonemizer)', () {
    expect(2 + 2, 4);
  });
}

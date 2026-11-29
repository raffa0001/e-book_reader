import 'package:ebooks/features/reader/reader_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('settings survive a JSON round trip', () {
    const ReaderSettings original = ReaderSettings(
      epubLayout: EpubLayout.scroll,
      columns: PageColumns.two,
      pdfLayout: PdfLayout.continuous,
      twoPages: true,
      theme: ReaderTheme.sepia,
      fontScale: 1.3,
      ttsSpeed: 1.2,
      ttsVoiceId: 'it-it voice',
      ttsVoiceLanguage: 'en',
      ttsVoiceLocale: 'it-IT',
      narrationFollow: false,
      tinyVocaVoice: 1,
      tinyVocaSpeed: 1.25,
    );

    final ReaderSettings restored = ReaderSettings.fromJson(original.toJson());

    expect(restored.epubLayout, EpubLayout.scroll);
    expect(restored.columns, PageColumns.two);
    expect(restored.pdfLayout, PdfLayout.continuous);
    expect(restored.twoPages, isTrue);
    expect(restored.theme, ReaderTheme.sepia);
    expect(restored.fontScale, 1.3);
    expect(restored.ttsSpeed, 1.2);
    expect(restored.ttsVoiceId, 'it-it voice');
    expect(restored.ttsVoiceLanguage, 'en');
    expect(restored.ttsVoiceLocale, 'it-IT');
    expect(restored.narrationFollow, isFalse);
    expect(restored.tinyVocaVoice, 1);
    expect(restored.tinyVocaSpeed, 1.25);
    expect(ReaderSettings.defaults.narrationFollow, isTrue);
  });

  test('unknown enum values fall back to defaults instead of throwing', () {
    final ReaderSettings restored = ReaderSettings.fromJson(<String, dynamic>{
      'epubLayout': 'nonsense',
      'theme': 'neon',
      'fontScale': 'not a number',
    });

    expect(restored.epubLayout, EpubLayout.paginated);
    expect(restored.theme, ReaderTheme.system);
    expect(restored.fontScale, 1.0);
  });

  test('themes map to Readium colors, system theme does not', () {
    expect(ReaderSettings.defaults.colors, isNull);
    expect(
      const ReaderSettings(theme: ReaderTheme.dark).colors?.background,
      const Color(0xFF121212),
    );
    expect(
      const ReaderSettings(theme: ReaderTheme.sepia).colors?.text,
      const Color(0xFF4A3B2A),
    );
  });
}

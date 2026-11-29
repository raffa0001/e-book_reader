import 'package:flutter_test/flutter_test.dart';

import 'package:ebooks/features/reader/language_names.dart';

void main() {
  test('formats common speech-engine language tags', () {
    expect(languageDisplayName('en'), 'English');
    expect(languageDisplayName('en-US'), 'English (United States)');
    expect(languageDisplayName('pt_BR'), 'Portuguese (Brazil)');
    expect(languageDisplayName('es-419'), 'Spanish (Latin America)');
    expect(languageDisplayName('zh-Hant-TW'), 'Chinese (Traditional, Taiwan)');
    expect(languageDisplayName('cmn-Hans-CN'), 'Mandarin (Simplified, China)');
  });

  test('falls back gracefully for unknown tags', () {
    expect(languageDisplayName('xx-ZZ'), 'XX');
    expect(languageDisplayName(''), 'Unknown language');
  });
}

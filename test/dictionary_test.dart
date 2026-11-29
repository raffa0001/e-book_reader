import 'package:ebooks/features/dictionary/dictionary_entry.dart';
import 'package:ebooks/features/dictionary/dictionary_screen.dart';
import 'package:ebooks/features/dictionary/dictionary_service.dart';
import 'package:ebooks/features/dictionary/saved_words_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeService extends DictionaryService {
  @override
  Future<DictionaryEntry?> lookup(String word) async => DictionaryEntry(
        word: word.toLowerCase(),
        phonetic: '/həˈloʊ/',
        meanings: <DictionaryMeaning>[
          DictionaryMeaning(
            partOfSpeech: 'interjection',
            definitions: const <String>['Used as a greeting.'],
            examples: const <String>['Hello, how are you?'],
          ),
        ],
      );
}

void main() {
  testWidgets('dictionary lookup and saved words', (WidgetTester tester) async {
    final SavedWordsStore saved = SavedWordsStore.memory();
    await tester.pumpWidget(MaterialApp(
      home: DictionaryScreen(service: _FakeService(), saved: saved),
    ));

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.byTooltip('Look up'));
    await tester.pumpAndSettle();

    expect(find.text('interjection'), findsOneWidget);
    expect(find.textContaining('Used as a greeting.'), findsOneWidget);
    expect(find.textContaining('Hello, how are you?'), findsOneWidget);

    await tester.tap(find.byTooltip('Save word'));
    await tester.pumpAndSettle();
    expect(saved.words, <String>['hello']);
    // The headword now also appears as a saved-word chip.
    expect(find.text('hello'), findsNWidgets(2));
  });
}

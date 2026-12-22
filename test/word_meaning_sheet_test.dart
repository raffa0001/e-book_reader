import 'package:ebooks/features/dictionary/dictionary_entry.dart';
import 'package:ebooks/features/dictionary/dictionary_service.dart';
import 'package:ebooks/features/dictionary/word_meaning_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Fake extends DictionaryService {
  final List<String> asked = <String>[];

  @override
  Future<DictionaryEntry?> lookup(String word) async {
    asked.add(word);
    return null;
  }
}

void main() {
  testWidgets('each word of a phrase can be picked', (
    WidgetTester tester,
  ) async {
    final _Fake service = _Fake();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordMeaningSheet(word: 'The old ledger, the', service: service),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    await tester.tap(find.widgetWithText(ChoiceChip, 'ledger'));
    await tester.pumpAndSettle();
    expect(service.asked, <String>['the', 'ledger']);
    expect(find.text('No definition found for "ledger".'), findsOneWidget);
  });
}

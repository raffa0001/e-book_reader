import 'dart:io';

import 'package:ebooks/app.dart';
import 'package:ebooks/data/library_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/fake_extractor.dart';

void main() {
  testWidgets(
    'empty library shows the import call to action',
    (WidgetTester tester) async {
      // testWidgets runs in a fake-async zone, so real file I/O must go
      // through runAsync (or the sync variants).
      final Directory temporary =
          Directory.systemTemp.createTempSync('ebooks_widget_test');
      addTearDown(() => temporary.deleteSync(recursive: true));

      final LibraryRepository repository = LibraryRepository.at(
        Directory(p.join(temporary.path, 'library')),
        extractor: const FakeMetadataExtractor(),
      );
      await tester.runAsync(repository.load);

      await tester.pumpWidget(EbooksApp(repository: repository));
      // Fixed pumps: pumpAndSettle can wait on the search field's cursor timer.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Library'), findsOneWidget);
      expect(find.text('No books yet'), findsOneWidget);
      expect(find.text('Import books'), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}

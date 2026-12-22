import 'package:ebooks/features/reader/curl/book_text.dart';
import 'package:ebooks/features/reader/curl/curl_pager.dart';
import 'package:ebooks/features/reader/curl/paginator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('extractBlocks keeps headings and paragraphs, drops markup', () {
    final List<TextBlock> blocks = extractBlocks(
      '<html><head><title>x</title></head><body><h1>Title</h1>'
      '<p>One <b>bold</b>\n word.</p><div><p>Two</p></div></body></html>',
    );
    expect(blocks.map((TextBlock b) => b.text), <String>[
      'Title',
      'One bold word.',
      'Two',
    ]);
    expect(blocks.first.kind, BlockKind.heading);
  });

  test('paginate splits long text into pages that fit', () {
    const TextStyle body = TextStyle(fontSize: 16, height: 1.5);
    final PageStyle style = PageStyle(
      size: const Size(300, 200),
      body: body,
      heading: body.copyWith(fontSize: 24),
      paragraphGap: 8,
    );
    final List<TextBlock> blocks = <TextBlock>[
      TextBlock(BlockKind.paragraph, 'word ' * 400),
    ];
    final List<BookPage> pages = paginate(blocks, style);
    expect(pages.length, greaterThan(3));
    final String joined = pages
        .expand((BookPage p) => p.fragments)
        .map((PageFragment f) => f.text)
        .join(' ');
    expect(joined.split(' ').where((String w) => w == 'word').length, 400);
  });

  testWidgets('dragging reveals the next page under the fold', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CurlPager(
            current: const Center(child: Text('PAGE ONE')),
            next: const Center(child: Text('PAGE TWO')),
            previous: null,
            paper: Colors.white,
            onTurned: (bool _) {},
          ),
        ),
      ),
    );
    expect(find.text('PAGE TWO'), findsNothing);
    final TestGesture g = await tester.startGesture(const Offset(700, 300));
    await g.moveBy(const Offset(-250, 0));
    await tester.pump();
    expect(find.text('PAGE TWO'), findsOneWidget);
    expect(find.text('PAGE ONE'), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a completed drag reports a forward turn; no page back', (
    WidgetTester tester,
  ) async {
    final List<bool> turns = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CurlPager(
            current: const Text('A'),
            next: const Text('B'),
            previous: null,
            paper: Colors.white,
            onTurned: turns.add,
          ),
        ),
      ),
    );
    TestGesture g = await tester.startGesture(const Offset(700, 300));
    await g.moveBy(const Offset(-400, 0));
    await g.up();
    await tester.pumpAndSettle();
    expect(turns, <bool>[true]);

    g = await tester.startGesture(const Offset(300, 300));
    await g.moveBy(const Offset(300, 0));
    await tester.pump();
    expect(find.text('B'), findsNothing); // nothing before the first page
    await g.up();
    await tester.pumpAndSettle();
    expect(turns, <bool>[true]);
  });
}

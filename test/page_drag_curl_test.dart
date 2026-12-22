import 'package:ebooks/features/reader/page_drag_curl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final Finder fold = find.byWidgetPredicate(
  (Widget w) => w is CustomPaint && w.painter is PageFoldPainter,
);

Future<void> pumpCurl(WidgetTester tester) => tester.pumpWidget(
  const MaterialApp(
    home: Scaffold(body: PageDragCurl(paperColor: Color(0xFFFFFFFF))),
  ),
);

void main() {
  testWidgets('a horizontal drag from mid-screen folds and settles', (
    WidgetTester tester,
  ) async {
    await pumpCurl(tester);
    expect(fold, findsNothing);
    final TestGesture g = await tester.startGesture(const Offset(400, 300));
    await g.moveBy(const Offset(-200, 20));
    await tester.pump();
    expect(fold, findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    expect(fold, findsNothing);
  });

  testWidgets('vertical drags never fold', (WidgetTester tester) async {
    await pumpCurl(tester);
    final TestGesture g = await tester.startGesture(const Offset(400, 300));
    await g.moveBy(const Offset(10, 200));
    await tester.pump();
    expect(fold, findsNothing);
    await g.up();
  });

  testWidgets('pulling back past the grab point closes the fold', (
    WidgetTester tester,
  ) async {
    await pumpCurl(tester);
    final TestGesture g = await tester.startGesture(const Offset(400, 300));
    await g.moveBy(const Offset(-200, 0));
    await tester.pump();
    expect(fold, findsOneWidget);
    await g.moveBy(const Offset(300, 0));
    await tester.pump();
    final CustomPaint paint = tester.widget(fold);
    final PageFoldPainter p = paint.painter! as PageFoldPainter;
    expect(p.finger, p.origin);
    await g.up();
  });

  testWidgets('the fold line never tilts more than a few degrees', (
    WidgetTester tester,
  ) async {
    await pumpCurl(tester);
    final TestGesture g = await tester.startGesture(const Offset(400, 300));
    await g.moveBy(const Offset(-100, -10));
    await g.moveBy(const Offset(0, -250));
    await tester.pump();
    final CustomPaint paint = tester.widget(fold);
    final PageFoldPainter p = paint.painter! as PageFoldPainter;
    expect((p.finger.dy - p.origin.dy).abs(), lessThanOrEqualTo(12.01));
    await g.up();
  });
}

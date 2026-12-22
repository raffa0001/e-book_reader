import 'package:ebooks/features/reader/edge_pull_page_turn.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Matches only the edge-curl painter, not framework-internal CustomPaints.
final Finder curl = find.byWidgetPredicate(
  (Widget w) =>
      w is CustomPaint &&
      w.painter.runtimeType.toString() == '_PageCurlPainter',
);

void main() {
  testWidgets('a pull shows the edge curl and releasing clears it', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              EdgePullZone(side: EdgeSide.right),
            ],
          ),
        ),
      ),
    );

    // No curl before touching.
    expect(curl, findsNothing);

    // Drag inside the edge strip: the curl appears and follows the finger.
    final TestGesture gesture = await tester.startGesture(
      tester
          .getRect(
            find.descendant(
              of: find.byType(EdgePullZone),
              matching: find.byType(Listener),
            ),
          )
          .center,
    );
    await gesture.moveBy(const Offset(-300, 0));
    await tester.pump();
    expect(curl, findsOneWidget);

    // Releasing clears the curl; the widget never turns pages itself.
    await gesture.up();
    await tester.pump();
    expect(curl, findsNothing);
  });

  testWidgets('taps and moves outside the strip never show the curl', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              EdgePullZone(side: EdgeSide.right),
            ],
          ),
        ),
      ),
    );

    final TestGesture gesture = await tester.startGesture(
      const Offset(200, 300),
    );
    await gesture.moveBy(const Offset(-300, 0));
    await tester.pump();
    expect(curl, findsNothing);
    await gesture.up();
  });
}

import 'package:ebooks/features/reader/edge_pull_page_turn.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a pull past the threshold turns the page once', (
    WidgetTester tester,
  ) async {
    int turns = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              EdgePullZone(side: EdgeSide.right, onTurn: () => turns++),
            ],
          ),
        ),
      ),
    );

    // The strip sits at the right edge; dragging left peels the page in.
    await tester.drag(
      find.descendant(
        of: find.byType(EdgePullZone),
        matching: find.byType(GestureDetector),
      ),
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(turns, 1);
  });

  testWidgets('a short pull springs back without turning', (
    WidgetTester tester,
  ) async {
    int turns = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              EdgePullZone(side: EdgeSide.right, onTurn: () => turns++),
            ],
          ),
        ),
      ),
    );

    await tester.drag(
      find.descendant(
        of: find.byType(EdgePullZone),
        matching: find.byType(GestureDetector),
      ),
      const Offset(-80, 0),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(turns, 0);
  });
}

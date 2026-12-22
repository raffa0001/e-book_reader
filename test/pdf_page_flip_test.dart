import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ebooks/features/reader/pdf_page_flip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// A valid 1x1 transparent PNG. The tests assert geometry and completion,
// never decoded pixels, so the image content itself is irrelevant.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// Recovers the rotationY angle of a [Matrix4]: rotationY stores cos at
/// storage[0] and sin at storage[8] (column-major), so atan2 inverts it.
double _turnAngle(Matrix4 matrix) =>
    math.atan2(matrix.storage[8], matrix.storage[0]);

void main() {
  testWidgets(
    'forward turn hinges on the left edge, sweeps out and finishes once',
    (WidgetTester tester) async {
      int finished = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: PdfPageFlip(
            image: MemoryImage(_png),
            forwardTurn: true,
            onFinished: () => finished++,
          ),
        ),
      );

      // Start of the turn: flat over the left (spine) hinge, fully visible.
      Transform transform = tester.widget<Transform>(
        find.byType(Transform),
      );
      expect(transform.alignment, Alignment.centerLeft);
      expect(_turnAngle(transform.transform), closeTo(0.0, 0.0001));
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1.0);

      // Mid-turn: rotating up around the hinge, i.e. a positive angle.
      await tester.pump(const Duration(milliseconds: 150));
      transform = tester.widget<Transform>(find.byType(Transform));
      expect(_turnAngle(transform.transform), greaterThan(0.0));
      expect(_turnAngle(transform.transform), lessThan(math.pi / 2));

      // End of the turn: edge-on at the hinge, faded out, callback fired once.
      await tester.pumpAndSettle();
      transform = tester.widget<Transform>(find.byType(Transform));
      expect(_turnAngle(transform.transform), closeTo(math.pi / 2, 0.0001));
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.0);
      expect(finished, 1);
    },
  );

  testWidgets(
    'backward turn hinges on the right edge, unfolds in and finishes once',
    (WidgetTester tester) async {
      int finished = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: PdfPageFlip(
            image: MemoryImage(_png),
            forwardTurn: false,
            onFinished: () => finished++,
          ),
        ),
      );

      // Start of the turn: edge-on at the right hinge, faded out.
      Transform transform = tester.widget<Transform>(
        find.byType(Transform),
      );
      expect(transform.alignment, Alignment.centerRight);
      expect(_turnAngle(transform.transform), closeTo(-math.pi / 2, 0.0001));
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.0);

      // Mid-turn: unfolding through negative angles toward flat.
      await tester.pump(const Duration(milliseconds: 150));
      transform = tester.widget<Transform>(find.byType(Transform));
      expect(_turnAngle(transform.transform), greaterThan(-math.pi / 2));
      expect(_turnAngle(transform.transform), lessThan(0.0));

      // End of the turn: flat and fully visible, callback fired once.
      await tester.pumpAndSettle();
      transform = tester.widget<Transform>(find.byType(Transform));
      expect(_turnAngle(transform.transform), closeTo(0.0, 0.0001));
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1.0);
      expect(finished, 1);
    },
  );
}

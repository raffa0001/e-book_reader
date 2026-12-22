import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Shows [child] in a compact card beside [anchor] (a global position): below
/// it in the top half of the screen, above it otherwise. The page stays
/// visible around the card, and a tap outside closes it.
Future<void> showWordBubble(
  BuildContext context, {
  required Offset anchor,
  required Widget child,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.transparent,
    useSafeArea: false,
    builder: (BuildContext context) {
      final MediaQueryData media = MediaQuery.of(context);
      final Size screen = media.size;
      // Clearance so the card does not cover the selected line.
      const double gap = 44;
      const double edge = 16;
      const double maxHeight = 320;
      final double width = math.min(440, screen.width - edge * 2);
      final bool below = anchor.dy < screen.height / 2;
      final double room = below
          ? screen.height - anchor.dy - gap - media.padding.bottom - edge
          : anchor.dy - gap - media.padding.top - edge;
      return Stack(
        children: <Widget>[
          Positioned(
            left: (anchor.dx - width / 2).clamp(
              edge,
              screen.width - width - edge,
            ),
            width: width,
            top: below ? anchor.dy + gap : null,
            bottom: below ? null : screen.height - anchor.dy + gap,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.max(120, math.min(maxHeight, room)),
              ),
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  removeBottom: true,
                  child: child,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

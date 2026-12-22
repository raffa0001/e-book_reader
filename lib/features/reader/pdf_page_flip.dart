import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Full-screen 3D page-turn overlay for the paginated PDF layout.
///
/// The turning page rotates around the book's spine edge with a perspective
/// projection, like a physical page flipping over:
///
/// * A forward turn ([forwardTurn] true) shows the *outgoing* page and sweeps
///   it from right to left around its left edge (0° to 90°).
/// * A backward turn shows the *incoming* page and unfolds it from left to
///   right around its right edge (-90° to 0°).
///
/// The widget is inert for gestures ([IgnorePointer]) and calls [onFinished]
/// exactly once when the animation completes, so the caller can swap the
/// underneath viewer to the matching page and drop the overlay.
///
/// Expects bounded constraints (e.g. inside a [Stack] with
/// [Positioned.fill]); the perspective strength is derived from the measured
/// width so the far edge never crosses the projection plane.
class PdfPageFlip extends StatefulWidget {
  /// Creates a page-turn overlay for the given rendered page.
  const PdfPageFlip({
    super.key,
    required this.image,
    required this.forwardTurn,
    required this.onFinished,
    this.background,
    this.duration = const Duration(milliseconds: 300),
    this.curve = Curves.easeInOutCubic,
  });

  /// The rendered page image that rotates during the turn.
  final ImageProvider image;

  /// True flips right-to-left (next page); false unfolds left-to-right
  /// (previous page).
  final bool forwardTurn;

  /// Called exactly once when the turn animation finishes.
  final VoidCallback onFinished;

  /// Color painted behind the page image; defaults to white. Should match the
  /// reader's page background so the overlay blends with the viewer.
  final Color? background;

  /// Length of the turn; the reader keeps this within 250-350 ms.
  final Duration duration;

  /// Timing of the turn; defaults to [Curves.easeInOutCubic].
  final Curve curve;

  @override
  State<PdfPageFlip> createState() => _PdfPageFlipState();
}

class _PdfPageFlipState extends State<PdfPageFlip>
    with SingleTickerProviderStateMixin {
  /// Rotation reached at the end of a turn: a quarter turn around the spine.
  static const double _maxAngle = math.pi / 2;

  late final AnimationController _animation;
  late final CurvedAnimation _curved;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      duration: widget.duration,
      vsync: this,
    )..addListener(_onTick);
    _curved = CurvedAnimation(parent: _animation, curve: widget.curve);
    _animation.forward();
  }

  void _onTick() {
    if (!_finished && _animation.status == AnimationStatus.completed) {
      _finished = true;
      widget.onFinished();
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Perspective entry for the projection row: w = 1 + p * z. Scaling it
        // with the page width keeps w >= 0.65 even at 90°, so the far edge
        // never blows up or inverts through the projection plane.
        final double width = constraints.maxWidth;
        final double perspective = width > 0 ? 0.35 / width : 0.001;
        return IgnorePointer(
          child: AnimatedBuilder(
            animation: _curved,
            builder: (BuildContext context, Widget? child) {
              final double t = _curved.value;
              // Forward: 0 -> +90° around the left (spine) edge, right edge
              // lifting toward the viewer. Backward: -90° -> 0 around the
              // right edge, left edge sweeping in from the viewer's left.
              final double angle = widget.forwardTurn
                  ? t * _maxAngle
                  : (t - 1.0) * _maxAngle;
              // Fade out as the page approaches edge-on so the thin sliver
              // never pops out of existence.
              final double ratio = (angle / _maxAngle).abs();
              final double fade = 1.0 - ratio * ratio * ratio;
              return Transform(
                alignment: widget.forwardTurn
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, perspective)
                  ..rotateY(angle),
                child: Opacity(opacity: fade, child: child),
              );
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.background ?? Colors.white,
              ),
              child: Image(image: widget.image, fit: BoxFit.contain),
            ),
          ),
        );
      },
    );
  }
}

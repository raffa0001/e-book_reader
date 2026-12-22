import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// A decorative page-turn curtain for the EPUB reader.
///
/// The EPUB content is a native WebView: swipes pan it instantly and
/// Flutter cannot warp its pixels, so every page change gets a short
/// translucent page-like band sweeping across the screen in the turn
/// direction. Purely visual — it never intercepts touches
/// ([IgnorePointer]) and never turns pages itself.
class TurnCurtain extends StatefulWidget {
  const TurnCurtain({
    super.key,
    required this.trigger,
    required this.forward,
  });

  /// Increment to play one turn; direction from [forward].
  final int trigger;

  /// True sweeps left-to-right (next page), false right-to-left.
  final bool forward;

  @override
  State<TurnCurtain> createState() => _TurnCurtainState();
}

class _TurnCurtainState extends State<TurnCurtain>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  int _lastTrigger = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _lastTrigger = widget.trigger;
  }

  @override
  void didUpdateWidget(TurnCurtain old) {
    super.didUpdateWidget(old);
    if (widget.trigger != _lastTrigger) {
      _lastTrigger = widget.trigger;
      _controller
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) {
          final double t = _controller.value;
          if (t <= 0 || t >= 1) {
            return const SizedBox.shrink();
          }
          return CustomPaint(
            painter: _CurtainPainter(progress: t, forward: widget.forward),
          );
        },
      ),
    );
  }
}

/// Sweeps a soft page-like band across the screen; the band's leading edge
/// carries a shadow so it reads as paper passing over the page.
class _CurtainPainter extends CustomPainter {
  const _CurtainPainter({required this.progress, required this.forward});

  final double progress;
  final bool forward;

  /// Band width as a share of the screen width.
  static const double _band = 0.34;

  @override
  void paint(Canvas canvas, Size size) {
    // Ease so the band leaves quickly and settles out of sight.
    final double eased = Curves.easeInCubic.transform(progress);
    final double start = forward ? -_band : 1.0;
    final double end = forward ? 1.0 : -_band;
    final double left = size.width * (start + (end - start) * eased);
    final Rect band = Rect.fromLTWH(left, 0, size.width * _band, size.height);

    canvas.drawRect(
      band,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(left, 0),
          Offset(left + size.width * _band, 0),
          <Color>[
            const Color(0x00F4ECD8),
            const Color(0x66F4ECD8),
            const Color(0x99FFFCF2),
            const Color(0x66F4ECD8),
          ],
        ),
    );
    // Shadow on the leading edge.
    final double shadow = size.width * 0.05;
    final Rect shadowRect = forward
        ? Rect.fromLTWH(left - shadow, 0, shadow, size.height)
        : Rect.fromLTWH(left + size.width * _band, 0, shadow, size.height);
    canvas.drawRect(
      shadowRect,
      Paint()
        ..shader = ui.Gradient.linear(
          forward
              ? Offset(left, 0)
              : Offset(left + size.width * _band, 0),
          forward
              ? Offset(left - shadow, 0)
              : Offset(left + size.width * _band + shadow, 0),
          const <Color>[Color(0x00000000), Color(0x33000000)],
        ),
    );
  }

  @override
  bool shouldRepaint(_CurtainPainter old) =>
      old.progress != progress || old.forward != forward;
}

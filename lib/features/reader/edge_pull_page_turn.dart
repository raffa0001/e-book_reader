import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Which screen edge a [EdgePullZone] lives on and the page curl appears at.
enum EdgeSide { left, right }

/// 2D "pull the page" visual for the EPUB reader.
///
/// The EPUB content is a native WebView that pages with its own swipe
/// handling; this widget deliberately takes **no** part in turning the page.
/// It tracks the finger with raw pointer events (no gesture arena, no turn
/// action) and mirrors the pull with a page-like curl and shadow band hugging
/// the screen edge, so reading text stays visible while the gesture reads as
/// pulling the page. Releasing simply lets the curl go as the native turn
/// completes.
///
/// Place one [EdgePullZone] per side inside a [Stack] above the reader.
class EdgePullZone extends StatefulWidget {
  const EdgePullZone({
    super.key,
    required this.side,
    this.stripWidth = 40,
  });

  /// Which screen edge the zone lives on and the page curl appears at.
  final EdgeSide side;

  /// Width of the pointer-tracking strip in logical pixels.
  final double stripWidth;

  @override
  State<EdgePullZone> createState() => _EdgePullZoneState();
}

class _EdgePullZoneState extends State<EdgePullZone> {
  /// 0 = finger at the edge, 1 = pull at full visual extent.
  double _pull = 0.0;
  bool _tracking = false;
  double _startDx = 0.0;

  void _onPointerDown(PointerDownEvent event) {
    _tracking = true;
    _startDx = event.position.dx;
    setState(() {});
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_tracking) {
      return;
    }
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final double delta = widget.side == EdgeSide.right
        ? _startDx - event.position.dx
        : event.position.dx - _startDx;
    setState(() {
      _pull = (delta / (screenWidth * 0.5)).clamp(0.0, 1.0);
    });
  }

  void _endTracking(PointerEvent event) {
    _tracking = false;
    if (_pull != 0.0) {
      setState(() => _pull = 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        if (_pull > 0.02)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _PageCurlPainter(
                  side: widget.side,
                  pull: _pull,
                ),
              ),
            ),
          ),
        Positioned(
          top: 0,
          bottom: 0,
          width: widget.stripWidth,
          left: widget.side == EdgeSide.left ? 0 : null,
          right: widget.side == EdgeSide.right ? 0 : null,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _endTracking,
            onPointerCancel: _endTracking,
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

/// Edge-hugging page curl: a shadow band, a bright page-edge line and a
/// triangular corner curl, all sized by [pull]. Never covers reading text
/// beyond the outer ~16% of the width.
class _PageCurlPainter extends CustomPainter {
  const _PageCurlPainter({required this.side, required this.pull});

  final EdgeSide side;

  /// 0..1 visual extent of the pull.
  final double pull;

  static const double _maxBand = 0.16;

  @override
  void paint(Canvas canvas, Size size) {
    final double band = size.width * _maxBand * pull;
    final double edgeX = side == EdgeSide.right ? size.width : 0.0;
    final double innerX = side == EdgeSide.right ? edgeX - band : band;
    final Rect rect = side == EdgeSide.right
        ? Rect.fromLTWH(innerX, 0, band, size.height)
        : Rect.fromLTWH(0, 0, band, size.height);

    // Shadow of the lifted page falling inward.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(edgeX, 0),
          Offset(innerX, 0),
          const <Color>[Color(0x4D000000), Color(0x00000000)],
        ),
    );
    // The lifted page edge: a bright line just inside the shadow.
    final double line = size.width * 0.004;
    canvas.drawRect(
      side == EdgeSide.right
          ? Rect.fromLTWH(innerX - line, 0, line, size.height)
          : Rect.fromLTWH(innerX, 0, line, size.height),
      Paint()..color = const Color(0xCCFFFDF7),
    );
    // Corner curl growing with the pull.
    final double reach = size.height * 0.10 * pull;
    final Path curl = Path()
      ..moveTo(edgeX, 0)
      ..lineTo(edgeX + (side == EdgeSide.right ? -reach : reach), 0)
      ..lineTo(edgeX, reach)
      ..close();
    canvas.drawPath(
      curl,
      Paint()
        ..color = const Color(0xFFE4D9C0)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_PageCurlPainter old) =>
      old.pull != pull || old.side != side;
}

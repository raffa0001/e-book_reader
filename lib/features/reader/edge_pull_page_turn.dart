import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Which screen edge a [EdgePullZone] lives on and the page peels from.
enum EdgeSide { left, right }

/// 2D "pull the page" turn zones for the EPUB reader.
///
/// The EPUB content is a native WebView whose pixels Flutter cannot warp, so
/// the peel is decorative: a page-like panel with a trailing shadow and a
/// growing corner curl sweeps in from the screen edge while the finger drags,
/// then settles into a full sweep (calling [onTurn], which turns the page for
/// real) or springs back. Only the narrow edge strips capture gestures, so
/// taps, selection and links inside the page keep working.
///
/// Place one [EdgePullZone] per side inside a [Stack] above the reader.
class EdgePullZone extends StatefulWidget {
  const EdgePullZone({
    super.key,
    required this.side,
    required this.onTurn,
    this.width = 56,
  });

  /// Which screen edge the zone lives on and the page peels from.
  final EdgeSide side;

  /// Called when a pull settles into a completed turn (release past the
  /// threshold); the reader performs the actual page turn here.
  final VoidCallback onTurn;

  /// Width of the gesture strip in logical pixels.
  final double width;

  @override
  State<EdgePullZone> createState() => _EdgePullZoneState();
}

class _EdgePullZoneState extends State<EdgePullZone>
    with SingleTickerProviderStateMixin {
  /// Fraction of the sweep reached by release: at or above this the turn
  /// commits.
  static const double _commitThreshold = 0.35;

  /// Share of the screen width the peeled page covers at progress 1.
  static const double _maxSweep = 0.9;

  late final AnimationController _settle;
  double _drag = 0.0;
  bool _settling = false;
  bool _committed = false;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(
      duration: const Duration(milliseconds: 220),
      vsync: this,
      value: 0,
    )..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  /// 0 = flush to the edge, 1 = page fully swept across the screen.
  double get _progress {
    if (_committed) {
      return 1.0;
    }
    final double settling = _settle.value;
    return (_drag + settling * (1 - _drag)).clamp(0.0, 1.0);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_settling) {
      return;
    }
    final double delta = widget.side == EdgeSide.right
        ? -details.primaryDelta!
        : details.primaryDelta!;
    final double screenWidth = MediaQuery.sizeOf(context).width;
    setState(() {
      _drag = (_drag + delta / (screenWidth * 0.6)).clamp(0.0, 1.0);
    });
  }

  Future<void> _onDragEnd(DragEndDetails details) async {
    if (_settling) {
      return;
    }
    setState(() => _settling = true);
    final bool commit = _drag >= _commitThreshold;
    if (commit) {
      _committed = true;
      await _settle.forward().orCancel;
      widget.onTurn();
    } else {
      await _settle.reverse().orCancel;
    }
    if (mounted) {
      setState(() {
        _settling = false;
        _committed = false;
        _drag = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final double progress = _progress;
    return Stack(
      children: <Widget>[
        if (progress > 0.01)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _PeelPainter(
                  side: widget.side,
                  sweep: progress * _maxSweep,
                ),
              ),
            ),
          ),
        Positioned(
          top: 0,
          bottom: 0,
          width: widget.width,
          left: widget.side == EdgeSide.left ? 0 : null,
          right: widget.side == EdgeSide.right ? 0 : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: (DragEndDetails details) =>
                unawaited(_onDragEnd(details)),
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

/// Draws the peeled page: panel from the edge to [sweep] of the width, soft
/// shadow on the leading edge, triangular curl at the leading top corner.
class _PeelPainter extends CustomPainter {
  const _PeelPainter({required this.side, required this.sweep});

  final EdgeSide side;

  /// Share of the width the panel covers (0..1).
  final double sweep;

  @override
  void paint(Canvas canvas, Size size) {
    final double width = size.width * sweep;
    final Rect panel = side == EdgeSide.right
        ? Rect.fromLTWH(size.width - width, 0, width, size.height)
        : Rect.fromLTWH(0, 0, width, size.height);
    canvas.drawRect(
      panel,
      Paint()
        ..shader = ui.Gradient.linear(
          side == EdgeSide.right ? Offset(panel.right, 0) : Offset(panel.left, 0),
          side == EdgeSide.right
              ? Offset(panel.left, 0)
              : Offset(panel.right, 0),
          const <Color>[Color(0xFFFFFDF7), Color(0xFFF4ECD8)],
        ),
    );
    // Soft shadow falling on the revealed page past the leading edge.
    final double band = size.width * 0.06;
    final Rect shadowRect = side == EdgeSide.right
        ? Rect.fromLTWH(panel.left - band, 0, band, size.height)
        : Rect.fromLTWH(panel.right, 0, band, size.height);
    canvas.drawRect(
      shadowRect,
      Paint()
        ..shader = ui.Gradient.linear(
          side == EdgeSide.right
              ? Offset(panel.left, 0)
              : Offset(panel.right, 0),
          side == EdgeSide.right
              ? Offset(panel.left - band, 0)
              : Offset(panel.right + band, 0),
          const <Color>[Color(0x55000000), Color(0x00000000)],
        ),
    );
    // Growing corner curl at the leading top corner.
    final double reach = size.height * 0.12 * sweep;
    final double edgeX = side == EdgeSide.right ? panel.left : panel.right;
    final Path curl = Path()
      ..moveTo(edgeX, 0)
      ..lineTo(edgeX + (side == EdgeSide.right ? reach : -reach), 0)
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
  bool shouldRepaint(_PeelPainter old) =>
      old.sweep != sweep || old.side != side;
}

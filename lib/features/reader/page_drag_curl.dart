import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Full-screen "grab the page" visual for the EPUB reader.
///
/// The EPUB content is a native WebView that pages with its own swipe
/// handling, so this widget takes **no** part in turning the page. It watches
/// raw pointer events (never entering the gesture arena) from anywhere on the
/// screen and paints a paper fold that follows the finger: the page is
/// folded along the perpendicular bisector of the grab point and the finger,
/// so the lifted back of the page ends exactly under the finger, whichever
/// direction or place the drag starts from.
///
/// On release the fold finishes sweeping away (or settles back when the drag
/// was short), then [onSettled] reports the end so callers can suppress other
/// decorative turn effects.
class PageDragCurl extends StatefulWidget {
  const PageDragCurl({
    super.key,
    required this.paperColor,
    this.enabled = true,
    this.onActiveChanged,
  });

  /// Color of the page's back; should match the reader's page background.
  final Color paperColor;

  /// When false the overlay ignores all pointers (e.g. scroll layout).
  final bool enabled;

  /// Reports true when a fold starts and false once its release finished.
  final ValueChanged<bool>? onActiveChanged;

  @override
  State<PageDragCurl> createState() => _PageDragCurlState();
}

class _PageDragCurlState extends State<PageDragCurl>
    with SingleTickerProviderStateMixin {
  static const double _startSlop = 40;
  static const Duration _longPress = Duration(milliseconds: 350);

  late final AnimationController _release;
  int? _pointer;
  Offset _origin = Offset.zero;
  Offset _finger = Offset.zero;
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;
  Duration _downAt = Duration.zero;
  bool _active = false;
  double _dir = 1;
  bool _rejected = false;
  bool _releasing = false;

  @override
  void initState() {
    super.initState();
    _release =
        AnimationController(
            duration: const Duration(milliseconds: 240),
            vsync: this,
          )
          ..addListener(
            () => setState(() {
              _finger = Offset.lerp(
                _from,
                _to,
                Curves.easeOutCubic.transform(_release.value),
              )!;
            }),
          )
          ..addStatusListener((AnimationStatus status) {
            if (status == AnimationStatus.completed) {
              setState(() {
                _active = false;
                _releasing = false;
              });
              widget.onActiveChanged?.call(false);
            }
          });
  }

  @override
  void dispose() {
    _release.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (!widget.enabled) {
      return;
    }
    if (_pointer != null) {
      // A second finger means pinch/selection handles: abandon the fold.
      _rejected = true;
      if (_active && !_releasing) {
        setState(() => _active = false);
        widget.onActiveChanged?.call(false);
      }
      return;
    }
    if (_releasing) {
      _release.stop();
      _releasing = false;
      _active = false;
    }
    _pointer = e.pointer;
    _origin = e.localPosition;
    _finger = e.localPosition;
    _downAt = e.timeStamp;
    _active = false;
    _rejected = false;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _rejected || !widget.enabled) {
      return;
    }
    final Offset d = e.localPosition - _origin;
    if (!_active) {
      if (d.distance < _startSlop) {
        return;
      }
      // Vertical scrolls, and drags that begin as a long-press (text
      // selection), are not page pulls.
      if (d.dx.abs() < d.dy.abs() * 1.5 || e.timeStamp - _downAt > _longPress) {
        _rejected = true;
        return;
      }
      _active = true;
      _dir = d.dx < 0 ? -1 : 1;
      widget.onActiveChanged?.call(true);
    }
    setState(() => _finger = _constrain(e.localPosition));
  }

  /// Keeps the fold a plain horizontal page turn: it only follows the finger
  /// in the direction the drag started in (pulling back past the grab point
  /// closes the fold instead of flipping it over), and the fold line can
  /// tilt only a few degrees however far the finger strays up or down.
  Offset _constrain(Offset p) {
    final double dx = _dir * math.max(0, _dir * (p.dx - _origin.dx));
    final double limit = dx.abs() * 0.12;
    final double dy = (p.dy - _origin.dy).clamp(-limit, limit);
    return _origin + Offset(dx, dy);
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) {
      return;
    }
    _pointer = null;
    if (!_active || _rejected) {
      return;
    }
    final double width = context.size?.width ?? 1;
    final Offset d = _finger - _origin;
    final bool commit = e is PointerUpEvent && d.dx.abs() >= width * 0.25;
    _from = _finger;
    // Finishing sweeps the grab point off the far side; otherwise it settles
    // back to where it was grabbed.
    _to = commit
        ? Offset(d.dx < 0 ? -width * 0.1 : width * 1.1, _finger.dy)
        : _origin;
    _releasing = true;
    _release
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: IgnorePointer(
        child: _active
            ? CustomPaint(
                size: Size.infinite,
                painter: PageFoldPainter(
                  origin: _origin,
                  finger: _finger,
                  paper: widget.paperColor,
                ),
              )
            : const SizedBox.expand(),
      ),
    );
  }
}

/// The part of the screen the folded page leaves exposed on the finger's
/// side: where the current page stays visible while [origin] is dragged to
/// [finger]. The grab side shows whatever lies beneath the page.
Path pageVisiblePath(Size size, Offset origin, Offset finger) {
  final Offset move = finger - origin;
  final double dist = move.distance;
  if (dist < 1) {
    return Path()..addRect(Offset.zero & size);
  }
  final Offset n = move / dist;
  final Offset mid = (origin + finger) / 2;
  final List<Offset> rect = <Offset>[
    Offset.zero,
    Offset(size.width, 0),
    Offset(size.width, size.height),
    Offset(0, size.height),
  ];
  final List<Offset> kept = PageFoldPainter._clip(
    rect,
    (Offset p) => (p - mid).dx * n.dx + (p - mid).dy * n.dy,
    keepPositive: true,
  );
  return Path()..addPolygon(kept, true);
}

/// Cream paper for the back of a lifted page. Dark pages get a dimmed cream
/// so the turn still reads as paper without flashing bright.
Color pageBackFor(Color pageBackground) =>
    pageBackground.computeLuminance() < 0.25
    ? const Color(0xFFBDB49F)
    // Slightly shaded, so the lifted page stands off the one beneath.
    : Color.lerp(pageBackground, const Color(0xFF8A7A55), 0.14)!;

/// Paints the lifted back of a page folded so [origin] lands on [finger].
class PageFoldPainter extends CustomPainter {
  const PageFoldPainter({
    required this.origin,
    required this.finger,
    required this.paper,
  });

  final Offset origin;
  final Offset finger;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset move = finger - origin;
    final double dist = move.distance;
    if (dist < 1) {
      return;
    }
    final Offset n = move / dist; // from grab point toward the finger
    final Offset mid = (origin + finger) / 2;
    // Signed distance from the fold line; positive on the finger's side.
    double side(Offset p) => (p - mid).dx * n.dx + (p - mid).dy * n.dy;
    Offset reflect(Offset p) => p - n * (2 * side(p));

    // Screen corners on the grab side (side <= 0), clipped at the fold line,
    // reflected: that is the lifted page back lying on the finger side.
    final List<Offset> rect = <Offset>[
      Offset.zero,
      Offset(size.width, 0),
      Offset(size.width, size.height),
      Offset(0, size.height),
    ];
    final List<Offset> grabSide = _clip(rect, side, keepPositive: false);
    if (grabSide.length < 3) {
      return;
    }
    final Path back = Path()..addPolygon(grabSide.map(reflect).toList(), true);

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Soft shadow the lifted page throws onto the page below.
    canvas.drawPath(
      back.shift(n * 6),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(back, Paint()..color = paper.withValues(alpha: 0.97));
    // Cylinder shading: dark at the fold line, fading toward the free edge.
    final double reach = math.max(40, dist * 0.5);
    canvas.save();
    canvas.clipPath(back);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(mid, mid + n * reach, const <Color>[
          Color(0x55000000),
          Color(0x00000000),
        ]),
    );
    canvas.restore();
    // Shade on the exposed page beside the fold.
    final Path exposed = Path()..addPolygon(grabSide, true);
    canvas.save();
    canvas.clipPath(exposed);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          mid,
          mid - n * (dist * 0.2).clamp(24.0, size.width * 0.08),
          const <Color>[Color(0x40000000), Color(0x00000000)],
        ),
    );
    canvas.restore();
    canvas.restore();
  }

  /// Sutherland–Hodgman clip of [poly] against the fold half-plane.
  static List<Offset> _clip(
    List<Offset> poly,
    double Function(Offset) side, {
    required bool keepPositive,
  }) {
    bool inside(double s) => keepPositive ? s >= 0 : s <= 0;
    final List<Offset> out = <Offset>[];
    for (int i = 0; i < poly.length; i++) {
      final Offset a = poly[i];
      final Offset b = poly[(i + 1) % poly.length];
      final double sa = side(a);
      final double sb = side(b);
      if (inside(sa)) {
        out.add(a);
      }
      if (inside(sa) != inside(sb)) {
        final double t = sa / (sa - sb);
        out.add(Offset.lerp(a, b, t)!);
      }
    }
    return out;
  }

  @override
  bool shouldRepaint(PageFoldPainter old) =>
      old.origin != origin || old.finger != finger || old.paper != paper;
}

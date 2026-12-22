import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../page_drag_curl.dart';

/// Drives [CurlPager] turns from outside (buttons, narration).
class CurlPagerController {
  _CurlPagerState? _state;

  /// Plays a full page turn; ignored when that direction has no page.
  void turn({required bool forward}) => _state?._autoTurn(forward);
}

/// A pager whose pages are real widgets, so a fold can show the actual
/// next (or previous) page underneath the page being lifted.
///
/// Drag horizontally anywhere to peel the page along a near-vertical fold
/// that follows the finger; tap the outer thirds to turn.
class CurlPager extends StatefulWidget {
  const CurlPager({
    super.key,
    required this.current,
    required this.next,
    required this.previous,
    required this.paper,
    required this.onTurned,
    this.onTapCenter,
    this.controller,
  });

  final Widget current;

  /// Page revealed by a forward turn, or null at the end of the book.
  final Widget? next;

  /// Page revealed by a backward turn, or null at the start.
  final Widget? previous;

  /// Colour of the page's back.
  final Color paper;

  /// Called when a turn completes, in the same frame the pager swaps pages.
  final ValueChanged<bool> onTurned;

  final VoidCallback? onTapCenter;
  final CurlPagerController? controller;

  @override
  State<CurlPager> createState() => _CurlPagerState();
}

class _CurlPagerState extends State<CurlPager>
    with SingleTickerProviderStateMixin {
  static const double _slop = 30;
  static const double _tilt = 0.12;

  late final AnimationController _anim;
  final VelocityTracker _velocity = VelocityTracker.withKind(
    PointerDeviceKind.touch,
  );
  int? _pointer;
  Offset _origin = Offset.zero;
  Offset _finger = Offset.zero;
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;
  Duration _downAt = Duration.zero;
  double _dir = 1; // +1 drags right (back), -1 drags left (forward)
  bool _active = false;
  bool _rejected = false;
  bool _animating = false;
  bool _commit = false;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _anim =
        AnimationController(
            duration: const Duration(milliseconds: 280),
            vsync: this,
          )
          ..addListener(() {
            setState(() {
              _finger = Offset.lerp(
                _from,
                _to,
                Curves.easeOutQuad.transform(_anim.value),
              )!;
            });
          })
          ..addStatusListener((AnimationStatus status) {
            if (status == AnimationStatus.completed) {
              _finish();
            }
          });
  }

  /// Ends the running release animation now, turning the page if it was
  /// committed. Lets the next swipe or tap start without waiting.
  void _finish() {
    if (!_animating) {
      return;
    }
    _anim.stop();
    final bool commit = _commit;
    final bool forward = _dir < 0;
    setState(() {
      _active = false;
      _animating = false;
      _commit = false;
    });
    if (commit) {
      widget.onTurned(forward);
    }
  }

  @override
  void didUpdateWidget(CurlPager old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?._state = null;
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    widget.controller?._state = null;
    _anim.dispose();
    super.dispose();
  }

  /// Finger position at which the fold has left the screen entirely: the
  /// fold sits halfway between grab point and finger, so the finger must
  /// travel past the opposite edge by the distance already between them.
  Offset _farFinger(double y) => Offset(
    _dir < 0
        ? -_origin.dx - _size.width * 0.2
        : 2 * _size.width - _origin.dx + _size.width * 0.2,
    y,
  );

  Widget? _target(double dir) => dir < 0 ? widget.next : widget.previous;

  void _autoTurn(bool forward) {
    _finish();
    if (_active || _target(forward ? -1 : 1) == null) {
      return;
    }
    final double y = _size.height * 0.5;
    _dir = forward ? -1 : 1;
    _origin = Offset(forward ? _size.width - 6 : 6, y);
    _finger = _origin;
    _from = _origin;
    _to = _farFinger(y);
    _startRelease(commit: true);
  }

  void _startRelease({required bool commit}) {
    setState(() {
      _active = true;
      _animating = true;
      _commit = commit;
    });
    final double travel = (_to - _from).distance;
    _anim
      ..duration = Duration(
        milliseconds: (travel / _size.width * 260).round().clamp(180, 480),
      )
      ..reset()
      ..forward();
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null) {
      _rejected = true;
      return;
    }
    _finish();
    _pointer = e.pointer;
    _origin = e.localPosition;
    _finger = e.localPosition;
    _downAt = e.timeStamp;
    _active = false;
    _rejected = false;
    _velocity
      ..addPosition(e.timeStamp, e.localPosition)
      ..getVelocity();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _rejected || _animating) {
      return;
    }
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final Offset d = e.localPosition - _origin;
    if (!_active) {
      if (d.distance < _slop) {
        return;
      }
      if (d.dx.abs() < d.dy.abs() * 1.5 ||
          e.timeStamp - _downAt > const Duration(milliseconds: 500)) {
        _rejected = true;
        return;
      }
      _dir = d.dx < 0 ? -1 : 1;
      if (_target(_dir) == null) {
        _rejected = true; // first / last page
        return;
      }
      _active = true;
    }
    final double dx = _dir * math.max(0, _dir * d.dx);
    final double limit = dx.abs() * _tilt;
    final double dy = d.dy.clamp(-limit, limit);
    setState(() => _finger = _origin + Offset(dx, dy));
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) {
      return;
    }
    _pointer = null;
    if (_animating || _rejected) {
      return;
    }
    if (!_active) {
      if (e is PointerUpEvent &&
          (e.localPosition - _origin).distance < _slop &&
          e.timeStamp - _downAt < const Duration(milliseconds: 300)) {
        _tap(e.localPosition);
      }
      return;
    }
    final double vx = _velocity.getVelocity().pixelsPerSecond.dx;
    final double d = _finger.dx - _origin.dx;
    final bool commit =
        e is PointerUpEvent &&
        (d.abs() >= _size.width * 0.25 ||
            vx * _dir > 1200 && d.abs() > _size.width * 0.12);
    _from = _finger;
    _to = commit ? _farFinger(_finger.dy) : _origin;
    _startRelease(commit: commit);
  }

  void _tap(Offset p) {
    if (p.dx > _size.width * 0.7) {
      _autoTurn(true);
    } else if (p.dx < _size.width * 0.3) {
      _autoTurn(false);
    } else {
      widget.onTapCenter?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _size = constraints.biggest;
        final Widget? under = _active ? _target(_dir) : null;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ?under,
                if (under != null)
                  ClipPath(
                    clipper: _VisibleClipper(_origin, _finger),
                    child: widget.current,
                  )
                else
                  widget.current,
                if (under != null)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: PageFoldPainter(
                        origin: _origin,
                        finger: _finger,
                        paper: widget.paper,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VisibleClipper extends CustomClipper<Path> {
  const _VisibleClipper(this.origin, this.finger);

  final Offset origin;
  final Offset finger;

  @override
  Path getClip(Size size) => pageVisiblePath(size, origin, finger);

  @override
  bool shouldReclip(_VisibleClipper old) =>
      old.origin != origin || old.finger != finger;
}

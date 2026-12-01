import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import 'style.dart';

/// The launch animation, over whatever the app shows first (connecting screen or the shell):
/// a gold ring draws itself round the seal, the name rises in serif as its spacing closes,
/// gold rules open from a diamond, the Latin name follows, and the veil lifts.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({
    super.key,
    required this.child,
    this.ready = true,
    this.intro = const Duration(milliseconds: 2200),
    this.outro = const Duration(milliseconds: 520),
    this.maxHold = const Duration(seconds: 25),
  });
  final Widget child;

  /// The first real screen can be shown (connected, or there is an error to show). Until then the
  /// splash holds after its intro, a gold arc circling the seal, so nothing half-ready flashes.
  final bool ready;
  final Duration intro;
  final Duration outro;
  final Duration maxHold;

  /// True once the splash has lifted (tours wait for it)
  static final ValueNotifier<bool> finished = ValueNotifier(false);

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: widget.intro);
  late final AnimationController _wait = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final AnimationController _out = AnimationController(vsync: this, duration: widget.outro);
  bool _done = false;
  bool _gaveUp = false;
  Timer? _holdLimit;

  @override
  void initState() {
    super.initState();
    _in.forward().whenComplete(_maybeLeave);
    _out.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        _holdLimit?.cancel();
        setState(() => _done = true);
        LaunchSplash.finished.value = true;
      }
    });
    _holdLimit = Timer(widget.intro + widget.maxHold, () {
      if (!mounted || _done) return;
      _gaveUp = true;
      _maybeLeave();
    });
  }

  @override
  void didUpdateWidget(LaunchSplash old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _maybeLeave();
  }

  void _maybeLeave() {
    if (!mounted || _done || _out.isAnimating || !_in.isCompleted) return;
    if (widget.ready || _gaveUp) {
      _wait.stop();
      _out.forward();
    } else if (!_wait.isAnimating) {
      _wait.repeat();
    }
  }

  @override
  void dispose() {
    _holdLimit?.cancel();
    _in.dispose();
    _wait.dispose();
    _out.dispose();
    super.dispose();
  }

  /// 0→1 over [a, b] of the intro, eased
  double _seg(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_in.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? AppColors.goldLight : AppColors.gold;
    final ink = dark ? const Color(0xFFECE5D6) : AppColors.ink;
    final paper = dark ? const Color(0xFF111319) : AppColors.paper;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The first screen is built underneath only once it is the real one
        if (widget.ready || _gaveUp) widget.child else ColoredBox(color: paper),
        AnimatedBuilder(
          animation: Listenable.merge([_in, _wait, _out]),
          builder: (context, _) {
            final ring = _seg(0.00, 0.40, Curves.easeInOutCubic);
            final seal = _seg(0.08, 0.40);
            final name = _seg(0.32, 0.70);
            final rules = _seg(0.56, 0.86, Curves.easeInOutCubic);
            final latin = _seg(0.68, 0.95);
            final veil = 1 - Curves.easeInCubic.transform(_out.value);
            final orbit = _wait.isAnimating ? _wait.value : null;
            return IgnorePointer(
              ignoring: _out.value > 0.3,
              child: Opacity(
                opacity: veil,
                // Its own Material: the splash sits above the first page, outside any Scaffold
                child: Material(
                  color: paper,
                  child: Center(
                    child: Transform.scale(
                      scale: 1 + 0.02 * (1 - veil),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 116,
                            height: 116,
                            child: CustomPaint(
                              painter: _RingPainter(progress: ring, color: gold, orbit: orbit),
                              child: Center(
                                child: Opacity(
                                  opacity: seal,
                                  child: Transform.scale(
                                    scale: 0.9 + 0.1 * seal,
                                    child: Image.asset('assets/logo.png', width: 72, height: 72, filterQuality: FilterQuality.medium),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 26),
                          Opacity(
                            opacity: name,
                            child: Transform.translate(
                              offset: Offset(0, 10 * (1 - name)),
                              child: Text(
                                tr('Synetheon'),
                                style: AppFonts.title.copyWith(fontSize: 34, color: ink, letterSpacing: 6 + 10 * (1 - name)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: 180,
                            height: 12,
                            child: CustomPaint(painter: _RulesPainter(progress: rules, color: gold)),
                          ),
                          const SizedBox(height: 14),
                          Opacity(
                            opacity: latin,
                            child: Text(
                              'SYNETHEON',
                              style: AppFonts.title.copyWith(fontSize: 11.5, letterSpacing: 6 + 2 * (1 - latin), color: gold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// A hairline circle drawn clockwise from the top, with a faint inner ring once it closes.
class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color, this.orbit});
  final double progress;
  final Color color;

  /// While waiting for the app: 0→1, a short bright arc circling the ring
  final double? orbit;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 1;
    final c = size.center(Offset.zero);
    final p = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * progress, false, p);
    if (progress > 0.7) {
      final inner = Paint()
        ..color = color.withValues(alpha: 0.35 * ((progress - 0.7) / 0.3))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6;
      canvas.drawCircle(c, r - 5, inner);
    }
    if (orbit != null) {
      final glow = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2 + 2 * math.pi * orbit!, math.pi / 5, false, glow);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color || old.orbit != orbit;
}

/// Two gold rules opening outward from a small diamond.
class _RulesPainter extends CustomPainter {
  _RulesPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final c = size.center(Offset.zero);
    final line = Paint()
      ..color = color
      ..strokeWidth = 0.8;
    final reach = (size.width / 2 - 12) * progress;
    canvas.drawLine(Offset(c.dx - 10, c.dy), Offset(c.dx - 10 - reach, c.dy), line);
    canvas.drawLine(Offset(c.dx + 10, c.dy), Offset(c.dx + 10 + reach, c.dy), line);
    final d = 4.0 * math.min(1, progress * 2);
    final diamond = Path()
      ..moveTo(c.dx, c.dy - d)
      ..lineTo(c.dx + d, c.dy)
      ..lineTo(c.dx, c.dy + d)
      ..lineTo(c.dx - d, c.dy)
      ..close();
    canvas.drawPath(diamond, Paint()..color = color.withValues(alpha: 0.9));
  }

  @override
  bool shouldRepaint(_RulesPainter old) => old.progress != progress || old.color != color;
}

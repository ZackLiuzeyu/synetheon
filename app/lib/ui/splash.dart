import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import 'style.dart';

/// The launch animation, over whatever the app shows first (connecting screen or the shell):
/// a gold ring draws itself round the seal, the name rises in serif as its spacing closes,
/// gold rules open from a diamond, the Latin name follows, and the veil lifts.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({super.key, required this.child, this.duration = const Duration(milliseconds: 2600)});
  final Widget child;
  final Duration duration;

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// 0→1 over [a, b] of the timeline, eased
  double _seg(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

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
        widget.child,
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final ring = _seg(0.00, 0.34, Curves.easeInOutCubic);
            final seal = _seg(0.06, 0.34);
            final name = _seg(0.26, 0.58);
            final rules = _seg(0.46, 0.72, Curves.easeInOutCubic);
            final latin = _seg(0.56, 0.78);
            final veil = 1 - _seg(0.84, 1.0, Curves.easeInCubic);
            return IgnorePointer(
              ignoring: _c.value > 0.84,
              child: Opacity(
                opacity: veil,
                // Its own Material: the splash sits above the first page, outside any Scaffold
                child: Material(
                  color: paper,
                  child: Center(
                    child: Transform.scale(
                      scale: 1 + 0.015 * (1 - veil),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 104,
                            height: 104,
                            child: CustomPaint(
                              painter: _RingPainter(progress: ring, color: gold),
                              child: Center(
                                child: Opacity(
                                  opacity: seal,
                                  child: Transform.scale(
                                    scale: 0.9 + 0.1 * seal,
                                    child: Image.asset('assets/logo.png', width: 60, height: 60, filterQuality: FilterQuality.medium),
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
                              style: TextStyle(fontSize: 11.5, letterSpacing: 6 + 2 * (1 - latin), color: gold, fontWeight: FontWeight.w600),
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
  _RingPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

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
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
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

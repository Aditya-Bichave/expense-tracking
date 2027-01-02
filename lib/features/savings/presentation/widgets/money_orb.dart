import 'dart:math' as math;

import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A glass ball filled with what is left of the month's money.
///
/// It fills up and sloshes when it appears, settles, and sloshes again when
/// it is tapped or the level changes.
class MoneyOrb extends StatefulWidget {
  const MoneyOrb({
    super.key,
    required this.level,
    required this.semanticLabel,
    this.size = 128,
    this.child,
  });

  /// 0 is empty, 1 is full.
  final double level;
  final String semanticLabel;
  final double size;
  final Widget? child;

  @override
  State<MoneyOrb> createState() => _MoneyOrbState();
}

class _MoneyOrbState extends State<MoneyOrb> with TickerProviderStateMixin {
  late final AnimationController _level = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _slosh = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _fill();
  }

  @override
  void didUpdateWidget(MoneyOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.level != widget.level) _fill();
  }

  void _fill() {
    if (context.reduceMotion) {
      _level.value = widget.level;
      _slosh.value = 1;
      return;
    }
    _level.animateTo(
      widget.level,
      duration: const Duration(milliseconds: 1600),
      curve: Curves.easeOutCubic,
    );
    _slosh.forward(from: 0);
  }

  void _shake() {
    HapticFeedback.lightImpact();
    if (!context.reduceMotion) _slosh.forward(from: 0);
  }

  @override
  void dispose() {
    _level.dispose();
    _slosh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.glassAccent;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: _shake,
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _OrbPainter(
              level: _level,
              slosh: _slosh,
              deep: scheme.primary,
              light: accent.glowA,
              isDark: scheme.brightness == Brightness.dark,
            ),
            child: SizedBox.square(
              dimension: widget.size,
              child: Center(child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.level,
    required this.slosh,
    required this.deep,
    required this.light,
    required this.isDark,
  }) : super(repaint: Listenable.merge([level, slosh]));

  final Animation<double> level;
  final Animation<double> slosh;
  final Color deep;
  final Color light;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.shortestSide / 2;

    canvas
      ..save()
      ..clipPath(Path()..addOval(rect))
      ..drawOval(
        rect,
        Paint()..color = Colors.white.withValues(alpha: isDark ? 0.08 : 0.45),
      );

    _liquid(canvas, size, phase: math.pi, lift: 0.03, alpha: 0.45);
    _liquid(canvas, size, phase: 0, lift: 0, alpha: 0.95);
    canvas.restore();

    // The ball itself: a darker edge, a lit rim and a highlight.
    canvas
      ..drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.25, -0.3),
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0),
              deep.withValues(alpha: isDark ? 0.35 : 0.22),
            ],
            stops: const [0, 0.72, 1],
          ).createShader(rect),
      )
      ..drawCircle(
        center,
        radius - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.95),
              Colors.white.withValues(alpha: 0.10),
              Colors.white.withValues(alpha: 0.60),
            ],
          ).createShader(rect),
      )
      ..save()
      ..translate(center.dx - radius * 0.38, center.dy - radius * 0.58)
      ..rotate(-0.6)
      ..drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: radius * 0.52,
          height: radius * 0.20,
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.62),
      )
      ..restore();
  }

  void _liquid(
    Canvas canvas,
    Size size, {
    required double phase,
    required double lift,
    required double alpha,
  }) {
    final t = slosh.value;
    // A little movement stays in the shape at rest, so it reads as liquid.
    final swing =
        size.height * (0.018 + 0.075 * (1 - Curves.easeOut.transform(t)));
    final top =
        size.height * (1 - (level.value * 0.86 + 0.05 + lift)).clamp(0.02, 1.0);
    final path = Path()..moveTo(0, size.height);
    for (var x = 0.0; x <= size.width; x += 4) {
      final wave = math.sin(
        x / size.width * math.pi * 2 + phase + t * math.pi * 6,
      );
      path.lineTo(x, top + wave * swing);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            light.withValues(alpha: alpha),
            deep.withValues(alpha: alpha),
          ],
        ).createShader(Rect.fromLTRB(0, top, size.width, size.height)),
    );
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.deep != deep || old.light != light || old.isDark != isDark;
}

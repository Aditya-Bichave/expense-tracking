import 'dart:math' as math;
import 'dart:ui';

import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A pane of clear glass: a faint tint, a lit rim and a sheen along the top.
///
/// It is clear rather than frosted, so what is behind it stays visible. Set
/// [frosted] only for bars that content scrolls under, where clear glass would
/// make both layers unreadable; blurring is the expensive part of this look.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.tint,
    this.frosted = false,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final BorderRadius borderRadius;

  /// Colours the glass. Left out, it takes the colour of what is behind it.
  final Color? tint;
  final bool frosted;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = this.tint;

    Widget content = Padding(padding: padding, child: child);
    if (onTap != null) {
      content = InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: content,
      );
    }
    content = Material(type: MaterialType.transparency, child: content);

    Widget pane = CustomPaint(
      painter: _GlassBodyPainter(
        borderRadius: borderRadius,
        isDark: isDark,
        tint: tint,
        frosted: frosted,
      ),
      foregroundPainter: _GlassRimPainter(
        borderRadius: borderRadius,
        isDark: isDark,
      ),
      child: ClipRRect(borderRadius: borderRadius, child: content),
    );

    if (frosted) {
      pane = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: pane,
        ),
      );
    }

    pane = Padding(padding: margin, child: pane);
    if (onTap == null) {
      return semanticLabel == null
          ? pane
          : Semantics(label: semanticLabel, container: true, child: pane);
    }
    return Semantics(
      button: true,
      label: semanticLabel,
      child: PressableScale(child: pane),
    );
  }
}

class _GlassBodyPainter extends CustomPainter {
  const _GlassBodyPainter({
    required this.borderRadius,
    required this.isDark,
    required this.tint,
    required this.frosted,
  });

  final BorderRadius borderRadius;
  final bool isDark;
  final Color? tint;
  final bool frosted;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = borderRadius.toRRect(rect);

    if (!frosted) {
      // Drawn only outside the pane, or it would show through the glass.
      canvas
        ..save()
        ..clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(rect.inflate(48))
            ..addRRect(shape),
        )
        ..drawRRect(
          shape.shift(const Offset(0, 10)),
          Paint()
            ..color = Colors.black.withValues(alpha: isDark ? 0.30 : 0.07)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
        )
        ..restore();
    }

    final top = isDark ? (frosted ? 0.16 : 0.13) : (frosted ? 0.74 : 0.78);
    final bottom = isDark ? (frosted ? 0.09 : 0.05) : 0.50;
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: top),
            Colors.white.withValues(alpha: bottom),
          ],
        ).createShader(rect),
    );

    if (tint case final tint?) {
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              tint.withValues(alpha: isDark ? 0.34 : 0.26),
              tint.withValues(alpha: isDark ? 0.14 : 0.10),
            ],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_GlassBodyPainter old) =>
      old.borderRadius != borderRadius ||
      old.isDark != isDark ||
      old.tint != tint ||
      old.frosted != frosted;
}

/// The bright edge. Light enters at the top left and leaves at the bottom
/// right, so those two corners shine and the others almost vanish.
class _GlassRimPainter extends CustomPainter {
  const _GlassRimPainter({required this.borderRadius, required this.isDark});

  final BorderRadius borderRadius;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final bright = Colors.white.withValues(alpha: isDark ? 0.62 : 1);
    final dim = Colors.white.withValues(alpha: isDark ? 0.08 : 0.42);

    canvas.drawRRect(
      borderRadius.toRRect(rect).deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = SweepGradient(
          transform: GradientRotation(
            math.atan2(-size.height, -size.width) - math.pi / 6,
          ),
          colors: [dim, bright, dim, dim, bright, dim, dim],
          stops: const [0, 0.083, 0.24, 0.44, 0.583, 0.74, 1],
        ).createShader(rect),
    );

    // The sheen just inside the top edge.
    final sheenHeight = math.min(size.height * 0.5, 36.0);
    canvas.drawRRect(
      borderRadius.toRRect(rect).deflate(1.4),
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: isDark ? 0.07 : 0.34),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromLTWH(0, 0, size.width, math.max(sheenHeight, 1)),
            ),
    );
  }

  @override
  bool shouldRepaint(_GlassRimPainter old) =>
      old.borderRadius != borderRadius || old.isDark != isDark;
}

/// Gives under the finger and springs back.
class PressableScale extends StatefulWidget {
  const PressableScale({super.key, required this.child, this.scale = 0.97});

  final Widget child;
  final double scale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _set(bool pressed) {
    if (_pressed != pressed && mounted) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final still = context.reduceMotion;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed && !still ? widget.scale : 1,
        duration: Duration(milliseconds: _pressed ? 90 : 320),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Fades and lifts its child in, [index] steps after the first one.
class GlassEntrance extends StatelessWidget {
  const GlassEntrance({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    final delay = math.min(index, 8) * 0.07;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 820),
      curve: Interval(
        delay,
        math.min(delay + 0.44, 1),
        curve: Curves.easeOutCubic,
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 22 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Counts from the previous amount to the new one.
class CountUpText extends StatelessWidget {
  const CountUpText({
    super.key,
    required this.value,
    required this.format,
    this.style,
  });

  final double value;
  final String Function(double value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeOutExpo,
      builder: (context, current, _) => Text(
        format(current),
        maxLines: 1,
        style: style?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    // A screen reader gets the final amount, not every number on the way.
    return Semantics(
      label: format(value),
      child: ExcludeSemantics(child: text),
    );
  }
}

/// A light tick for choices. Silent where the device has no haptics.
void glassTick() => HapticFeedback.selectionClick();

import 'dart:math' as math;

import 'package:expense_tracker/core/theme/config/glass_configs.dart';
import 'package:expense_tracker/ui_kit/theme/app_mode_theme.dart';
import 'package:flutter/material.dart';

extension GlassModeContext on BuildContext {
  /// Whether the Liquid Glass look is active.
  bool get isGlassMode => modeTheme?.modeId.startsWith('glass') ?? false;

  GlassAccent get glassAccent => GlassConfigs.accentOf(modeTheme?.modeId);

  /// True when the user asked the system for less motion.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// What to leave free under a tab's list, so that its last item clears the
  /// add button or the floating bar.
  double get endOfListPadding =>
      math.max(90, MediaQuery.paddingOf(this).bottom + 16);
}

/// The light behind the glass: three soft colour fields that flow into place.
///
/// The fields are plain gradients, so they look smooth without a blur filter,
/// and the glass on top needs none either. They move once when a page opens
/// and then rest. An endless animation would repaint the whole screen for as
/// long as the app is open.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  static bool isPresent(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AuroraMarker>() != null;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final Animation<double> _eased = CurvedAnimation(
    parent: _flow,
    curve: Curves.easeOutQuart,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _flow.value = 1;
    } else if (_flow.isDismissed) {
      _flow.forward();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = context.glassAccent;
    final isDark = theme.brightness == Brightness.dark;

    return _AuroraMarker(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _AuroraPainter(
                flow: _eased,
                base: isDark ? accent.ink : accent.paper,
                colors: [
                  isDark ? accent.light : accent.dark,
                  accent.glowA,
                  accent.glowB,
                ],
                strength: isDark ? 0.55 : 0.62,
              ),
            ),
          ),
          // Every Scaffold inside shows the light instead of covering it.
          Theme(
            data: theme.copyWith(scaffoldBackgroundColor: Colors.transparent),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _AuroraMarker extends InheritedWidget {
  const _AuroraMarker({required super.child});

  @override
  bool updateShouldNotify(_AuroraMarker oldWidget) => false;
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.flow,
    required this.base,
    required this.colors,
    required this.strength,
  }) : super(repaint: flow);

  final Animation<double> flow;
  final Color base;
  final List<Color> colors;
  final double strength;

  // Where each field rests, as a fraction of the page, and its size relative
  // to the longer side. Kept to the edges so text sits on a calm area.
  static const _rest = [
    (center: Offset(0.02, 0.02), radius: 0.62, weight: 1.0),
    (center: Offset(1.05, 0.26), radius: 0.48, weight: 0.62),
    (center: Offset(0.20, 1.04), radius: 0.50, weight: 0.42),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = base);

    final t = flow.value;
    for (var i = 0; i < _rest.length; i++) {
      final field = _rest[i];
      final angle = (1 - t) * math.pi * (i.isEven ? 0.55 : -0.55);
      final drift = Offset(math.sin(angle), 1 - math.cos(angle)) * 0.35;
      final center = Offset(
        (field.center.dx + drift.dx) * size.width,
        (field.center.dy + drift.dy) * size.height,
      );
      final radius = size.longestSide * field.radius * (0.72 + 0.28 * t);
      final color = colors[i];
      final alpha = strength * field.weight * (0.35 + 0.65 * t);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: alpha * 0.45),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter old) =>
      old.base != base || old.strength != strength || old.colors != colors;
}

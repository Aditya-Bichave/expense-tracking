import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';

/// One analysis: what it is about, what it found, and the chart behind it.
class AnalysisCard extends StatelessWidget {
  const AnalysisCard({
    super.key,
    required this.title,
    required this.finding,
    this.children = const [],
  });

  final String title;

  /// The answer in a sentence, so that nobody has to read the chart for it.
  final String finding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return GlassEntrance(
      child: LiquidGlass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: kit.typography.caption.copyWith(
                  color: kit.colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(finding, style: kit.typography.title),
            if (children.isNotEmpty) const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// What the colours of a chart stand for.
class ChartLegend extends StatelessWidget {
  const ChartLegend(this.items, {super.key});

  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        for (final (color, label) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 10, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label, style: context.kit.typography.caption),
              ),
            ],
          ),
      ],
    ),
  );
}

/// Colours for parts that have none of their own, or the same as another.
Color partColor(BuildContext context, int index, Color? own) {
  if (own != null) return own;
  final colors = context.kit.colors;
  return colors.textSecondary.withValues(alpha: 0.9 - (index % 4) * 0.15);
}

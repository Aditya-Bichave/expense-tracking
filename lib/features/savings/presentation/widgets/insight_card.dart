import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/savings/domain/savings_engine.dart';
import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

typedef InsightText = ({IconData icon, String title, String body});

InsightText describeInsight(
  SavingsInsight insight,
  String Function(double) money,
) => switch (insight.kind) {
  InsightKind.overPace => (
    icon: Icons.speed_rounded,
    title: 'Heading ${money(insight.amount)} over',
    body: 'At this pace you’ll spend more than you earn this month.',
  ),
  InsightKind.onTrack => (
    icon: Icons.trending_up_rounded,
    title: 'On track to keep ${money(insight.amount)}',
    body: 'That’s what’s left at your current pace. Send it to a goal?',
  ),
  InsightKind.categorySpike => (
    icon: Icons.local_fire_department_rounded,
    title: '${insight.subject} is running hot',
    body: '${money(insight.amount)} more than usual by this day.',
  ),
  InsightKind.subscriptions => (
    icon: Icons.autorenew_rounded,
    title: '${money(insight.amount)} a year on repeat',
    body: 'We found ${insight.subject} charges that keep coming back.',
  ),
  InsightKind.duplicate => (
    icon: Icons.content_copy_rounded,
    title: 'Logged twice?',
    body: '${insight.subject} for ${money(insight.amount)}, same day.',
  ),
  InsightKind.roundUp => (
    icon: Icons.savings_rounded,
    title: 'Round-ups: ${money(insight.amount)}',
    body: 'What rounding up each buy would have saved this month.',
  ),
  InsightKind.noSpend => (
    icon: Icons.spa_rounded,
    title: '${insight.amount.round()} days, no spending',
    body: 'Quiet days add up. Keep it going.',
  ),
};

/// A row of insights to swipe through.
class InsightStrip extends StatefulWidget {
  const InsightStrip({super.key, required this.insights, required this.money});

  final List<SavingsInsight> insights;
  final String Function(double) money;

  @override
  State<InsightStrip> createState() => _InsightStripState();
}

class _InsightStripState extends State<InsightStrip> {
  // The height measured with the fallback font stays when the real font
  // arrives and wraps differently, so the strip is laid out anew then.
  int _fontsLoaded = 0;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_onFontLoaded);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onFontLoaded);
    super.dispose();
  }

  void _onFontLoaded() => setState(() => _fontsLoaded++);

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final accent = context.glassAccent;
    final tints = [accent.glowA, accent.glowB, kit.colors.primary];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      // Cards share the height of the tallest, so large text never overflows.
      child: IntrinsicHeight(
        key: ValueKey(_fontsLoaded),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, insight) in widget.insights.indexed)
              Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : 12),
                child: SizedBox(
                  width: 236,
                  child: _InsightCard(
                    text: describeInsight(insight, widget.money),
                    tint: insight.kind == InsightKind.overPace
                        ? kit.colors.error
                        : tints[index % tints.length],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.text, required this.tint});

  final InsightText text;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return LiquidGlass(
      tint: tint,
      padding: const EdgeInsets.all(18),
      onTap: () => context.push(RouteNames.savingsLab),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(text.icon, size: 26),
          const SizedBox(height: 14),
          Text(text.title, style: kit.typography.title),
          const SizedBox(height: 4),
          Text(text.body, style: kit.typography.body),
        ],
      ),
    );
  }
}

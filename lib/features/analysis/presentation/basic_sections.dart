import 'package:collection/collection.dart';
import 'package:expense_tracker/features/analysis/domain/basic_analysis.dart';
import 'package:expense_tracker/features/analysis/presentation/analysis_card.dart';
import 'package:expense_tracker/features/analysis/presentation/charts.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

typedef Money = String Function(double value);

/// Days of the month to write below a chart.
Map<int, String> dayLabels(int days) => {
  for (final day in [1, 8, 15, 22, days]) day - 1: '$day',
};

String percent(double share) => '${(share * 100).round()}%';

/// The eight analyses of the Free plan.
List<Widget> basicSections(BuildContext context, BasicAnalysis a, Money money) {
  final colors = context.kit.colors;
  final month = DateFormat.MMMM().format(a.month);
  if (a.spent == 0 && a.income == 0) {
    return [
      AnalysisCard(title: month, finding: 'Nothing was entered for this month'),
    ];
  }
  final days = a.daily.length;
  final topDay = a.daily.indexed.reduce((x, y) => y.$2 > x.$2 ? y : x);
  final change = a.changeFromPrevious;
  final rate = a.savingsRate;
  final weekday = a.weekdays.indexed.reduce((x, y) => y.$2 > x.$2 ? y : x);
  final weekdayNames = DateFormat().dateSymbols;
  // Monday is 1 in Dart and Sunday comes first in the list.
  String nameOfDay(int i) => weekdayNames.STANDALONEWEEKDAYS[(i + 1) % 7];

  return [
    if (a.spent > 0) ...[
      AnalysisCard(
        title: 'Where it went',
        finding:
            '${a.categories.first.name} took '
            '${percent(a.categories.first.amount / a.spent)}',
        children: [
          Center(
            child: RingChart(
              parts: [
                for (final (i, c) in a.categories.indexed)
                  (c.amount / a.spent, partColor(context, i, c.color)),
              ],
              center: Text(money(a.spent), style: context.kit.typography.title),
            ),
          ),
          const SizedBox(height: 8),
          for (final (i, c) in a.categories.indexed)
            RowBar(
              label: c.name,
              value: '${money(c.amount)} · ${percent(c.amount / a.spent)}',
              share: c.amount / a.spent,
              color: partColor(context, i, c.color),
            ),
        ],
      ),
      AnalysisCard(
        title: 'Day by day',
        finding: 'Most on $month ${topDay.$1 + 1}: ${money(topDay.$2)}',
        children: [
          BarsChart(
            columns: [
              for (final amount in a.daily)
                [(from: 0, to: amount, color: colors.primary)],
            ],
            labels: dayLabels(days),
            summary:
                '${a.daily.take(a.days).where((d) => d == 0).length} of '
                '${a.days} days without spending',
            describe: (i) => '$month ${i + 1}: ${money(a.daily[i])}',
          ),
        ],
      ),
    ],
    AnalysisCard(
      title: 'Compared with the month before',
      finding: change == null
          ? 'No month before this one to compare with'
          : change.abs() < 0.005
          ? 'Exactly as much as the month before'
          : '${money(change.abs())} ${change > 0 ? 'more' : 'less'} than '
                '${a.isCurrent ? 'by this day last month' : 'the month before'}',
      children: [
        LinesChart(
          lines: [
            (values: a.runningTotal, color: colors.primary, isMain: true),
            if (change != null)
              (
                values: a.previousRunningTotal,
                color: colors.textSecondary,
                isMain: false,
              ),
          ],
          labels: dayLabels(days),
          summary: 'Running total of both months',
          describe: (i) => [
            'Day ${i + 1}:',
            if (i < a.runningTotal.length) money(a.runningTotal[i]),
            if (change != null && i < a.previousRunningTotal.length)
              '(before: ${money(a.previousRunningTotal[i])})',
          ].join(' '),
        ),
        ChartLegend([
          (colors.primary, month),
          if (change != null) (colors.textSecondary, 'The month before'),
        ]),
      ],
    ),
    AnalysisCard(
      title: 'Income and spending',
      finding: '${money(a.income)} came in, ${money(a.spent)} went out',
      children: [
        BarsChart(
          columns: [
            for (final m in a.recentMonths)
              [
                (from: 0, to: m.income, color: colors.success),
                (from: 0, to: m.spent, color: colors.error),
              ],
          ],
          labels: {
            for (final (i, m) in a.recentMonths.indexed)
              i: DateFormat.MMM().format(m.month),
          },
          describe: (i) {
            final m = a.recentMonths[i];
            return '${DateFormat.MMMM().format(m.month)}: ${money(m.income)} '
                'in, ${money(m.spent)} out';
          },
        ),
        ChartLegend([(colors.success, 'Income'), (colors.error, 'Spending')]),
      ],
    ),
    if (rate != null)
      AnalysisCard(
        title: 'What you kept',
        finding: rate >= 0
            ? '${percent(rate)} of the income was left'
            : '${money(a.spent - a.income)} more went out than came in',
        children: [
          Center(
            child: RingChart(
              parts: [(rate, colors.primary)],
              center: Text(
                percent(rate),
                style: context.kit.typography.headline,
              ),
            ),
          ),
        ],
      ),
    if (weekday.$2 > 0)
      AnalysisCard(
        title: 'Days of the week, over twelve weeks',
        finding: '${nameOfDay(weekday.$1)} costs the most',
        children: [
          BarsChart(
            columns: [
              for (final (i, amount) in a.weekdays.indexed)
                [
                  (
                    from: 0,
                    to: amount,
                    color: i == weekday.$1
                        ? colors.primary
                        : colors.primary.withValues(alpha: 0.45),
                  ),
                ],
            ],
            labels: {
              for (var i = 0; i < 7; i++)
                i: weekdayNames.STANDALONESHORTWEEKDAYS[(i + 1) % 7],
            },
            describe: (i) =>
                '${nameOfDay(i)}: ${money(a.weekdays[i])} on average',
          ),
        ],
      ),
    if (a.spent > 0) ...[
      AnalysisCard(
        title: 'Biggest purchases',
        finding:
            'The top ${a.biggest.length} make up '
            '${percent(a.biggest.map((t) => t.amount).sum / a.spent)}',
        children: [
          for (final t in a.biggest)
            RowBar(
              label: t.title,
              value: money(t.amount),
              share: t.amount / a.biggest.first.amount,
              color: colors.primary,
            ),
        ],
      ),
      AnalysisCard(
        title: 'Where you paid',
        finding: '${a.places.first.name} got the most',
        children: [
          for (final p in a.places)
            RowBar(
              label: '${p.name}${p.visits > 1 ? ' · ${p.visits} times' : ''}',
              value: money(p.amount),
              share: p.amount / a.places.first.amount,
              color: colors.primary,
            ),
        ],
      ),
    ],
  ];
}

import 'dart:math';

import 'package:collection/collection.dart';
import 'package:expense_tracker/features/analysis/domain/deep_analysis.dart';
import 'package:expense_tracker/features/analysis/presentation/analysis_card.dart';
import 'package:expense_tracker/features/analysis/presentation/basic_sections.dart';
import 'package:expense_tracker/features/analysis/presentation/charts.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Their names, for someone who can't see them yet.
const deepAnalyses = [
  (Icons.water_rounded, 'The path of your income'),
  (Icons.grid_on_rounded, 'Half a year at a glance'),
  (Icons.query_stats_rounded, 'Where this month may end'),
  (Icons.trending_up_rounded, 'What keeps growing'),
  (Icons.report_gmailerrorred_rounded, 'Unusual purchases'),
  (Icons.stacked_bar_chart_rounded, 'Why this month is different'),
  (Icons.lock_outline_rounded, 'Fixed and flexible'),
  (Icons.price_change_outlined, 'Quiet price rises'),
  (Icons.filter_center_focus_rounded, 'The few that matter'),
  (Icons.account_balance_wallet_outlined, 'Balance and how long it lasts'),
  (Icons.coffee_outlined, 'Small purchases adding up'),
  (Icons.payments_outlined, 'After payday'),
];

/// The twelve analyses of Pro, in the order of [deepAnalyses]. One without
/// enough history says what it waits for.
List<Widget> deepSections(BuildContext context, DeepAnalysis a, Money money) {
  final builders = [
    _cashFlow,
    _calendar,
    _forecast,
    _trends,
    _unusual,
    _comparison,
    _commitments,
    _priceRises,
    _concentration,
    _balance,
    _sizes,
    _afterPayday,
  ];
  return [
    for (final (i, build) in builders.indexed)
      () {
        final (finding, children) = build(context, a, money);
        return AnalysisCard(
          key: ValueKey('deep_$i'),
          title: deepAnalyses[i].$2,
          finding: finding,
          children: children,
        );
      }(),
  ];
}

typedef _Content = (String finding, List<Widget> children);

_Content _cashFlow(BuildContext context, DeepAnalysis a, Money money) {
  final colors = context.kit.colors;
  final flow = a.cashFlow;
  final spent = flow.spending.map((s) => s.amount).sum;
  if (spent == 0) return ('Shown once there is some spending', const []);
  final kept = flow.income - spent;
  final ends = [
    ...flow.spending,
    if (kept > 0) (name: 'Kept', amount: kept, color: colors.success),
  ];
  return (
    flow.income == 0
        ? '${money(spent)} goes out in an average month'
        : kept >= 0
        ? 'Of ${money(flow.income)} a month, ${money(kept)} stays'
        : '${money(-kept)} more goes out than comes in each month',
    [
      FlowChart(
        source: colors.primary,
        ends: [
          for (final (i, end) in ends.indexed)
            (end.amount, partColor(context, i, end.color)),
        ],
        describe: (i) => Text.rich(
          TextSpan(
            text: '${ends[i].name}  ',
            children: [
              TextSpan(
                text: money(ends[i].amount),
                style: context.kit.typography.bodyStrong,
              ),
            ],
          ),
          style: context.kit.typography.body,
        ),
      ),
    ],
  );
}

_Content _calendar(BuildContext context, DeepAnalysis a, Money money) {
  final known = a.calendar.nonNulls;
  final quiet = known.where((d) => d == 0).length;
  final day = DateFormat.yMMMEd();
  return (
    '$quiet of ${known.length} days without spending',
    [
      HeatCalendar(
        days: a.calendar,
        summary: 'A calendar of daily spending over 26 weeks',
        describe: (i) =>
            '${day.format(a.calendarDay(i))}: ${money(a.calendar[i]!)}',
      ),
    ],
  );
}

_Content _forecast(BuildContext context, DeepAnalysis a, Money money) {
  final f = a.forecast;
  if (f == null) return ('Needs two full months of entries', const []);
  final colors = context.kit.colors;
  final month = a.runningTotal;
  return (
    'Probably about ${money(f.middle.last)}',
    [
      LinesChart(
        lines: [
          (
            values: [...month, ...f.middle.skip(1)],
            color: colors.primary,
            isMain: true,
          ),
        ],
        band: (low: f.low, high: f.high, start: month.length - 1),
        labels: dayLabels(month.length + f.middle.length - 1),
        summary: 'Between ${money(f.low.last)} and ${money(f.high.last)}',
        describe: (i) {
          final ahead = i - month.length + 1;
          return ahead <= 0
              ? 'Day ${i + 1}: ${money(month[i])}'
              : 'Day ${i + 1}: ${money(f.low[ahead])} to '
                    '${money(f.high[ahead])}';
        },
      ),
      const SizedBox(height: 8),
      Text(
        'Between ${money(f.low.last)} and ${money(f.high.last)}, if the rest '
        'goes like one of your last ${f.months} months.',
        style: context.kit.typography.caption,
      ),
    ],
  );
}

_Content _trends(BuildContext context, DeepAnalysis a, Money money) {
  if (!a.hasTrendHistory) {
    return ('Needs three full months of entries', const []);
  }
  if (a.trends.isEmpty) return ('Nothing keeps growing or shrinking', const []);
  final colors = context.kit.colors;
  final first = a.trends.first;
  return (
    '${first.name} ${first.perMonth > 0 ? 'grows' : 'shrinks'} by '
        '${money(first.perMonth.abs())} a month',
    [
      for (final t in a.trends) ...[
        RowBar(
          label: t.name,
          value:
              '${t.perMonth > 0 ? '+' : '−'}${money(t.perMonth.abs())} a month',
          share: t.perMonth.abs() / first.perMonth.abs(),
          color: t.perMonth > 0 ? colors.error : colors.success,
        ),
        LinesChart(
          lines: [
            (
              values: t.months,
              color: t.perMonth > 0 ? colors.error : colors.success,
              isMain: true,
            ),
          ],
          height: 48,
          summary: 'From ${money(t.months.first)} to ${money(t.months.last)}',
          describe: (i) => '${_month(a.trendMonths[i])}: ${money(t.months[i])}',
        ),
        const SizedBox(height: 8),
      ],
    ],
  );
}

_Content _unusual(BuildContext context, DeepAnalysis a, Money money) {
  if (a.unusual.isEmpty) return ('Nothing stands out in 90 days', const []);
  final largest = a.unusual.first.purchase;
  return (
    '${largest.title} was ${(largest.amount / a.unusual.first.usual).toStringAsFixed(1)} '
        'times the usual',
    [
      for (final u in a.unusual)
        RowBar(
          label:
              '${u.purchase.title} · ${DateFormat.MMMd().format(u.purchase.date)}',
          value: '${money(u.purchase.amount)}, usually ${money(u.usual)}',
          share: u.purchase.amount / largest.amount,
          color: context.kit.colors.warn,
        ),
    ],
  );
}

_Content _comparison(BuildContext context, DeepAnalysis a, Money money) {
  final c = a.comparison;
  if (c == null) return ('Needs a full month of entries', const []);
  final colors = context.kit.colors;
  final difference = c.now - c.usual;
  var running = c.usual;
  final columns = <List<Bar>>[
    [(from: 0, to: c.usual, color: colors.textSecondary)],
    for (final change in c.changes)
      [
        (
          from: running,
          to: running += change.amount,
          color: change.amount > 0 ? colors.error : colors.success,
        ),
      ],
    [(from: 0, to: c.now, color: colors.primary)],
  ];
  String signed(double v) => '${v > 0 ? '+' : '−'}${money(v.abs())}';
  return (
    difference.abs() < 0.005
        ? 'As much as usual by this day'
        : '${money(difference.abs())} ${difference > 0 ? 'more' : 'less'} '
              'than usual by this day',
    [
      BarsChart(
        columns: columns,
        labels: {0: 'Usual', columns.length - 1: 'Now'},
        describe: (i) => i == 0
            ? 'Usually ${money(c.usual)}'
            : i == columns.length - 1
            ? 'Now ${money(c.now)}'
            : '${c.changes[i - 1].name}: ${signed(c.changes[i - 1].amount)}',
      ),
      const SizedBox(height: 4),
      for (final change in c.changes)
        RowBar(
          label: change.name,
          value: signed(change.amount),
          share: change.amount.abs() / c.changes.first.amount.abs(),
          color: change.amount > 0 ? colors.error : colors.success,
        ),
    ],
  );
}

_Content _commitments(BuildContext context, DeepAnalysis a, Money money) {
  final fixed = a.commitments.map((m) => m.fixed).sum;
  final all = fixed + a.commitments.map((m) => m.flexible).sum;
  if (all == 0) return ('Needs a full month of entries', const []);
  final colors = context.kit.colors;
  return (
    '${percent(fixed / all)} goes to bills that come every month',
    [
      BarsChart(
        columns: [
          for (final m in a.commitments)
            [
              (from: 0, to: m.fixed, color: colors.textSecondary),
              (from: 0, to: m.flexible, color: colors.primary),
            ],
        ],
        labels: {
          for (final (i, m) in a.commitments.indexed)
            i: DateFormat.MMM().format(m.month),
        },
        describe: (i) {
          final m = a.commitments[i];
          return '${_month(m.month)}: ${money(m.fixed)} fixed, '
              '${money(m.flexible)} flexible';
        },
      ),
      ChartLegend([
        (colors.textSecondary, 'Fixed'),
        (colors.primary, 'Flexible'),
      ]),
    ],
  );
}

_Content _priceRises(BuildContext context, DeepAnalysis a, Money money) {
  if (a.priceRises.isEmpty) {
    return ('No regular charge went up', const []);
  }
  final yearly = a.priceRises.map((r) => (r.now - r.before) * 12).sum;
  return (
    '${money(yearly)} more a year than before',
    [
      for (final r in a.priceRises)
        RowBar(
          label: r.name,
          value:
              '${money(r.before)} → ${money(r.now)} '
              '(+${percent(r.now / r.before - 1)})',
          share:
              (r.now - r.before) /
              (a.priceRises.first.now - a.priceRises.first.before),
          color: context.kit.colors.error,
        ),
    ],
  );
}

_Content _concentration(BuildContext context, DeepAnalysis a, Money money) {
  final shares = a.concentration;
  if (shares.length < 5) return ('Needs five places in 90 days', const []);
  final few = a.placesForMost;
  return (
    '$few of ${shares.length} places take 80% of your money',
    [
      LinesChart(
        lines: [
          (
            values: [0, ...shares],
            color: context.kit.colors.primary,
            isMain: true,
          ),
        ],
        labels: {1: '1', few: '$few', shares.length: '${shares.length}'},
        summary: 'The share of the largest places together',
        describe: (i) => i == 0
            ? 'Largest places first'
            : 'The first $i: ${percent(shares[i - 1])}',
      ),
    ],
  );
}

_Content _balance(BuildContext context, DeepAnalysis a, Money money) {
  final runway = a.runway;
  final months = runway?.toStringAsFixed(1);
  final last = a.balances.length - 1;
  return (
    months == null
        ? '${money(a.balances.last)} on your accounts'
        : 'Enough for $months months without income',
    [
      LinesChart(
        lines: [
          (values: a.balances, color: context.kit.colors.primary, isMain: true),
        ],
        fromZero: false,
        labels: {if (last > 0) 0: '$last weeks ago', last: 'Now'},
        summary: 'From ${money(a.balances.first)} to ${money(a.balances.last)}',
        describe: (i) =>
            '${i == last ? 'Now' : '${last - i} weeks ago'}: '
            '${money(a.balances[i])}',
      ),
      if (runway != null) ...[
        const SizedBox(height: 8),
        RowBar(
          label: 'Towards a cushion of six months',
          value: percent(min(1, runway / 6)),
          share: runway / 6,
          color: context.kit.colors.success,
        ),
      ],
    ],
  );
}

_Content _sizes(BuildContext context, DeepAnalysis a, Money money) {
  if (a.sizes.isEmpty) return ('Needs ten purchases in 90 days', const []);
  final all = a.sizes.map((s) => s.total).sum;
  // Everything up to the size that most purchases stay below.
  final count = a.sizes.map((s) => s.count).sum;
  var small = 0, smallTotal = 0.0;
  double? limit;
  for (final s in a.sizes) {
    if (s.to == null || small * 2 >= count) break;
    small += s.count;
    smallTotal += s.total;
    limit = s.to;
  }
  String name(SizeBucket s) => s.to == null
      ? '${money(s.from)} and more'
      : s.from == 0
      ? 'Under ${money(s.to!)}'
      : '${money(s.from)} to ${money(s.to!)}';
  return (
    limit == null
        ? '$count purchases, ${money(all)} together'
        : '$small purchases under ${money(limit)} came to ${money(smallTotal)}',
    [
      for (final s in a.sizes)
        if (s.count > 0)
          RowBar(
            label: '${name(s)} · ${s.count}',
            value: '${money(s.total)} · ${percent(s.total / all)}',
            share: s.total / all,
            color: context.kit.colors.primary,
          ),
    ],
  );
}

_Content _afterPayday(BuildContext context, DeepAnalysis a, Money money) {
  final weeks = a.afterPayday;
  if (weeks == null) return ('Needs two paydays and a month after', const []);
  final later = weeks.skip(1).average;
  final ratio = later > 0 ? weeks.first / later : 1;
  return (
    ratio >= 1.15
        ? 'You spend ${percent(ratio - 1.0)} more in the first week'
        : ratio <= 0.85
        ? 'You spend ${percent(1.0 - ratio)} less in the first week'
        : 'Payday does not change how you spend',
    [
      BarsChart(
        columns: [
          for (final amount in weeks)
            [(from: 0, to: amount, color: context.kit.colors.primary)],
        ],
        labels: {for (var i = 0; i < 4; i++) i: 'Week ${i + 1}'},
        describe: (i) => 'Week ${i + 1}: ${money(weeks[i])} a day',
      ),
    ],
  );
}

String _month(DateTime month) => DateFormat.yMMMM().format(month);

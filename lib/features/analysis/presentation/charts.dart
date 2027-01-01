import 'dart:math' as math;

import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';

/// From 0 to 1 when a chart first appears.
class _Grow extends StatelessWidget {
  const _Grow({required this.builder});

  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) => context.reduceMotion
      ? builder(1)
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeOutCubic,
          builder: (_, t, _) => builder(t),
        );
}

/// How far item [index] of [count] is, if they start one after the other.
double _stagger(double t, int index, int count) {
  final start = count < 2 ? 0.0 : 0.45 * index / (count - 1);
  return ((t - start) / 0.55).clamp(0.0, 1.0);
}

typedef Bar = ({double from, double to, Color color});
typedef ChartLine = ({List<double> values, Color color, bool isMain});
typedef ChartBand = ({List<double> low, List<double> high, int start});

/// Lets a finger or a mouse pick one value, and says in words what it is.
/// A screen reader gets all of them if there are few, else [summary].
class _Pickable extends StatefulWidget {
  const _Pickable({
    required this.count,
    required this.describe,
    required this.height,
    required this.indexAt,
    required this.painter,
    this.summary,
  });

  final int count;
  final String Function(int index) describe;
  final double height;
  final int Function(double x) indexAt;
  final CustomPainter Function(double t, int? picked) painter;
  final String? summary;

  @override
  State<_Pickable> createState() => _PickableState();
}

class _PickableState extends State<_Pickable> {
  int? _picked;

  void _pick(double dx, double width) {
    final index = widget
        .indexAt((dx / width).clamp(0.0, 1.0))
        .clamp(0, widget.count - 1);
    if (index == _picked) return;
    glassTick();
    setState(() => _picked = index);
  }

  @override
  void didUpdateWidget(_Pickable old) {
    super.didUpdateWidget(old);
    if ((_picked ?? 0) >= widget.count) _picked = null;
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final picked = _picked;
    return Semantics(
      container: true,
      label:
          widget.summary ??
          [
            for (var i = 0; i < widget.count; i++) widget.describe(i),
          ].join('. '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pick(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _pick(d.localPosition.dx, box.maxWidth),
              child: SizedBox(
                height: widget.height,
                child: RepaintBoundary(
                  child: _Grow(
                    builder: (t) =>
                        CustomPaint(painter: widget.painter(t, picked)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            picked == null
                ? 'Tap the chart for details'
                : widget.describe(picked),
            style: kit.typography.caption.copyWith(
              color: picked == null
                  ? kit.colors.textSecondary
                  : kit.colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bars next to each other, each from one value to another. Several at one
/// position stand side by side.
class BarsChart extends StatelessWidget {
  const BarsChart({
    super.key,
    required this.columns,
    required this.describe,
    this.labels = const {},
    this.height = 150,
    this.summary,
  });

  final List<List<Bar>> columns;
  final String Function(int index) describe;

  /// What to write below some of the columns.
  final Map<int, String> labels;
  final double height;
  final String? summary;

  @override
  Widget build(BuildContext context) => _Pickable(
    count: columns.length,
    describe: describe,
    summary: summary,
    height: height,
    indexAt: (x) => (x * columns.length).floor(),
    painter: (t, picked) => _BarsPainter(
      columns: columns,
      labels: labels,
      t: t,
      picked: picked,
      style: _ChartStyle.of(context),
    ),
  );
}

/// One or more lines over the same positions, with an optional area between
/// two others.
class LinesChart extends StatelessWidget {
  const LinesChart({
    super.key,
    required this.lines,
    required this.describe,
    required this.summary,
    this.band,
    this.labels = const {},
    this.height = 150,
    this.fromZero = true,
  });

  final List<ChartLine> lines;
  final ChartBand? band;
  final String Function(int index) describe;
  final String summary;
  final Map<int, String> labels;
  final double height;
  final bool fromZero;

  @override
  Widget build(BuildContext context) {
    final band = this.band;
    final count = [
      for (final line in lines) line.values.length,
      if (band != null) band.start + band.low.length,
    ].reduce(math.max);
    return _Pickable(
      count: count,
      describe: describe,
      summary: summary,
      height: height,
      indexAt: (x) => (x * (count - 1)).round(),
      painter: (t, picked) => _LinesPainter(
        lines: lines,
        band: band,
        count: count,
        labels: labels,
        fromZero: fromZero,
        t: t,
        picked: picked,
        style: _ChartStyle.of(context),
      ),
    );
  }
}

class _ChartStyle {
  const _ChartStyle({
    required this.grid,
    required this.ink,
    required this.label,
    required this.scaler,
  });

  factory _ChartStyle.of(BuildContext context) => _ChartStyle(
    grid: context.kit.colors.outlineVariant,
    ink: context.kit.colors.textPrimary,
    label: context.kit.typography.labelSmall.copyWith(
      color: context.kit.colors.textSecondary,
    ),
    // Labels stand close together. The same values are also given in words.
    scaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
  );

  final Color grid;
  final Color ink;
  final TextStyle label;
  final TextScaler scaler;

  double get labelHeight => scaler.scale(label.fontSize ?? 11) * 1.5;

  void drawLabel(Canvas canvas, String text, double center, Size size) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: label),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    painter.paint(
      canvas,
      Offset(
        (center - painter.width / 2).clamp(
          0,
          math.max(0, size.width - painter.width),
        ),
        size.height - painter.height,
      ),
    );
    painter.dispose();
  }
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.columns,
    required this.labels,
    required this.t,
    required this.picked,
    required this.style,
  });

  final List<List<Bar>> columns;
  final Map<int, String> labels;
  final double t;
  final int? picked;
  final _ChartStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final ends = [
      0.0,
      for (final bar in columns.expand((c) => c)) ...[bar.from, bar.to],
    ];
    final low = ends.reduce(math.min);
    final high = ends.reduce(math.max);
    final range = high - low == 0 ? 1.0 : high - low;
    final bottom = size.height - (labels.isEmpty ? 0 : style.labelHeight);
    double y(double value) => bottom - (value - low) / range * (bottom - 2);

    canvas.drawLine(
      Offset(0, y(0)),
      Offset(size.width, y(0)),
      Paint()..color = style.grid,
    );
    final step = size.width / columns.length;
    for (final (index, column) in columns.indexed) {
      final grown = _stagger(t, index, columns.length);
      final usable = math.min(step * 0.72, 30.0 * column.length);
      final width = usable / math.max(1, column.length);
      var x = step * (index + 0.5) - usable / 2;
      for (final bar in column) {
        final to = bar.from + (bar.to - bar.from) * grown;
        final rect = Rect.fromLTRB(
          x + 0.5,
          math.min(y(bar.from), y(to)),
          x + width - 0.5,
          math.max(y(bar.from), y(to)),
        );
        final faded = picked != null && picked != index;
        if (bar.from != bar.to) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rect,
              Radius.circular(math.min(width / 3, 6)),
            ),
            Paint()..color = bar.color.withValues(alpha: faded ? 0.35 : 1),
          );
        }
        x += width;
      }
      if (labels[index] case final label?) {
        style.drawLabel(canvas, label, step * (index + 0.5), size);
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.t != t || old.picked != picked || old.columns != columns;
}

class _LinesPainter extends CustomPainter {
  const _LinesPainter({
    required this.lines,
    required this.band,
    required this.count,
    required this.labels,
    required this.fromZero,
    required this.t,
    required this.picked,
    required this.style,
  });

  final List<ChartLine> lines;
  final ChartBand? band;
  final int count;
  final Map<int, String> labels;
  final bool fromZero;
  final double t;
  final int? picked;
  final _ChartStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final band = this.band;
    final values = [
      if (fromZero) 0.0,
      for (final line in lines) ...line.values,
      if (band != null) ...[...band.low, ...band.high],
    ];
    if (values.isEmpty) return;
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final range = high - low == 0 ? 1.0 : high - low;
    final bottom = size.height - (labels.isEmpty ? 0 : style.labelHeight) - 4;
    Offset at(int index, double value) => Offset(
      count < 2 ? size.width / 2 : 4 + index / (count - 1) * (size.width - 8),
      bottom - (value - low) / range * (bottom - 6),
    );

    if (low <= 0 && high >= 0) {
      final zero = at(0, 0).dy;
      canvas.drawLine(
        Offset(0, zero),
        Offset(size.width, zero),
        Paint()..color = style.grid,
      );
    }
    for (final MapEntry(key: index, value: label) in labels.entries) {
      style.drawLabel(canvas, label, at(index, low).dx, size);
    }
    if (picked case final index?) {
      final x = at(index, low).dx;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, bottom),
        Paint()..color = style.ink.withValues(alpha: 0.35),
      );
    }

    // Drawn from left to right, as the time it shows.
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    if (band != null) {
      final path = Path();
      for (final (i, value) in band.high.indexed) {
        final p = at(band.start + i, value);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      for (var i = band.low.length - 1; i >= 0; i--) {
        final p = at(band.start + i, band.low[i]);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path..close(),
        Paint()..color = lines.first.color.withValues(alpha: 0.22),
      );
    }
    for (final line in lines.reversed) {
      if (line.values.isEmpty) continue;
      final path = Path();
      for (final (i, value) in line.values.indexed) {
        final p = at(i, value);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      if (line.isMain) {
        final end = at(line.values.length - 1, line.values.last).dx;
        canvas.drawPath(
          Path.from(path)
            ..lineTo(end, bottom)
            ..lineTo(at(0, low).dx, bottom)
            ..close(),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                line.color.withValues(alpha: 0.28),
                line.color.withValues(alpha: 0),
              ],
            ).createShader(Offset.zero & size),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line.isMain ? 3 : 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = line.color,
      );
      final dot = picked ?? (line.isMain ? line.values.length - 1 : -1);
      if (dot >= 0 && dot < line.values.length) {
        canvas.drawCircle(
          at(dot, line.values[dot]),
          4.5,
          Paint()..color = line.color,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinesPainter old) =>
      old.t != t || old.picked != picked || old.lines != lines;
}

/// A ring of parts that add up to one, with [center] inside.
class RingChart extends StatelessWidget {
  const RingChart({
    super.key,
    required this.parts,
    required this.center,
    this.size = 148,
  });

  final List<(double share, Color color)> parts;
  final Widget center;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: _Grow(
      builder: (t) => CustomPaint(
        painter: _RingPainter(parts, context.kit.colors.outlineVariant, t),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: FittedBox(fit: BoxFit.scaleDown, child: center),
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.parts, this.track, this.t);

  final List<(double, Color)> parts;
  final Color track;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 16.0;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      paint..color = track.withValues(alpha: 0.4),
    );
    var start = -math.pi / 2;
    for (final (share, color) in parts) {
      final sweep = share.clamp(0.0, 1.0) * 2 * math.pi * t;
      final gap = parts.length > 1 ? math.min(0.03, sweep / 3) : 0.0;
      canvas.drawArc(
        rect,
        start + gap / 2,
        sweep - gap,
        false,
        paint..color = color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t || old.parts != parts;
}

/// A name and its value, above a bar that shows its part of the largest.
class RowBar extends StatelessWidget {
  const RowBar({
    super.key,
    required this.label,
    required this.value,
    required this.share,
    required this.color,
  });

  final String label;
  final String value;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: kit.typography.body,
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: kit.typography.bodyStrong,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            _Grow(
              builder: (t) => Container(
                height: 6,
                alignment: AlignmentDirectional.centerStart,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: kit.colors.outlineVariant.withValues(alpha: 0.35),
                ),
                child: FractionallySizedBox(
                  widthFactor: share.clamp(0.0, 1.0) * t,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: color,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Weeks next to each other, Monday on top; a stronger colour is a day with
/// more spending. The steps are quarters of the days with any.
class HeatCalendar extends StatelessWidget {
  const HeatCalendar({
    super.key,
    required this.days,
    required this.describe,
    required this.summary,
  });

  final List<double?> days;
  final String Function(int index) describe;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final weeks = days.length ~/ 7;
    return LayoutBuilder(
      builder: (context, box) => _HeatPicker(
        cell: box.maxWidth / weeks,
        days: days,
        describe: describe,
        summary: summary,
      ),
    );
  }
}

class _HeatPicker extends StatefulWidget {
  const _HeatPicker({
    required this.cell,
    required this.days,
    required this.describe,
    required this.summary,
  });

  final double cell;
  final List<double?> days;
  final String Function(int index) describe;
  final String summary;

  @override
  State<_HeatPicker> createState() => _HeatPickerState();
}

class _HeatPickerState extends State<_HeatPicker> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final cell = widget.cell;
    final spending = [
      for (final day in widget.days)
        if (day != null && day > 0) day,
    ]..sort();
    final picked = _picked;
    return Semantics(
      container: true,
      label: widget.summary,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTapDown: (d) {
              final index =
                  (d.localPosition.dx ~/ cell) * 7 +
                  (d.localPosition.dy ~/ cell);
              if (index < widget.days.length && widget.days[index] != null) {
                glassTick();
                setState(() => _picked = index);
              }
            },
            child: SizedBox(
              height: cell * 7,
              child: _Grow(
                builder: (t) => CustomPaint(
                  painter: _HeatPainter(
                    days: widget.days,
                    sorted: spending,
                    color: kit.colors.primary,
                    empty: kit.colors.outlineVariant.withValues(alpha: 0.35),
                    ring: kit.colors.textPrimary,
                    picked: picked,
                    t: t,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            picked == null ? 'Tap a day for details' : widget.describe(picked),
            style: kit.typography.caption,
          ),
        ],
      ),
    );
  }
}

class _HeatPainter extends CustomPainter {
  const _HeatPainter({
    required this.days,
    required this.sorted,
    required this.color,
    required this.empty,
    required this.ring,
    required this.picked,
    required this.t,
  });

  final List<double?> days;
  final List<double> sorted;
  final Color color;
  final Color empty;
  final Color ring;
  final int? picked;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final weeks = days.length ~/ 7;
    final cell = size.width / weeks;
    for (final (index, value) in days.indexed) {
      if (value == null) continue;
      final week = index ~/ 7;
      final shape = RRect.fromRectAndRadius(
        Rect.fromLTWH(week * cell, index % 7 * cell, cell, cell).deflate(1),
        Radius.circular(cell / 4),
      );
      final quarter = value <= 0
          ? 0
          : 1 + sorted.indexWhere((v) => v >= value) * 4 ~/ sorted.length;
      canvas.drawRRect(
        shape,
        Paint()
          ..color = quarter == 0
              ? empty
              : Color.lerp(
                  empty,
                  color.withValues(alpha: 0.1 + quarter * 0.225),
                  _stagger(t, week, weeks),
                )!,
      );
      if (index == picked) {
        canvas.drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = ring,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeatPainter old) =>
      old.t != t || old.picked != picked || old.days != days;
}

/// Streams from one source on the left to where it ends up on the right.
class FlowChart extends StatelessWidget {
  const FlowChart({
    super.key,
    required this.source,
    required this.ends,
    required this.describe,
  });

  final Color source;
  final List<(double amount, Color color)> ends;
  final Widget Function(int index) describe;

  @override
  Widget build(BuildContext context) {
    final total = ends.fold<double>(0, (sum, end) => sum + end.$1);
    if (total <= 0) return const SizedBox.shrink();
    return Stack(
      children: [
        Positioned.fill(
          child: _Grow(
            builder: (t) => CustomPaint(
              painter: _FlowPainter(
                source: source,
                ends: [
                  for (final (amount, color) in ends) (amount / total, color),
                ],
                t: t,
              ),
            ),
          ),
        ),
        // The text sets the height, so that it never overlaps.
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 112),
          child: Column(
            children: [
              for (var i = 0; i < ends.length; i++)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    heightFactor: 1,
                    child: describe(i),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FlowPainter extends CustomPainter {
  const _FlowPainter({
    required this.source,
    required this.ends,
    required this.t,
  });

  final Color source;
  final List<(double share, Color color)> ends;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 8.0, right = 96.0;
    final row = size.height / ends.length;
    final thick = size.height * 0.7;
    var from = (size.height - thick) / 2;
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTWH(0, 0, left + (right + 8 - left) * t, size.height),
      );
    canvas.drawRRect(
      RRect.fromLTRBR(
        0,
        from,
        left - 2,
        from + thick,
        const Radius.circular(3),
      ),
      Paint()..color = source,
    );
    for (final (index, (share, color)) in ends.indexed) {
      final start = share * thick;
      final end = math.max(2.0, math.min(start, row * 0.8));
      final top = row * (index + 0.5) - end / 2;
      const middle = (left + right) / 2;
      canvas
        ..drawPath(
          Path()
            ..moveTo(left, from)
            ..cubicTo(middle, from, middle, top, right, top)
            ..lineTo(right, top + end)
            ..cubicTo(
              middle,
              top + end,
              middle,
              from + start,
              left,
              from + start,
            )
            ..close(),
          Paint()
            ..shader = LinearGradient(
              colors: [
                source.withValues(alpha: 0.35),
                color.withValues(alpha: 0.6),
              ],
            ).createShader(Offset.zero & const Size(right, 1)),
        )
        ..drawRRect(
          RRect.fromLTRBR(
            right,
            top,
            right + 6,
            top + end,
            const Radius.circular(3),
          ),
          Paint()..color = color,
        );
      from += start;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlowPainter old) => old.t != t || old.ends != ends;
}

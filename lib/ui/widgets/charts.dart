import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

/// Colors that stay apart for color-blind people, in light and in dark. Each is
/// always shown beside a name.
const _light = [
  Color(0xFF257DE0),
  Color(0xFFF47230),
  Color(0xFF00B894),
  Color(0xFFF2A600),
  Color(0xFFEE7FAC),
  Color(0xFF008A17),
  Color(0xFF6A4CE2),
  Color(0xFFEC4647),
];
const _dark = [
  Color(0xFF338CED),
  Color(0xFFE76624),
  Color(0xFF00A888),
  Color(0xFFD28E05),
  Color(0xFFE24D8B),
  Color(0xFF0AAC23),
  Color(0xFF9887EF),
  Color(0xFFEB6263),
];

/// A color for each category in one chart: the person's own choice, or else one
/// that stays with the category from month to month.
Map<String, Color> chartColors(BuildContext context, List<String> ids) {
  final store = Money.of(context);
  final palette = Theme.of(context).brightness == Brightness.dark
      ? _dark
      : _light;
  final places = [
    for (final c in store.categories)
      if (c.parentId == null) c.id,
  ];
  final free = {for (var i = 0; i < palette.length; i++) i};
  return {
    for (final id in ids)
      id:
          categoryColor(context, store.category(id)) ??
          () {
            var i = max(0, places.indexOf(id)) % palette.length;
            while (free.isNotEmpty && !free.contains(i)) {
              i = (i + 1) % palette.length;
            }
            free.remove(i);
            return palette[i];
          }(),
  };
}

class LineSeries {
  const LineSeries(this.values, this.color, {this.filled = false});

  final List<int> values;
  final Color color;

  /// Shades the space under the line, and marks its last point.
  final bool filled;
}

/// Lines over time. Touching the chart reports the nearest point.
class LineChart extends StatefulWidget {
  const LineChart(
    this.series, {
    super.key,
    this.height = 120,
    this.fromZero = true,
    this.ring,
    this.onTouch,
    required this.label,
  });

  final List<LineSeries> series;
  final double height;

  /// Off when only the shape matters, as for a balance.
  final bool fromZero;

  /// What's behind the chart, for the ring around its last point.
  final Color? ring;

  /// Null when the finger lifts.
  final ValueChanged<int?>? onTouch;

  /// What the chart shows, for people who can't see it.
  final String label;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> {
  int? _touched;

  void _touch(double? x, double width) {
    final count = widget.series.map((s) => s.values.length).reduce(max);
    final i = x == null || count < 2
        ? null
        : (x / width * (count - 1)).round().clamp(0, count - 1);
    if (i == _touched) return;
    setState(() => _touched = i);
    widget.onTouch?.call(i);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (e) => _touch(e.localPosition.dx, box.maxWidth),
        onTapUp: (_) => _touch(null, 1),
        onHorizontalDragStart: (e) => _touch(e.localPosition.dx, box.maxWidth),
        onHorizontalDragUpdate: (e) => _touch(e.localPosition.dx, box.maxWidth),
        onHorizontalDragEnd: (_) => _touch(null, 1),
        onHorizontalDragCancel: () => _touch(null, 1),
        child: CustomPaint(
          size: Size(box.maxWidth, widget.height),
          painter: _LinePainter(
            widget.series,
            widget.fromZero,
            _touched,
            widget.ring ?? context.shades.card,
            widget.fromZero ? context.shades.line : null,
          ),
        ),
      ),
    ),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.series, this.fromZero, this.touched, this.ring, this.base);

  final List<LineSeries> series;
  final bool fromZero;
  final int? touched;
  final Color ring;

  /// The color of the ground line, if there is one.
  final Color? base;

  @override
  void paint(Canvas canvas, Size size) {
    final all = series.expand((s) => s.values);
    if (all.isEmpty) return;
    final count = series.map((s) => s.values.length).reduce(max);
    final low = fromZero ? min(0, all.reduce(min)) : all.reduce(min);
    final high = max(all.reduce(max), low + 1);
    // Room for the round ends of the lines and the last point.
    const edge = 6.0;
    final width = size.width - 2 * edge, height = size.height - 2 * edge;
    Offset at(int i, int value) => Offset(
      edge + (count < 2 ? 0 : width * i / (count - 1)),
      edge + height * (1 - (value - low) / (high - low)),
    );

    if (base != null) {
      final y = at(0, max(0, low)).dy + 1;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = base!
          ..strokeWidth = 1,
      );
    }
    for (final s in series) {
      if (s.values.isEmpty) continue;
      final points = [for (final (i, v) in s.values.indexed) at(i, v)];
      final path = Path()..addPolygon(points, false);
      if (s.filled) {
        final area = Path.from(path)
          ..lineTo(points.last.dx, size.height - edge)
          ..lineTo(points.first.dx, size.height - edge)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                s.color.withValues(alpha: .28),
                s.color.withValues(alpha: 0),
              ],
            ).createShader(Offset.zero & size),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = s.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (touched != null) {
      final x = at(touched!, low).dx;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = series.first.color.withValues(alpha: .5)
          ..strokeWidth = 1,
      );
    }
    for (final s in series) {
      final i = touched ?? (s.filled ? s.values.length - 1 : -1);
      if (i < 0 || i >= s.values.length) continue;
      final p = at(i, s.values[i]);
      canvas
        ..drawCircle(p, 6, Paint()..color = ring)
        ..drawCircle(p, 4, Paint()..color = s.color);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.series != series || old.touched != touched || old.ring != ring;
}

/// One column for each stretch of time. Touching one reports it.
class ColumnChart extends StatelessWidget {
  const ColumnChart(
    this.values, {
    super.key,
    required this.selected,
    required this.onSelected,
    required this.label,
    this.color,
    this.height = 110,
  });

  final List<int> values;
  final int? selected;
  final ValueChanged<int> onSelected;
  final String Function(int) label;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final top = values.fold(1, max);
    final fill = color ?? context.shades.moneyOut;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.shades.line)),
      ),
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, v) in values.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  label: label(i),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelected(i),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: values.length > 20 ? 6 : 20,
                        height: v <= 0 ? 0 : max(3, height * v / top),
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: selected == null || selected == i
                              ? fill
                              : fill.withValues(alpha: .4),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(values.length > 20 ? 3 : 4),
                          ),
                        ),
                      ),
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

/// Where the money went, as a ring with the total inside and a row for each
/// category. Small ones are put together.
class SpendingRing extends StatelessWidget {
  const SpendingRing(this.spending, {super.key, required this.onTap});

  /// Category ids and amounts, largest first.
  final Map<String, int> spending;
  final ValueChanged<String> onTap;

  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final total = spending.values.fold(0, (a, b) => a + b);
    // Putting only one away would save no room.
    final some = spending.length > _shown + 1
        ? spending.entries.take(_shown)
        : spending.entries;
    final rest = total - some.fold<int>(0, (sum, e) => sum + e.value);
    final colors = chartColors(context, [for (final e in some) e.key]);
    final quiet = TextStyle(color: context.shades.quiet, fontFeatures: tabular);

    Widget row(Color color, String name, int amount, {String? id}) {
      final share = amount * 100 / total;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: id == null ? null : () => onTap(id),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Text(share < 1 ? '<1%' : '${share.round()}%', style: quiet),
              const SizedBox(width: 10),
              Amount(
                amount,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              SizedBox(
                width: 20,
                child: id == null
                    ? null
                    : Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: context.shades.quiet,
                      ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: 190,
            child: CustomPaint(
              painter: _RingPainter([
                for (final e in some) (e.value / total, colors[e.key]!),
                if (rest > 0) (rest / total, context.shades.fieldLine),
              ]),
              child: Padding(
                padding: const EdgeInsets.all(36),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Spent', style: context.text.bodySmall?.merge(quiet)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Amount(total, style: context.text.titleLarge),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final e in some)
          row(
            colors[e.key]!,
            store.category(e.key)?.name ?? 'Other',
            e.value,
            id: e.key,
          ),
        if (rest > 0)
          row(
            context.shades.fieldLine,
            '${spending.length - some.length} more',
            rest,
          ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.parts);

  final List<(double, Color)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    const thick = 22.0;
    final radius = (size.shortestSide - thick) / 2;
    final around = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    final gap = parts.length < 2 ? 0.0 : 3 / radius;
    var from = -pi / 2;
    for (final (share, color) in parts) {
      final sweep = share * 2 * pi;
      canvas.drawArc(
        around,
        from + gap / 2,
        // A sliver still shows that something is there.
        max(.01, sweep - gap),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = thick,
      );
      from += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.parts != parts;
}

/// The color dot and name of a line in a chart.
class ChartKey extends StatelessWidget {
  const ChartKey(this.color, this.label, {super.key});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 14,
        height: 3,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          label,
          style: context.text.bodySmall?.copyWith(color: context.shades.quiet),
        ),
      ),
    ],
  );
}

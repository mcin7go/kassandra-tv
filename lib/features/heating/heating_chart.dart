import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

/// Temperature buckets plus heating-loop runs for one room and range.
class HeatingSeries {
  final List<Bucket> buckets;
  final List<(DateTime, DateTime)> runs;
  const HeatingSeries(this.buckets, this.runs);

  static Future<HeatingSeries> load(DashboardSource source, String roomId, Range range) async {
    final r = await Future.wait([source.history(roomId, range), source.heatingRuns(roomId, range)]);
    return HeatingSeries(r[0] as List<Bucket>, r[1] as List<(DateTime, DateTime)>);
  }
}

/// 10-foot chart: thick avg line with a soft fill, loop-on bands (tint + bar on the axis),
/// optional dashed target, whole-degree grid and few time labels.
class HeatingChart extends StatelessWidget {
  final HeatingSeries series;
  final Range range;
  final DateTime now;
  final double? target;

  const HeatingChart({super.key, required this.series, required this.range, required this.now, this.target});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return CustomPaint(
      size: Size.infinite,
      painter: HeatingChartPainter(
        series: series,
        start: now.subtract(range.span),
        end: now,
        range: range,
        target: target,
        line: k.accent,
        heat: k.heating,
        grid: const Color(0xFF1C2025),
        axis: k.tertiaryLabel,
        cool: KTv.cool,
      ),
    );
  }
}

class HeatingChartPainter extends CustomPainter {
  final HeatingSeries series;
  final DateTime start, end;
  final Range range;
  final double? target;
  final Color line, heat, grid, axis, cool;

  HeatingChartPainter({
    required this.series,
    required this.start,
    required this.end,
    required this.range,
    required this.target,
    required this.line,
    required this.heat,
    required this.grid,
    required this.axis,
    required this.cool,
  });

  static const _left = 56.0, _right = 16.0, _top = 16.0, _bottom = 40.0;

  /// Whole-degree bounds around the data (and target), at least 3 °C tall.
  static (double, double) bounds(List<Bucket> b, double? target) {
    var lo = b.map((e) => e.avg).reduce(math.min);
    var hi = b.map((e) => e.avg).reduce(math.max);
    if (target != null) {
      lo = math.min(lo, target);
      hi = math.max(hi, target);
    }
    var min = (lo - 0.5).floorToDouble();
    var max = (hi + 0.5).ceilToDouble();
    while (max - min < 3) {
      min -= 1;
      if (max - min < 3) max += 1;
    }
    return (min, max);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final b = series.buckets;
    if (b.isEmpty) return;
    final (min, max) = bounds(b, target);
    final plot = Rect.fromLTRB(_left, _top, size.width - _right, size.height - _bottom);
    final spanMs = end.difference(start).inMilliseconds.toDouble();
    double x(DateTime t) => plot.left + (t.difference(start).inMilliseconds / spanMs).clamp(0.0, 1.0) * plot.width;
    double y(double v) => plot.top + (1 - (v - min) / (max - min)) * plot.height;

    // Heating bands.
    for (final (s, e) in series.runs) {
      if (e.isBefore(start) || s.isAfter(end)) continue;
      final l = x(s), r = math.max(x(e), x(s) + 2);
      canvas.drawRect(Rect.fromLTRB(l, plot.top, r, plot.bottom), Paint()..color = heat.withValues(alpha: 0.10));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(l, plot.bottom - 4, r, plot.bottom), const Radius.circular(2)),
        Paint()..color = heat,
      );
    }

    // Grid + Y labels (every degree, or every 2 when tall).
    final step = (max - min) > 8 ? 2.0 : 1.0;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var v = min; v <= max + 0.001; v += step) {
      canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), gridPaint);
      _text(canvas, '${v.round()}°', Offset(plot.left - 14, y(v)), align: TextAlign.right);
    }

    // X labels at round times (full 6 h, midnights), kept inside the plot.
    for (final (t, label) in ticks(start, end, range)) {
      final tp = _painter(label);
      final cx = x(t).clamp(plot.left + tp.width / 2, plot.right - tp.width / 2);
      tp.paint(canvas, Offset(cx - tp.width / 2, plot.bottom + 22 - tp.height / 2));
    }

    // Target.
    if (target != null) {
      final ty = y(target!);
      final p = Paint()
        ..color = cool.withValues(alpha: 0.7)
        ..strokeWidth = 1.5;
      for (var dx = plot.left; dx < plot.right; dx += 12) {
        canvas.drawLine(Offset(dx, ty), Offset(math.min(dx + 6, plot.right), ty), p);
      }
    }

    // Line + fill.
    final path = Path();
    for (var i = 0; i < b.length; i++) {
      final o = Offset(x(b[i].start), y(b[i].avg));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    final lastX = x(b.last.start), firstX = x(b.first.start);
    final fill = Path.from(path)
      ..lineTo(lastX, plot.bottom)
      ..lineTo(firstX, plot.bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.22), line.withValues(alpha: 0)],
        ).createShader(plot),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
    final lastY = y(b.last.avg);
    canvas.drawCircle(Offset(lastX, lastY), 7.5, Paint()..color = Colors.black);
    canvas.drawCircle(Offset(lastX, lastY), 6, Paint()..color = line);
  }

  /// Round time ticks inside [start, end]: every 6 h for a day, midnights for a week,
  /// every 7th midnight for a month.
  static List<(DateTime, String)> ticks(DateTime start, DateTime end, Range range) {
    String two(int v) => v.toString().padLeft(2, '0');
    final out = <(DateTime, String)>[];
    if (range == Range.day) {
      var t = DateTime(start.year, start.month, start.day, start.hour).add(const Duration(hours: 1));
      while (t.hour % 6 != 0) {
        t = t.add(const Duration(hours: 1));
      }
      for (; !t.isAfter(end); t = t.add(const Duration(hours: 6))) {
        out.add((t, '${two(t.hour)}:00'));
      }
    } else {
      var t = DateTime(start.year, start.month, start.day + 1);
      final every = range == Range.week ? 1 : 7;
      for (; !t.isAfter(end); t = DateTime(t.year, t.month, t.day + every)) {
        out.add((t, range == Range.week ? weekdayShort(t.weekday) : '${two(t.day)}.${two(t.month)}'));
      }
    }
    return out;
  }

  TextPainter _painter(String s) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontFamily: 'Inter', fontSize: 16, color: axis),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas canvas, String s, Offset anchor, {TextAlign align = TextAlign.center}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontFamily: 'Inter', fontSize: 16, color: axis),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => anchor.dx - tp.width,
      TextAlign.left => anchor.dx,
      _ => anchor.dx - tp.width / 2,
    };
    tp.paint(canvas, Offset(dx, anchor.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(HeatingChartPainter old) =>
      old.series != series || old.start != start || old.range != range || old.target != target;
}

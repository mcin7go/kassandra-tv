import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import 'solar_history.dart';

/// Today's power lines in watts: PV / grid / battery.
class SolarPowerChart extends StatelessWidget {
  final List<SolarPoint> pv;
  final List<SolarPoint> grid;
  final List<SolarPoint> batt;
  final DateTime dayStart;
  final DateTime now;

  const SolarPowerChart({
    super.key,
    required this.pv,
    required this.grid,
    required this.batt,
    required this.dayStart,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return CustomPaint(
      size: Size.infinite,
      painter: _SolarPainter(
        pv: pv,
        grid: grid,
        batt: batt,
        start: dayStart,
        end: now.isBefore(dayStart) ? dayStart.add(const Duration(days: 1)) : now,
        pvColor: k.ok,
        gridColor: k.accent,
        battColor: KTv.cool,
        gridLine: const Color(0xFF1C2025),
        axis: k.tertiaryLabel,
        zero: k.secondaryLabel,
      ),
    );
  }
}

class _SolarPainter extends CustomPainter {
  final List<SolarPoint> pv, grid, batt;
  final DateTime start, end;
  final Color pvColor, gridColor, battColor, gridLine, axis, zero;

  _SolarPainter({
    required this.pv,
    required this.grid,
    required this.batt,
    required this.start,
    required this.end,
    required this.pvColor,
    required this.gridColor,
    required this.battColor,
    required this.gridLine,
    required this.axis,
    required this.zero,
  });

  static const _left = 64.0, _right = 16.0, _top = 16.0, _bottom = 44.0;

  @override
  void paint(Canvas canvas, Size size) {
    final all = [...pv, ...grid, ...batt];
    if (all.isEmpty) return;

    var lo = all.map((e) => e.watts).reduce(math.min);
    var hi = all.map((e) => e.watts).reduce(math.max);
    if (lo > 0) lo = 0;
    if (hi < 0) hi = 0;
    if ((hi - lo).abs() < 100) {
      hi = lo + 500;
    }
    final pad = (hi - lo) * 0.08;
    lo -= pad;
    hi += pad;

    final plot = Rect.fromLTRB(_left, _top, size.width - _right, size.height - _bottom);
    final spanMs = math.max(end.difference(start).inMilliseconds, 1).toDouble();
    double x(DateTime t) => plot.left + (t.difference(start).inMilliseconds / spanMs).clamp(0.0, 1.0) * plot.width;
    double y(double v) => plot.top + (1 - (v - lo) / (hi - lo)) * plot.height;

    final gPaint = Paint()
      ..color = gridLine
      ..strokeWidth = 1;
    final steps = _ySteps(lo, hi);
    for (final v in steps) {
      canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), gPaint);
      _text(canvas, _fmtW(v), Offset(plot.left - 10, y(v)), align: TextAlign.right);
    }

    // Zero line.
    if (lo < 0 && hi > 0) {
      canvas.drawLine(
        Offset(plot.left, y(0)),
        Offset(plot.right, y(0)),
        Paint()
          ..color = zero.withValues(alpha: 0.55)
          ..strokeWidth = 1.5,
      );
    }

    for (final (t, label) in _xTicks(start, end)) {
      final tp = _painter(label);
      final cx = x(t).clamp(plot.left + tp.width / 2, plot.right - tp.width / 2);
      tp.paint(canvas, Offset(cx - tp.width / 2, plot.bottom + 18 - tp.height / 2));
    }

    _line(canvas, plot, pv, pvColor, x, y);
    _line(canvas, plot, grid, gridColor, x, y);
    _line(canvas, plot, batt, battColor, x, y);
  }

  void _line(
    Canvas canvas,
    Rect plot,
    List<SolarPoint> pts,
    Color color,
    double Function(DateTime) x,
    double Function(double) y,
  ) {
    if (pts.isEmpty) return;
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = Offset(x(pts[i].at), y(pts[i].watts));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    final last = pts.last;
    canvas.drawCircle(Offset(x(last.at), y(last.watts)), 5, Paint()..color = color);
  }

  static List<double> _ySteps(double lo, double hi) {
    final span = hi - lo;
    final rough = span / 4;
    final mag = math.pow(10, (math.log(rough.abs()) / math.ln10).floor()).toDouble();
    var step = mag;
    if (rough / mag > 5) {
      step = mag * 5;
    } else if (rough / mag > 2) {
      step = mag * 2;
    }
    final first = (lo / step).ceil() * step;
    final out = <double>[];
    for (var v = first; v <= hi + 0.001; v += step) {
      out.add(v);
    }
    return out;
  }

  static String _fmtW(double v) {
    final a = v.abs();
    if (a >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
    return v.round().toString();
  }

  static List<(DateTime, String)> _xTicks(DateTime start, DateTime end) {
    String two(int v) => v.toString().padLeft(2, '0');
    final out = <(DateTime, String)>[];
    var t = DateTime(start.year, start.month, start.day, ((start.hour ~/ 3) + 1) * 3);
    if (t.isBefore(start)) t = t.add(const Duration(hours: 3));
    for (; !t.isAfter(end); t = t.add(const Duration(hours: 3))) {
      out.add((t, '${two(t.hour)}:00'));
    }
    return out;
  }

  TextPainter _painter(String s) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontFamily: 'Inter', fontSize: 15, color: axis),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas canvas, String s, Offset anchor, {TextAlign align = TextAlign.center}) {
    final tp = _painter(s);
    final dx = switch (align) {
      TextAlign.right => anchor.dx - tp.width,
      TextAlign.left => anchor.dx,
      _ => anchor.dx - tp.width / 2,
    };
    tp.paint(canvas, Offset(dx, anchor.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(_SolarPainter old) =>
      old.pv != pv || old.grid != grid || old.batt != batt || old.start != start || old.end != end;
}

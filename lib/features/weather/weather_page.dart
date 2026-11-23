import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../ha_panel.dart';
import 'weather_api.dart';

/// Pogoda: outdoor temperature from the Vaillant sensor (big), current conditions from met.no,
/// next 24 h (temperature line + rain bars) and 6 days ahead.
class WeatherPage extends StatefulWidget {
  final HaReader? ha;
  final WeatherApi? api;
  final DateTime Function()? clock;

  const WeatherPage({super.key, required this.ha, this.api, this.clock});

  @override
  State<WeatherPage> createState() => _WeatherPageState();
}

class _WeatherPageState extends State<WeatherPage> {
  WeatherApi? _api;
  List<Forecast> _daily = const [];
  List<Forecast> _hourly = const [];
  String? _error;
  bool _loading = true;
  Timer? _timer;
  String? _entityId;

  @override
  void initState() {
    super.initState();
    final ha = widget.ha;
    _api = widget.api ?? (ha == null ? null : WeatherApi(ha.config));
    ha?.addListener(_onHa);
    _onHa();
    _timer = Timer.periodic(const Duration(minutes: 30), (_) => _load());
  }

  void _onHa() {
    if (_entityId != null) return;
    final w = weatherEntity(widget.ha);
    if (w == null) return;
    _entityId = w.id;
    _load();
  }

  Future<void> _load() async {
    final api = _api, id = _entityId;
    if (api == null || id == null) return;
    try {
      final r = await Future.wait([api.forecast(id, 'daily'), api.forecast(id, 'hourly')]);
      if (!mounted) return;
      setState(() {
        _daily = r[0];
        _hourly = r[1];
        _error = null;
        _loading = false;
      });
    } on HaFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.ha?.removeListener(_onHa);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => haLoadingOr(widget.ha, (ha) => _body(context, ha));

  Widget _body(BuildContext context, HaReader ha) {
    final now = (widget.clock ?? DateTime.now)();
    final w = weatherEntity(ha);
    final next24 = _hourly
        .where((f) => !f.at.isBefore(DateTime(now.year, now.month, now.day, now.hour)))
        .take(24)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 360,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 700, child: _current(context, ha, w)),
              const SizedBox(width: KTv.section),
              Expanded(
                child: TvCard(
                  title: tr('Najbliższe 24 godziny'),
                  aside: forecastSource(w),
                  padding: const EdgeInsets.fromLTRB(28, 22, 28, 12),
                  child: next24.isEmpty ? _empty(context) : HourlyChart(hours: next24),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: KTv.section),
        Expanded(
          child: _daily.isEmpty
              ? TvCard(child: _empty(context))
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < _daily.length && i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: KTv.gap),
                      Expanded(child: _day(context, _daily[i], now, i == 0)),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _empty(BuildContext context) => Center(
    child: Text(
      _entityId == null
          ? tr('Brak encji pogody w HA')
          : (_loading ? tr('Wczytywanie prognozy…') : (_error ?? tr('Brak prognozy'))),
      style: context.text.bodyMedium,
    ),
  );

  Widget _current(BuildContext context, HaReader ha, HaEntity? w) {
    final k = context.k;
    final t = context.text;
    final out = outdoorTemp(ha);
    final avg = double.tryParse(ha.e(kOutdoorAverage)?.state ?? '');
    final a = w?.attributes ?? const {};
    final cond = w?.state ?? '';
    final metTemp = (a['temperature'] as num?)?.toDouble();
    final today = _daily.firstOrNull;
    return TvCard(
      title: tr('Na zewnątrz'),
      aside: out == null ? forecastSource(w) : outdoorSource(out.$2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TvValue(
                out != null ? dec(out.$1) : (metTemp != null ? dec(metTemp) : '—'),
                unit: '°C',
                style: t.displayLarge,
                color: out != null && out.$1 <= 0 ? KTv.cool : k.label,
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Icon(conditionIcon(cond), size: 64, color: conditionColor(cond, k)),
                    const SizedBox(height: 6),
                    Text(conditionPl(cond), style: t.titleLarge),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (avg != null)
                '${kOutdoorAverage!.contains('ebusd') ? tr('średnia Vaillant') : tr('średnia')} ${dec(avg)} °C',
              if (metTemp != null && out != null) '${forecastSource(w)} ${dec(metTemp)} °C',
              if (today?.temp != null && today?.low != null)
                tr('dziś {dec}…{x0} °C', {'dec': dec(today!.low!, 0), 'x0': dec(today.temp!, 0)}),
            ].join(' · '),
            style: t.bodyMedium,
          ),
          const Spacer(),
          Row(
            children: [
              _fact(
                context,
                Icons.water_drop_outlined,
                tr('Wilgotność'),
                a['humidity'] == null ? '—' : '${(a['humidity'] as num).round()} %',
              ),
              _fact(
                context,
                Icons.air,
                tr('Wiatr'),
                a['wind_speed'] == null
                    ? '—'
                    : '${(a['wind_speed'] as num).round()} km/h ${windDirPl(a['wind_bearing'] as num?)}',
                sub: a['wind_gust_speed'] == null
                    ? null
                    : tr('porywy {gust}', {'gust': (a['wind_gust_speed'] as num).round()}),
              ),
              _fact(
                context,
                Icons.speed_outlined,
                tr('Ciśnienie'),
                a['pressure'] == null ? '—' : '${(a['pressure'] as num).round()} hPa',
              ),
              _fact(
                context,
                Icons.umbrella_outlined,
                tr('Opady dziś'),
                today?.precipitation == null ? '—' : '${dec(today!.precipitation!)} mm',
                sub: today?.precipitationChance == null ? null : '${today!.precipitationChance!.round()} %',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fact(BuildContext context, IconData icon, String label, String value, {String? sub}) {
    final t = context.text;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: KTv.icon, color: context.k.secondaryLabel),
              const SizedBox(width: 6),
              Text(label, style: t.labelMedium),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: t.titleMedium),
          if (sub != null) Text(sub, style: t.labelSmall),
        ],
      ),
    );
  }

  Widget _day(BuildContext context, Forecast f, DateTime now, bool first) {
    final k = context.k;
    final t = context.text;
    final day = DateTime(f.at.year, f.at.month, f.at.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = day.difference(today).inDays;
    final label = diff == 0
        ? tr('Dziś')
        : diff == 1
        ? tr('Jutro')
        : weekdayLong(f.at.weekday);
    return TvCard(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.titleLarge?.copyWith(color: first ? k.label : null)),
          Text('${f.at.day}.${f.at.month.toString().padLeft(2, '0')}', style: t.labelMedium),
          const Spacer(),
          Icon(conditionIcon(f.condition), size: 56, color: conditionColor(f.condition, k)),
          const SizedBox(height: 8),
          Text(conditionPl(f.condition), style: t.bodyMedium, maxLines: 2),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(f.temp == null ? '—' : '${f.temp!.round()}°', style: t.displaySmall),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  f.low == null ? '' : '${f.low!.round()}°',
                  style: t.titleLarge?.copyWith(color: k.secondaryLabel),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.umbrella_outlined, size: 16, color: KTv.cool),
              const SizedBox(width: 6),
              Text(
                [
                  f.precipitation == null ? '—' : '${dec(f.precipitation!)} mm',
                  if (f.precipitationChance != null) '${f.precipitationChance!.round()} %',
                ].join(' · '),
                style: t.labelMedium,
              ),
            ],
          ),
          SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.air, size: 16, color: k.secondaryLabel),
              SizedBox(width: 6),
              Text(f.wind == null ? '—' : '${f.wind!.round()} km/h', style: t.labelMedium),
            ],
          ),
        ],
      ),
    );
  }
}

/// Next hours: temperature line with labels, rain bars (mm) underneath, hour ticks every 3 h.
class HourlyChart extends StatelessWidget {
  final List<Forecast> hours;
  const HourlyChart({super.key, required this.hours});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: _HourlyPainter(hours, context.k));
}

class _HourlyPainter extends CustomPainter {
  final List<Forecast> h;
  final KColors k;
  _HourlyPainter(this.h, this.k);

  @override
  void paint(Canvas canvas, Size size) {
    if (h.isEmpty) return;
    const top = 30.0, bottom = 30.0, rainH = 50.0;
    final plot = Rect.fromLTRB(8, top, size.width - 8, size.height - bottom);
    final temps = [for (final f in h) f.temp ?? 0];
    final lo = temps.reduce(math.min), hi = temps.reduce(math.max);
    final span = math.max(hi - lo, 3.0);
    final mid = (hi + lo) / 2;
    final tLo = mid - span / 2, tHi = mid + span / 2;
    final lineTop = plot.top, lineBottom = plot.bottom - rainH - 16;
    final slot = plot.width / h.length;
    double x(int i) => plot.left + slot * (i + 0.5);
    double y(double v) => lineBottom - (v - tLo) / (tHi - tLo) * (lineBottom - lineTop);

    // Rain bars (scale: 5 mm/h fills the band).
    for (var i = 0; i < h.length; i++) {
      final mm = h[i].precipitation ?? 0;
      if (mm <= 0) continue;
      final bh = math.min(mm / 5, 1) * rainH;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x(i) - slot * 0.3, plot.bottom - bh, slot * 0.6, bh),
          const Radius.circular(3),
        ),
        Paint()..color = KTv.cool.withValues(alpha: 0.55),
      );
    }
    canvas.drawLine(Offset(plot.left, plot.bottom), Offset(plot.right, plot.bottom), Paint()..color = k.separator);

    final path = Path();
    for (var i = 0; i < h.length; i++) {
      final p = Offset(x(i), y(temps[i]));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = k.warning
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < h.length; i++) {
      if (i % 3 != 0) continue;
      final p = Offset(x(i), y(temps[i]));
      canvas.drawCircle(p, 4, Paint()..color = k.warning);
      _text(canvas, '${temps[i].round()}°', Offset(p.dx, p.dy - 16), k.label);
      _text(canvas, '${h[i].at.hour.toString().padLeft(2, '0')}:00', Offset(p.dx, plot.bottom + 16), k.tertiaryLabel);
      final mm = h[i].precipitation ?? 0;
      if (mm > 0) _text(canvas, dec(mm), Offset(p.dx, plot.bottom - rainH - 6), KTv.cool);
    }
  }

  void _text(Canvas canvas, String s, Offset c, Color color, [double size = 16]) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontFamily: 'Inter', fontSize: size, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(c.dx - tp.width / 2, c.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(_HourlyPainter old) => old.h != h;
}

/// Header chip: weather icon + Vaillant outdoor temperature (met.no if the sensor is down).
class OutdoorBadge extends StatelessWidget {
  final HaReader? ha;
  const OutdoorBadge({super.key, required this.ha});

  @override
  Widget build(BuildContext context) {
    final reader = ha;
    if (reader == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: reader,
      builder: (context, _) {
        final w = weatherEntity(reader);
        final out = outdoorTemp(reader)?.$1 ?? (w?.attributes['temperature'] as num?)?.toDouble();
        if (w == null && out == null) return const SizedBox.shrink();
        final cond = w?.state ?? '';
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (w != null) Icon(conditionIcon(cond), size: 26, color: conditionColor(cond, context.k)),
            const SizedBox(width: 8),
            Text(out == null ? '—' : '${dec(out)} °C', style: context.text.titleLarge),
          ],
        );
      },
    );
  }
}

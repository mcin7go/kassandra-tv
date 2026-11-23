import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../ha_panel.dart';
import 'water_history.dart';

/// Zużycie wody (wodomierz z HA): today / month / flow / meter KPIs,
/// usage bars (today by hour, or the last 14 days) and meter + leak status.
class WaterPage extends StatefulWidget {
  final HaReader? ha;
  final WaterHistory? history;
  final DateTime Function()? clock;

  const WaterPage({super.key, required this.ha, this.history, this.clock});

  @override
  State<WaterPage> createState() => _WaterPageState();
}

enum WaterRange { today, days }

class _WaterPageState extends State<WaterPage> {
  WaterHistory? _history;
  Timer? _timer;
  WaterRange _range = WaterRange.days;

  @override
  void initState() {
    super.initState();
    final ha = widget.ha;
    _history = widget.history ?? (ha == null ? null : WaterHistory(ha.config, clock: widget.clock));
    _load();
    _timer = Timer.periodic(const Duration(minutes: 10), (_) => _load());
  }

  Future<void> _load() async {
    await _history?.refresh();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => haLoadingOr(widget.ha, (ha) => _body(context, ha));

  Widget _body(BuildContext context, HaReader ha) {
    final k = context.k;
    final now = (widget.clock ?? DateTime.now)();
    final h = _history;
    final samples = h?.samples ?? const <MeterSample>[];

    final todayL = double.tryParse(ha.e(WaterIds.today)?.state ?? '');
    final days = usageBuckets(samples, coveredStarts(dayStarts(now, WaterHistory.days), samples), now);
    if (todayL != null && days.isNotEmpty) days[days.length - 1] = WaterBucket(days.last.start, todayL);
    final hours = usageBuckets(samples, coveredStarts(hourStarts(now), samples), now);
    final past = days.length < 2
        ? <WaterBucket>[]
        : days.sublist(0, days.length - 1).where((b) => b.litres > 0).toList();
    final avg = past.isEmpty ? null : past.map((b) => b.litres).reduce((a, b) => a + b) / past.length;

    final running = ha.on(WaterIds.running);
    final flow = double.tryParse(ha.e(WaterIds.flow)?.state ?? '');
    final monthL = double.tryParse(ha.e(WaterIds.month)?.state ?? '');
    final alarms = ha.text(WaterIds.alarms);
    final leak = ha.on(WaterIds.leakLaundry);
    final leakKnown = ha.available(WaterIds.leakLaundry);
    // The meter integration reports „no alarm” in its own words (Polish template: „brak”).
    final alarmsOk = const {'brak', 'none', 'ok', 'no', '0', 'false', 'off'}.contains(alarms.trim().toLowerCase());
    final problem = leak || (alarms != '—' && !alarmsOk);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TvKpi(
                icon: Icons.water_drop_outlined,
                label: tr('Dziś'),
                value: todayL == null ? '—' : _int(todayL),
                unit: 'L',
                color: KTv.cool,
                sub: avg == null
                    ? null
                    : tr('średnio {_int} L / dzień ({length} dni)', {'_int': _int(avg), 'length': past.length}),
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.calendar_month_outlined,
                label: tr('Ten miesiąc'),
                value: monthL == null ? '—' : _m3(monthL / 1000),
                unit: 'm³',
                sub: monthL == null ? null : '${_int(monthL)} L',
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.speed_outlined,
                label: tr('Przepływ teraz'),
                value: flow == null ? '—' : _int(flow),
                unit: 'L/h',
                color: running ? KTv.cool : null,
                sub: running ? tr('woda leci') : tr('woda nie leci'),
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.av_timer_outlined,
                label: tr('Licznik'),
                value: ha.num(WaterIds.meter, digits: 3),
                unit: 'm³',
                sub: tr('stan wodomierza'),
              ),
            ),
          ],
        ),
        const SizedBox(height: KTv.section),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: TvCard(
                  padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          TvSectionTitle(
                            _range == WaterRange.today
                                ? tr('Zużycie dziś · godzinowo')
                                : tr('Zużycie · ostatnie {length} dni', {'length': days.length}),
                          ),
                          const Spacer(),
                          _Pill(
                            label: tr('Godzinowo'),
                            active: _range == WaterRange.today,
                            autofocus: false,
                            onPressed: () => setState(() => _range = WaterRange.today),
                          ),
                          const SizedBox(width: 6),
                          _Pill(
                            label: tr('Dziennie'),
                            active: _range == WaterRange.days,
                            autofocus: true,
                            onPressed: () => setState(() => _range = WaterRange.days),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: samples.isEmpty
                            ? Center(
                                child: Text(
                                  h == null || h.loading
                                      ? tr('Wczytywanie historii…')
                                      : (h.error ?? tr('Brak historii')),
                                  style: context.text.bodyMedium,
                                ),
                              )
                            : WaterChart(
                                buckets: _range == WaterRange.today ? hours : days,
                                range: _range,
                                average: _range == WaterRange.days ? avg : null,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              SizedBox(
                width: 460,
                child: TvCard(
                  title: tr('Stan'),
                  child: Column(
                    children: [
                      _status(
                        context,
                        Icons.water_drop_outlined,
                        tr('Woda'),
                        running ? 'leci' : tr('nie leci'),
                        running ? KTv.cool : k.ok,
                      ),
                      _status(
                        context,
                        Icons.notifications_none,
                        tr('Alarmy wodomierza'),
                        alarmsOk ? tr('brak') : alarms,
                        alarmsOk ? k.ok : (alarms == '—' ? k.neutral : k.warning),
                      ),
                      _status(
                        context,
                        Icons.warning_amber_rounded,
                        tr('Zalanie · {where}', {'where': ha.e(WaterIds.leakLaundry)?.name ?? tr('czujnik')}),
                        !leakKnown ? '—' : (leak ? tr('WODA!') : tr('sucho')),
                        !leakKnown ? k.neutral : (leak ? k.danger : k.ok),
                      ),
                      _status(
                        context,
                        Icons.battery_std_outlined,
                        tr('Bateria wodomierza'),
                        tr('{x0} lat', {'x0': ha.num(WaterIds.battery, digits: 1)}),
                        k.secondaryLabel,
                      ),
                      _status(context, Icons.wifi, tr('Sygnał'), '${ha.num(WaterIds.rssi)} dBm', k.secondaryLabel),
                      if (problem) ...[
                        const SizedBox(height: 8),
                        TvBadge(icon: Icons.warning_amber_rounded, text: tr('Sprawdź instalację'), color: k.danger),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _status(BuildContext context, IconData icon, String label, String value, Color color) {
    final t = context.text;
    return Container(
      height: 64,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.k.separator)),
      ),
      child: Row(
        children: [
          Icon(icon, size: KTv.icon, color: context.k.secondaryLabel),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: t.bodyLarge)),
          TvDot(color),
          const SizedBox(width: 10),
          Text(value, style: t.titleMedium?.copyWith(color: color == context.k.secondaryLabel ? null : color)),
        ],
      ),
    );
  }
}

String _int(double v) {
  final s = v.round().toString();
  // 6378 → "6 378" (Polish thousands separator).
  return s.length > 3 ? '${s.substring(0, s.length - 3)} ${s.substring(s.length - 3)}' : s;
}

String _m3(double v) => v.toStringAsFixed(2).replaceAll('.', I18n.decimal);

class _Pill extends StatelessWidget {
  final String label;
  final bool active;
  final bool autofocus;
  final VoidCallback onPressed;
  const _Pill({required this.label, required this.active, required this.autofocus, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return TvFocusable(
      radius: 999,
      autofocus: autofocus,
      color: active ? const Color(0xFF262B31) : k.cardElevated,
      borderColor: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      onPressed: onPressed,
      child: Text(label, style: context.text.labelMedium?.copyWith(color: active ? k.label : k.secondaryLabel)),
    );
  }
}

/// Usage bars: litres per day (value on top of each bar, dashed average) or per hour.
class WaterChart extends StatelessWidget {
  final List<WaterBucket> buckets;
  final WaterRange range;
  final double? average;
  const WaterChart({super.key, required this.buckets, required this.range, this.average});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.infinite, painter: _WaterPainter(buckets, range, average, context.k));
}

class _WaterPainter extends CustomPainter {
  final List<WaterBucket> b;
  final WaterRange range;
  final double? average;
  final KColors k;
  _WaterPainter(this.b, this.range, this.average, this.k);

  @override
  void paint(Canvas canvas, Size size) {
    if (b.isEmpty) return;
    const top = 30.0, bottom = 34.0, left = 8.0, right = 8.0;
    final plot = Rect.fromLTRB(left, top, size.width - right, size.height - bottom);
    final peak = math.max(b.map((e) => e.litres).reduce(math.max), average ?? 0);
    final max = peak <= 0 ? 1.0 : peak * 1.1;
    final slot = plot.width / b.length;
    final barW = math.min(slot * 0.62, 72.0);
    double y(double v) => plot.bottom - v / max * plot.height;

    canvas.drawLine(plot.bottomLeft, plot.bottomRight, Paint()..color = k.separator);

    final daily = range == WaterRange.days;
    for (var i = 0; i < b.length; i++) {
      final cx = plot.left + slot * (i + 0.5);
      final last = i == b.length - 1;
      final v = b[i].litres;
      final r = RRect.fromRectAndCorners(
        Rect.fromLTRB(cx - barW / 2, y(v), cx + barW / 2, plot.bottom),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(r, Paint()..color = last ? KTv.cool : KTv.cool.withValues(alpha: 0.45));

      final t = b[i].start;
      if (daily || t.hour % 3 == 0) {
        final label = daily ? '${weekdayShort(t.weekday)} ${t.day}' : '${t.hour.toString().padLeft(2, '0')}:00';
        _text(canvas, label, Offset(cx, plot.bottom + 18), last ? k.label : k.tertiaryLabel);
      }
      if ((daily || v == peak) && v > 0) {
        _text(canvas, v.round().toString(), Offset(cx, y(v) - 14), last ? k.label : k.secondaryLabel);
      }
    }

    if (average != null) {
      final ay = y(average!);
      final p = Paint()
        ..color = k.secondaryLabel.withValues(alpha: 0.7)
        ..strokeWidth = 1.5;
      for (var x = plot.left; x < plot.right; x += 12) {
        canvas.drawLine(Offset(x, ay), Offset(math.min(x + 6, plot.right), ay), p);
      }
    }
  }

  void _text(Canvas canvas, String s, Offset c, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontFamily: 'Inter', fontSize: 16, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(c.dx - tp.width / 2, c.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(_WaterPainter old) => old.b != b || old.range != range || old.average != average;
}

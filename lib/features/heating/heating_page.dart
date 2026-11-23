import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import 'heating_chart.dart';
import 'setpoint_control.dart';

/// Ogrzewanie (docs/preview/ogrzewanie.html): room list on the left (focus = select),
/// room detail with stats and a temperature chart with heating-loop bands on the right.
class HeatingPage extends StatefulWidget {
  final DashboardController controller;

  /// Optional room setpoint (e.g. HA `climate` target); shown as a stat and a dashed line.
  final double? Function(RoomSummary room)? target;

  /// Room thermostat; with [onSetTarget] the room detail gets − / + setpoint buttons.
  final Thermostat? Function(RoomSummary room)? thermostat;
  final Future<void> Function(String entityId, double value)? onSetTarget;

  const HeatingPage({super.key, required this.controller, this.target, this.thermostat, this.onSetTarget});

  @override
  State<HeatingPage> createState() => _HeatingPageState();
}

class _HeatingPageState extends State<HeatingPage> {
  String? _roomId;
  Range _range = Range.day;
  Future<HeatingSeries>? _series;
  String? _seriesKey;

  DashboardController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final snap = c.snapshot;
        if (snap == null) {
          return Center(
            child: c.error != null
                ? Text(c.error!, style: context.text.titleMedium)
                : CircularProgressIndicator(color: context.k.accent),
          );
        }
        final room = _selected(snap);
        _load(room);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 500, child: _list(context, snap, room)),
            const SizedBox(width: KTv.section),
            Expanded(child: _detail(context, snap, room)),
          ],
        );
      },
    );
  }

  RoomSummary _selected(HomeSnapshot snap) {
    final byId = snap.rooms.where((r) => r.roomId == _roomId);
    if (byId.isNotEmpty) return byId.first;
    return snap.rooms.firstWhere(
      (r) => r.heating == LoopState.on && r.temperature.quality == Quality.fresh,
      orElse: () => snap.rooms.first,
    );
  }

  void _load(RoomSummary room) {
    final key = '${room.roomId}/${_range.name}';
    if (key == _seriesKey) return;
    _seriesKey = key;
    _series = HeatingSeries.load(c.source, room.roomId, _range);
  }

  Widget _list(BuildContext context, HomeSnapshot snap, RoomSummary selected) {
    final k = context.k;
    final t = context.text;
    return TvCard(
      title: tr('Pokoje'),
      // Relay labels only exist in houses that named them (home.json `label`).
      aside: snap.rooms.any((r) => r.heatingLabel != null) ? tr('obieg') : null,
      padding: const EdgeInsets.fromLTRB(14, 24, 14, 18),
      child: Column(
        children: [
          for (final r in snap.rooms) ...[
            TvFocusable(
              autofocus: r.roomId == selected.roomId,
              height: 64,
              color: r.roomId == selected.roomId ? k.cardElevated : Colors.transparent,
              borderColor: r.roomId == selected.roomId ? k.separator : Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              onFocusChange: (f) {
                if (f && _roomId != r.roomId) setState(() => _roomId = r.roomId);
              },
              child: Row(
                children: [
                  TvDot(_dot(k, r)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(r.name, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Text(
                    r.temperature.value == null ? '—' : '${_num(r.temperature.value!)}°',
                    style: t.titleLarge?.copyWith(
                      fontWeight: FontWeight.w400,
                      color: r.temperature.quality == Quality.fresh ? k.label : k.tertiaryLabel,
                    ),
                  ),
                  SizedBox(
                    width: 62,
                    child: Text(
                      r.heatingLabel ?? '',
                      textAlign: TextAlign.right,
                      style: t.labelSmall?.copyWith(
                        fontSize: 16,
                        color: r.heating == LoopState.on ? k.heating : k.tertiaryLabel,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 0),
          ],
        ],
      ),
    );
  }

  Color _dot(KColors k, RoomSummary r) {
    if (r.status == KStatus.stale || r.status == KStatus.offline || r.heatingOnStaleSensor) return k.warning;
    if (r.heating == LoopState.on) return k.heating;
    if (r.status == KStatus.unknown) return k.neutral;
    return k.ok;
  }

  Widget _detail(BuildContext context, HomeSnapshot snap, RoomSummary room) {
    final k = context.k;
    final t = context.text;
    final floor = snap.floors.where((f) => f.id == room.floorId).map((f) => f.name).firstOrNull;
    final temp = room.temperature;
    final fresh = temp.quality == Quality.fresh;
    final thermo = widget.thermostat?.call(room);
    final target = thermo?.target ?? widget.target?.call(room);
    final control = thermo != null && widget.onSetTarget != null;
    final now = snap.evaluatedAt;
    final meta = [
      if (room.trend != null) _trend(room.trend!),
      if (room.humidity.value != null && fresh) tr('wilgotność {x0}%', {'x0': room.humidity.value!.round()}),
      temp.at == null ? tr('brak odczytu') : agoPl(temp.at, now),
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TvCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                floor == null ? room.name : '${room.name} · $floor',
                style: t.titleMedium?.copyWith(color: k.secondaryLabel, fontWeight: FontWeight.w400, fontSize: 22),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  TvValue(
                    temp.value == null ? '—' : _num(temp.value!),
                    unit: '°C',
                    style: t.displayLarge,
                    color: fresh ? k.label : k.tertiaryLabel,
                  ),
                  const SizedBox(width: 40),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (room.heatingOnStaleSensor)
                          TvBadge(
                            icon: Icons.warning_amber_rounded,
                            text: room.heatingLabel == null
                                ? tr('Grzeje, a czujnik milczy')
                                : tr('Grzeje, a czujnik milczy · obieg {heatingLabel}', {
                                    'heatingLabel': room.heatingLabel,
                                  }),
                            color: k.warning,
                          )
                        else if (room.heating == LoopState.on)
                          TvBadge(
                            icon: Icons.local_fire_department_outlined,
                            text: room.heatingLabel == null
                                ? tr('Grzeje')
                                : tr('Grzeje · obieg {heatingLabel}', {'heatingLabel': room.heatingLabel}),
                            color: k.heating,
                          )
                        else
                          TvBadge(
                            text: room.heatingLabel == null
                                ? tr('Nie grzeje')
                                : tr('Obieg {heatingLabel} wyłączony', {'heatingLabel': room.heatingLabel}),
                            color: k.secondaryLabel,
                          ),
                        const SizedBox(height: 12),
                        Text(meta, style: t.bodyMedium),
                      ],
                    ),
                  ),
                  if (control) ...[
                    const Spacer(),
                    SetpointControl(key: ValueKey(thermo.entityId), thermostat: thermo, onSet: widget.onSetTarget!),
                  ],
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  _stat(context, tr('Min 24 h'), room.min24 == null ? '—' : '${_num(room.min24!)} °C'),
                  const SizedBox(width: 14),
                  _stat(context, tr('Max 24 h'), room.max24 == null ? '—' : '${_num(room.max24!)} °C'),
                  const SizedBox(width: 14),
                  _stat(
                    context,
                    tr('Ogrzewanie 24 h'),
                    '${_num(room.heatingHours24)} h',
                    color: room.heatingHours24 > 0 ? k.heating : null,
                  ),
                  const SizedBox(width: 14),
                  if (widget.target != null && !control)
                    _stat(context, tr('Cel (HA climate)'), target == null ? '—' : '${_num(target)} °C', color: KTv.cool)
                  else
                    _stat(
                      context,
                      tr('Wilgotność'),
                      room.humidity.value == null || !fresh ? '—' : '${room.humidity.value!.round()} %',
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Expanded(
          child: TvCard(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _legend(context, k.accent, tr('temperatura')),
                    const SizedBox(width: 22),
                    _legend(context, k.heating, tr('obieg grzeje')),
                    if (target != null) ...[const SizedBox(width: 22), _legend(context, KTv.cool, tr('cel'))],
                    const Spacer(),
                    for (final r in Range.values) ...[
                      _RangePill(label: r.label, active: r == _range, onPressed: () => setState(() => _range = r)),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: FutureBuilder<HeatingSeries>(
                    future: _series,
                    builder: (context, s) {
                      if (s.hasError) {
                        return Center(child: Text(tr('Nie udało się pobrać historii.'), style: t.bodyMedium));
                      }
                      final data = s.data;
                      if (data == null) return const SizedBox.shrink();
                      if (data.buckets.isEmpty) {
                        return Center(child: Text(tr('Brak odczytów czujnika w tym okresie.'), style: t.bodyMedium));
                      }
                      return HeatingChart(series: data, range: _range, now: c.clock(), target: target);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(BuildContext context, String label, String value, {Color? color}) {
    final k = context.k;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(color: k.cardElevated, borderRadius: BorderRadius.circular(KTv.radiusSm)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: context.text.labelMedium),
            const SizedBox(height: 6),
            Text(value, style: context.text.headlineMedium?.copyWith(color: color)),
          ],
        ),
      ),
    );
  }

  Widget _legend(BuildContext context, Color color, String text) => Row(
    children: [
      Container(
        width: 18,
        height: 3,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 8),
      Text(text, style: context.text.labelMedium),
    ],
  );

  static String _trend(Trend t) => switch (t) {
    Trend.rising => tr('↑ rośnie'),
    Trend.falling => tr('↓ spada'),
    Trend.steady => tr('→ stabilnie'),
  };
}

String _num(double v) => v.toStringAsFixed(1).replaceAll('.', I18n.decimal);

class _RangePill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onPressed;
  const _RangePill({required this.label, required this.active, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return TvFocusable(
      radius: 999,
      color: active ? const Color(0xFF262B31) : k.cardElevated,
      borderColor: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      onPressed: onPressed,
      child: Text(label, style: context.text.labelMedium?.copyWith(color: active ? k.label : k.secondaryLabel)),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../ha_panel.dart';
import 'solar_chart.dart';
import 'solar_history.dart';
import 'solar_ids.dart';

/// Solar panel: live watts, today's power chart, inverter / strings / grid metrics.
class SolarPage extends StatefulWidget {
  final HaReader? ha;

  const SolarPage({super.key, required this.ha});

  @override
  State<SolarPage> createState() => _SolarPageState();
}

class _SolarPageState extends State<SolarPage> {
  SolarHistory? _history;
  bool _historyStarted = false;
  Timer? _autoRefresh;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ha = widget.ha;
    if (ha == null || _historyStarted) return;
    _historyStarted = true;
    _history = SolarHistory(ha.config);
    _loadHistory();
    _autoRefresh = Timer.periodic(const Duration(seconds: 90), (_) => _loadHistory());
  }

  Future<void> _loadHistory() async {
    await _history?.refresh();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => haLoadingOr(widget.ha, (reader) {
    return _SolarBody(
      ha: reader,
      history: _history,
      onRefreshHistory: _loadHistory,
    );
  });
}

class _Reading {
  final String display;
  final String? unit;
  final bool live;
  final DateTime? at;
  final double? number;
  const _Reading(this.display, {this.unit, this.live = true, this.at, this.number});

  String? get sub {
    if (live || at == null) return null;
    return tr('ostatnio {agoPl}', {'agoPl': agoPl(at, DateTime.now())});
  }
}

class _SolarBody extends StatelessWidget {
  final HaReader ha;
  final SolarHistory? history;
  final Future<void> Function()? onRefreshHistory;

  const _SolarBody({required this.ha, this.history, this.onRefreshHistory});

  _Reading _read(String id, {int digits = 0, String? unit}) {
    final ent = ha.entities[id];
    if (ent != null && ent.available) {
      return _format(ent.state, ent.unit, digits: digits, unit: unit, live: true, at: ent.updated?.toLocal());
    }
    final sample = history?.last[id];
    if (sample != null) {
      final u = ent?.unit ?? unit;
      return _format(sample.state, u, digits: digits, unit: unit, live: false, at: sample.at);
    }
    return _Reading('—', unit: unit, live: false);
  }

  _Reading _format(
    String raw,
    String? entityUnit, {
    required int digits,
    String? unit,
    required bool live,
    DateTime? at,
  }) {
    final v = double.tryParse(raw);
    if (v == null) return _Reading(raw, unit: unit ?? entityUnit, live: live, at: at);
    final shownUnit = unit ?? entityUnit;
    final d = (shownUnit == 'W' || shownUnit == 'V' || shownUnit == 'A') && digits == 0 ? 0 : digits;
    return _Reading(
      v.toStringAsFixed(d).replaceAll('.', I18n.decimal),
      unit: shownUnit,
      live: live,
      at: at,
      number: v,
    );
  }

  /// House load: PV − grid(+export/−import) − battery(+charge/−discharge, Huawei).
  _Reading _houseLoad(_Reading ac, _Reading grid, _Reading batt) {
    if (ac.number == null || grid.number == null) {
      return _Reading('—', unit: 'W', live: false);
    }
    final battW = batt.number ?? 0;
    final house = ac.number! - grid.number! - battW;
    final live = ac.live && grid.live;
    final at = [ac.at, grid.at, batt.at].whereType<DateTime>().fold<DateTime?>(null, (a, b) {
      if (a == null) return b;
      return a.isBefore(b) ? a : b;
    });
    return _Reading(
      house.round().toString(),
      unit: 'W',
      live: live,
      at: at,
      number: house,
    );
  }

  String _freshness(bool live, DateTime? at) {
    final now = DateTime.now();
    if (at == null) return live ? 'Live' : tr('Historia');
    if (live) {
      final s = now.difference(at).inSeconds;
      if (s < 60) return tr('Live · {seconds} s temu', {'seconds': s < 0 ? 0 : s});
      return tr('Live · {ago}', {'ago': agoPl(at, now)});
    }
    final h = at.hour.toString().padLeft(2, '0');
    final m = at.minute.toString().padLeft(2, '0');
    return tr('Historia · {time}', {'time': '$h:$m'});
  }

  String _gridSub(_Reading grid) {
    final n = grid.number;
    if (n == null) return grid.sub ?? '';
    if (n > 20) return tr('oddawanie do sieci');
    if (n < -20) return tr('pobór z sieci');
    return tr('bilans ~0');
  }

  String _battSub(_Reading batt, _Reading soc) {
    final n = batt.number;
    final power = batt.display == '—' ? null : '${batt.display} ${batt.unit ?? 'W'}';
    if (n == null) return power ?? soc.sub ?? '';
    final mode = n > 20 ? tr('ładowanie') : (n < -20 ? tr('rozładowanie') : tr('spoczynek'));
    return power == null ? mode : '$mode · $power';
  }

  bool _configured(String id) => !id.contains('kassandra_missing');

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final powerAc = _read(SolarIds.powerAc, digits: 0, unit: 'W');
    final powerDc = _read(SolarIds.powerDc, digits: 0, unit: 'W');
    final daily = _read(SolarIds.daily, digits: 2, unit: 'kWh');
    final monthly = _read(SolarIds.monthly, digits: 1, unit: 'kWh');
    final yearly = _read(SolarIds.yearly, digits: 0, unit: 'kWh');
    final total = _read(SolarIds.total, digits: 0, unit: 'kWh');
    final eff = _read(SolarIds.efficiency, digits: 1, unit: '%');
    final temp = _read(SolarIds.temp, digits: 1, unit: '°C');
    final status = _read(SolarIds.state);
    final pvLink = _read(SolarIds.pvLink);
    final battSoc = _read(SolarIds.battSoc, digits: 0, unit: '%');
    final battPower = _read(SolarIds.battPower, digits: 0, unit: 'W');
    final battPack = _read(SolarIds.battPackPower, digits: 0, unit: 'W');
    final battCharge = _read(SolarIds.battChargeDay, digits: 2, unit: 'kWh');
    final battDischarge = _read(SolarIds.battDischargeDay, digits: 2, unit: 'kWh');
    final pv1a = _read(SolarIds.pv1Current, digits: 2, unit: 'A');
    final pv2v = _read(SolarIds.pv2Voltage, digits: 1, unit: 'V');
    final pv2a = _read(SolarIds.pv2Current, digits: 2, unit: 'A');
    final gridPower = _read(SolarIds.gridPower, digits: 0, unit: 'W');
    final gridImport = _read(SolarIds.gridImport, digits: 0, unit: 'W');
    final gridDay = _read(SolarIds.gridDay, digits: 2, unit: 'kWh');
    final meterUse = _read(SolarIds.meterUse, digits: 1, unit: 'kWh');
    final meterExport = _read(SolarIds.meterExport, digits: 1, unit: 'kWh');
    final meterStatus = _read(SolarIds.meterStatus);
    final house = _houseLoad(powerAc, gridPower, battPower);

    final live = ha.available(SolarIds.powerAc) || ha.available(SolarIds.powerDc) || ha.available(SolarIds.gridPower);
    final hasData = daily.display != '—' || powerAc.display != '—' || house.display != '—';
    final freshAt = house.at ?? powerAc.at ?? gridPower.at;
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final series = history?.series ?? const <String, List<SolarPoint>>{};
    final chartPv = series[SolarIds.powerAc] ?? const <SolarPoint>[];
    final chartGrid = series[SolarIds.gridPower] ?? const <SolarPoint>[];
    final chartBatt = series[SolarIds.battPower] ?? const <SolarPoint>[];
    final hasChart = chartPv.isNotEmpty || chartGrid.isNotEmpty || chartBatt.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TvKpi(
                icon: Icons.home_outlined,
                label: tr('Zużycie domu'),
                value: house.display,
                unit: house.unit,
                sub: _freshness(live && house.live, freshAt),
                color: live ? k.ok : (hasData ? k.warning : k.secondaryLabel),
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.solar_power,
                label: tr('Moc PV (AC)'),
                value: powerAc.display,
                unit: powerAc.unit,
                sub: live
                    ? tr('na żywo · DC {power} {unit}', {'power': powerDc.display, 'unit': powerDc.unit ?? 'W'})
                    : (powerAc.sub ?? tr('ostatni pomiar')),
                color: live ? k.ok : null,
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.electrical_services,
                label: tr('Sieć'),
                value: gridPower.display,
                unit: gridPower.unit,
                sub: _gridSub(gridPower),
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.battery_full,
                label: tr('Bateria'),
                value: battSoc.display,
                unit: battSoc.unit,
                sub: _battSub(battPower, battSoc),
              ),
            ),
          ],
        ),
        const SizedBox(height: KTv.section),
        Expanded(
          flex: 5,
          child: TvCard(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    TvSectionTitle(tr('Moc dziś · W')),
                    const Spacer(),
                    _legend(context, k.ok, tr('PV')),
                    const SizedBox(width: 16),
                    _legend(context, k.accent, tr('Sieć')),
                    const SizedBox(width: 16),
                    _legend(context, KTv.cool, tr('Bateria')),
                    const SizedBox(width: 20),
                    TvActionButton(
                      icon: Icons.sync,
                      label: history?.loading == true ? tr('Ładowanie…') : tr('Odśwież historię'),
                      autofocus: true,
                      onPressed: history?.loading == true ? null : () => onRefreshHistory?.call(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: hasChart
                      ? SolarPowerChart(
                          pv: chartPv,
                          grid: chartGrid,
                          batt: chartBatt,
                          dayStart: dayStart,
                          now: now,
                        )
                      : Center(
                          child: Text(
                            history?.loading == true
                                ? tr('Ładowanie…')
                                : (history?.error ?? tr('Brak historii mocy dziś')),
                            style: context.text.bodyMedium,
                          ),
                        ),
                ),
                if (history?.fetchedAt != null)
                  Text(
                    tr('Historia: {length} sensorów · dziś {points} pkt', {
                      'length': history!.last.length,
                      'points': chartPv.length + chartGrid.length + chartBatt.length,
                    }),
                    style: context.text.labelSmall,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: KTv.section),
        Expanded(
          flex: 4,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: TvCard(
                  title: (Home.config.solar ?? const SolarSetup({})).name,
                  aside: live ? tr('online') : (hasData ? tr('ostatnie dane') : tr('brak')),
                  child: Column(
                    children: [
                      _metric(context, tr('Dziś (kWh)'), daily),
                      const SizedBox(height: 8),
                      _metric(context, tr('Miesiąc'), monthly),
                      const SizedBox(height: 8),
                      _metric(context, tr('Rok'), yearly),
                      const SizedBox(height: 8),
                      _metric(context, tr('Łącznie'), total),
                      const SizedBox(height: 8),
                      _metric(context, tr('Sprawność'), eff),
                      const SizedBox(height: 8),
                      _metric(context, tr('Temp. wewn.'), temp),
                      const SizedBox(height: 8),
                      _metric(context, tr('Stan'), status),
                      const SizedBox(height: 8),
                      _metric(context, tr('PV łącze'), pvLink),
                      const Spacer(),
                      Text((Home.config.solar ?? const SolarSetup({})).source, style: context.text.labelSmall),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              Expanded(
                child: TvCard(
                  title: tr('Stringi / DC'),
                  aside: powerDc.display == '—' ? null : '${powerDc.display} ${powerDc.unit}',
                  child: Column(
                    children: [
                      _metric(context, tr('Moc DC'), powerDc),
                      const SizedBox(height: 8),
                      _metric(context, tr('PV1 prąd'), pv1a),
                      const SizedBox(height: 8),
                      _metric(context, tr('PV2 napięcie'), pv2v),
                      const SizedBox(height: 8),
                      _metric(context, tr('PV2 prąd'), pv2a),
                      const Spacer(),
                      TvStatusChip(
                        icon: live ? Icons.cloud_done : Icons.history,
                        label: tr('Łącze'),
                        value: _freshness(live, freshAt),
                        color: live ? k.ok : k.warning,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              Expanded(
                child: TvCard(
                  title: tr('Sieć / bateria'),
                  aside: meterStatus.display == '—' ? null : meterStatus.display,
                  child: Column(
                    children: [
                      _metric(context, tr('Moc licznika (eksport+/import−)'), gridPower),
                      const SizedBox(height: 8),
                      if (_configured(SolarIds.gridImport)) ...[
                        _metric(context, tr('Pobrane z sieci (W)'), gridImport),
                        const SizedBox(height: 8),
                      ],
                      _metric(context, tr('Pobór dziś (kWh)'), gridDay),
                      const SizedBox(height: 8),
                      _metric(context, tr('Zużycie licznik'), meterUse),
                      const SizedBox(height: 8),
                      _metric(context, tr('Eksport licznik'), meterExport),
                      const SizedBox(height: 8),
                      _metric(context, tr('Aku moc'), battPower),
                      if (_configured(SolarIds.battPackPower) && battPack.display != '—') ...[
                        const SizedBox(height: 8),
                        _metric(context, tr('Aku pack moc'), battPack),
                      ],
                      const SizedBox(height: 8),
                      _metric(context, tr('Aku ładowanie dziś'), battCharge),
                      const SizedBox(height: 8),
                      _metric(context, tr('Aku rozładowanie'), battDischarge),
                      const Spacer(),
                      TvStatusChip(
                        icon: Icons.solar_power,
                        label: tr('Źródło'),
                        value: tr('Solary HA'),
                        color: k.accent,
                      ),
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

  Widget _legend(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(label, style: context.text.labelMedium),
      ],
    );
  }

  Widget _metric(BuildContext context, String label, _Reading r) {
    final t = context.text;
    final k = context.k;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: k.cardElevated,
        borderRadius: BorderRadius.circular(KTv.radiusSm),
        border: Border.all(color: const Color(0xFF171A1E)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: t.titleMedium?.copyWith(color: r.live ? k.secondaryLabel : k.tertiaryLabel, fontSize: 18),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Flexible(
            child: Text(
              r.unit == null ? r.display : '${r.display} ${r.unit}',
              style: t.headlineSmall?.copyWith(color: r.live ? k.label : k.warning, fontSize: 22),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

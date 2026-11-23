import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../ha_panel.dart';
import 'solar_history.dart';
import 'solar_ids.dart';

/// Solar panel: inverter, strings, battery and grid meter (entities from [Home.config] `solar`).
/// Live Modbus when up; otherwise last recorder value from today/yesterday.
class SolarPage extends StatefulWidget {
  final HaReader? ha;

  const SolarPage({super.key, required this.ha});

  @override
  State<SolarPage> createState() => _SolarPageState();
}

class _SolarPageState extends State<SolarPage> {
  SolarHistory? _history;
  bool _historyStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ha = widget.ha;
    if (ha == null || _historyStarted) return;
    _historyStarted = true;
    _history = SolarHistory(ha.config)
      ..refresh().then((_) {
        if (mounted) setState(() {});
      });
  }

  @override
  Widget build(BuildContext context) => haLoadingOr(widget.ha, (reader) {
    return _SolarBody(
      ha: reader,
      history: _history,
      onRefreshHistory: () async {
        await _history?.refresh();
        if (mounted) setState(() {});
      },
    );
  });
}

class _Reading {
  final String display;
  final String? unit;
  final bool live;
  final DateTime? at;
  const _Reading(this.display, {this.unit, this.live = true, this.at});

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

  _Reading _read(String id, {int digits = 0, bool wattsToKw = false, String? unit}) {
    final ent = ha.entities[id];
    if (ent != null && ent.available) {
      return _format(ent.state, ent.unit, digits: digits, wattsToKw: wattsToKw, unit: unit, live: true);
    }
    final sample = history?.last[id];
    if (sample != null) {
      final u = ent?.unit ?? unit;
      return _format(sample.state, u, digits: digits, wattsToKw: wattsToKw, unit: unit, live: false, at: sample.at);
    }
    return _Reading('—', unit: unit ?? (wattsToKw ? 'kW' : null), live: false);
  }

  _Reading _format(
    String raw,
    String? entityUnit, {
    required int digits,
    required bool wattsToKw,
    String? unit,
    required bool live,
    DateTime? at,
  }) {
    final v = double.tryParse(raw);
    if (v == null) return _Reading(raw, unit: unit ?? entityUnit, live: live, at: at);
    final isWatt = wattsToKw || (entityUnit?.toLowerCase() == 'w');
    if (isWatt && wattsToKw) {
      return _Reading(
        (v / 1000).toStringAsFixed(digits < 2 ? 2 : digits).replaceAll('.', I18n.decimal),
        unit: 'kW',
        live: live,
        at: at,
      );
    }
    final shownUnit = unit ?? entityUnit;
    final d = (shownUnit == 'W' || shownUnit == 'V' || shownUnit == 'A') && digits == 0 ? 0 : digits;
    return _Reading(v.toStringAsFixed(d).replaceAll('.', I18n.decimal), unit: shownUnit, live: live, at: at);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final powerAc = _read(SolarIds.powerAc, digits: 2, wattsToKw: true);
    final powerDc = _read(SolarIds.powerDc, digits: 2, wattsToKw: true);
    final daily = _read(SolarIds.daily, digits: 2, unit: 'kWh');
    final monthly = _read(SolarIds.monthly, digits: 1, unit: 'kWh');
    final yearly = _read(SolarIds.yearly, digits: 0, unit: 'kWh');
    final total = _read(SolarIds.total, digits: 0, unit: 'kWh');
    final eff = _read(SolarIds.efficiency, digits: 1, unit: '%');
    final temp = _read(SolarIds.temp, digits: 1, unit: '°C');
    final status = _read(SolarIds.state);
    final pvLink = _read(SolarIds.pvLink);
    final battSoc = _read(SolarIds.battSoc, digits: 0, unit: '%');
    final battPower = _read(SolarIds.battPower, digits: 2, wattsToKw: true);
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

    final live = ha.available(SolarIds.powerAc) || ha.available(SolarIds.powerDc) || ha.available(SolarIds.daily);
    final hasData = daily.display != '—' || powerAc.display != '—' || monthly.display != '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TvKpi(
                icon: Icons.solar_power,
                label: tr('Moc AC'),
                value: powerAc.display,
                unit: powerAc.unit,
                sub: live
                    ? tr('na żywo · DC {power} {unit}', {'power': powerDc.display, 'unit': powerDc.unit ?? ''})
                    : (powerAc.sub ?? tr('ostatni pomiar')),
                color: live ? k.ok : (hasData ? k.warning : k.secondaryLabel),
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.today,
                label: tr('Dziś'),
                value: daily.display,
                unit: daily.unit,
                sub: daily.sub,
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.calendar_month,
                label: tr('Miesiąc'),
                value: monthly.display,
                unit: monthly.unit,
                sub: monthly.sub,
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.battery_full,
                label: tr('Bateria'),
                value: battSoc.display,
                unit: battSoc.unit,
                sub: battPower.display == '—' ? battSoc.sub : '${battPower.display} ${battPower.unit ?? ''}',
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
                  title: (Home.config.solar ?? const SolarSetup({})).name,
                  aside: live ? tr('online') : (hasData ? tr('ostatnie dane') : tr('brak')),
                  child: Column(
                    children: [
                      _metric(context, tr('Rok'), yearly),
                      const SizedBox(height: 10),
                      _metric(context, tr('Łącznie'), total),
                      const SizedBox(height: 10),
                      _metric(context, tr('Sprawność'), eff),
                      const SizedBox(height: 10),
                      _metric(context, tr('Temp. wewn.'), temp),
                      const SizedBox(height: 10),
                      _metric(context, tr('Stan'), status),
                      const SizedBox(height: 10),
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
                      const SizedBox(height: 10),
                      _metric(context, tr('PV1 prąd'), pv1a),
                      const SizedBox(height: 10),
                      _metric(context, tr('PV2 napięcie'), pv2v),
                      const SizedBox(height: 10),
                      _metric(context, tr('PV2 prąd'), pv2a),
                      const Spacer(),
                      TvActionButton(
                        icon: Icons.sync,
                        label: history?.loading == true ? tr('Ładowanie…') : tr('Odśwież historię'),
                        autofocus: true,
                        onPressed: history?.loading == true ? null : () => onRefreshHistory?.call(),
                      ),
                      if (history?.error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          history!.error!,
                          style: context.text.labelSmall?.copyWith(color: k.danger),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (history?.fetchedAt != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          tr('Historia: {length} sensorów', {'length': history!.last.length}),
                          style: context.text.labelSmall,
                        ),
                      ],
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
                      _metric(context, tr('Moc licznika'), gridPower),
                      const SizedBox(height: 10),
                      _metric(context, tr('Pobrane z sieci'), gridImport),
                      const SizedBox(height: 10),
                      _metric(context, tr('Dzienny pobór'), gridDay),
                      const SizedBox(height: 10),
                      _metric(context, tr('Zużycie licznik'), meterUse),
                      const SizedBox(height: 10),
                      _metric(context, tr('Eksport licznik'), meterExport),
                      const SizedBox(height: 10),
                      _metric(context, tr('Aku ładowanie dziś'), battCharge),
                      const SizedBox(height: 10),
                      _metric(context, tr('Aku rozładowanie'), battDischarge),
                      const Spacer(),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          TvStatusChip(
                            icon: Icons.solar_power,
                            label: tr('Źródło'),
                            value: tr('Solary HA'),
                            color: k.accent,
                          ),
                          TvStatusChip(
                            icon: live ? Icons.cloud_done : Icons.history,
                            label: tr('Łącze'),
                            value: live ? 'Live' : tr('Historia'),
                            color: live ? k.ok : k.warning,
                          ),
                        ],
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

  Widget _metric(BuildContext context, String label, _Reading r) {
    final t = context.text;
    final k = context.k;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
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
              style: t.titleMedium?.copyWith(color: r.live ? k.secondaryLabel : k.tertiaryLabel),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Flexible(
            child: Text(
              r.unit == null ? r.display : '${r.display} ${r.unit}',
              style: t.headlineSmall?.copyWith(color: r.live ? k.label : k.warning),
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

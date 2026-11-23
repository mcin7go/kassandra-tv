import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../dom/ha_actions.dart';
import '../ha_panel.dart';

/// VIN of the FordPass car (`ford.vin`, or found in HA); the Ford tab is hidden without it.
String get kFordVin => Home.config.ford?.vin ?? 'none';

String _f(String suffix) => 'sensor.fordpass_${kFordVin}_$suffix';
String _flock(String suffix) => 'lock.fordpass_${kFordVin}_$suffix';
String _fsw(String suffix) => 'switch.fordpass_${kFordVin}_$suffix';
String _fbtn(String suffix) => 'button.fordpass_${kFordVin}_$suffix';
String _ftrack() => 'device_tracker.fordpass_${kFordVin}_tracker';

/// Full Ford dashboard: SoC, range, charging, doors, lock and remote actions.
class FordPage extends StatelessWidget {
  final HaReader? ha;
  final HaActions? actions;

  const FordPage({super.key, required this.ha, this.actions});

  @override
  Widget build(BuildContext context) => haLoadingOr(ha, (reader) => _FordBody(ha: reader, actions: actions));
}

class _FordBody extends StatefulWidget {
  final HaReader ha;
  final HaActions? actions;
  const _FordBody({required this.ha, this.actions});

  @override
  State<_FordBody> createState() => _FordBodyState();
}

class _FordBodyState extends State<_FordBody> {
  String? _busy;
  String? _err;
  String? _info;

  HaReader get ha => widget.ha;

  Future<void> _run(String key, Future<void> Function() call) async {
    if (_busy != null || widget.actions == null) return;
    setState(() {
      _busy = key;
      _err = null;
      _info = null;
    });
    try {
      await call();
    } on HaPending catch (e) {
      if (mounted) setState(() => _info = e.message);
    } on HaFailure catch (e) {
      if (mounted) setState(() => _err = e.message);
    } catch (_) {
      if (mounted) setState(() => _err = tr('Błąd połączenia z HA'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  String _chargePl(String raw) {
    switch (raw.toUpperCase()) {
      case 'IN_PROGRESS':
        return tr('Ładowanie');
      case 'COMPLETED':
      case 'COMPLETE':
        return tr('Ukończone');
      case 'NOT_READY':
        return tr('Nie gotowe');
      case 'READY':
        return tr('Gotowe');
      case 'SCHEDULED':
        return tr('Zaplanowane');
      case 'PAUSED':
        return tr('Wstrzymane');
      case 'UNKNOWN':
      case '—':
        return '—';
      default:
        return raw;
    }
  }

  String _plugPl(String raw) {
    switch (raw.toUpperCase()) {
      case 'CONNECTED':
        return tr('Podłączony');
      case 'DISCONNECTED':
        return tr('Odłączony');
      default:
        return raw;
    }
  }

  String _ago(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return '—';
    return agoPl(t.toLocal(), DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final soc = ha.num(_f('soc'), digits: 0);
    final range = ha.num(_f('elveh'), digits: 0);
    final odo = ha.num(_f(tr('odometer')), digits: 0);
    final lastKwh = ha.num(_f('energytransferlogentry'), digits: 1);
    final charge = _chargePl(ha.text(_f('elvehcharging')));
    final plug = _plugPl(ha.text(_f('elvehplug')));
    final doors = ha.text(_f('doorstatus'));
    final windows = ha.text(_f('windowposition'));
    final ignition = ha.text(_f('ignitionstatus'));
    final lockState = ha.text(_flock('doorlock'));
    final locked = lockState.toLowerCase() == 'locked';
    final tracker = ha.text(_ftrack());
    final refreshed = ha.text(_f('lastrefresh'));
    final chargingOn = ha.on(_fsw('elvehcharge'));
    final socVal = double.tryParse(ha.e(_f('soc'))?.state ?? '');
    final socColor = socVal == null
        ? null
        : socVal < 20
        ? k.danger
        : socVal < 40
        ? k.warning
        : k.ok;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TvKpi(
                icon: Icons.battery_charging_full,
                label: tr('Bateria'),
                value: soc,
                unit: '%',
                sub: chargingOn ? tr('ładowanie włączone') : tr('ładowanie wyłączone'),
                color: socColor,
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(icon: Icons.speed, label: tr('Zasięg EV'), value: range, unit: 'km', sub: tr('szacowany')),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(icon: Icons.route, label: tr('Przebieg'), value: odo, unit: 'km', sub: tr('odometer')),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(icon: Icons.bolt, label: tr('Ostatnia sesja'), value: lastKwh, unit: 'kWh', sub: charge),
            ),
          ],
        ),
        const SizedBox(height: KTv.section),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: TvCard(
                  title: 'Status',
                  aside: refreshed == '—' ? null : tr('odświeżono {_ago}', {'_ago': _ago(refreshed)}),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          TvStatusChip(
                            icon: Icons.ev_station,
                            label: tr('Ładowanie'),
                            value: charge,
                            color: charge == tr('Ładowanie') ? k.ok : k.secondaryLabel,
                          ),
                          TvStatusChip(
                            icon: Icons.power,
                            label: tr('Wtyczka'),
                            value: plug,
                            color: plug == tr('Podłączony') ? k.ok : k.secondaryLabel,
                          ),
                          TvStatusChip(
                            icon: locked ? Icons.lock : Icons.lock_open,
                            label: tr('Zamek'),
                            value: locked ? tr('Zamknięty') : tr('Otwarty'),
                            color: locked ? k.ok : k.warning,
                          ),
                          TvStatusChip(icon: Icons.door_front_door, label: tr('Drzwi'), value: doors),
                          TvStatusChip(icon: Icons.sensor_window, label: tr('Szyby'), value: windows),
                          TvStatusChip(icon: Icons.key, label: tr('Zapłon'), value: ignition),
                          TvStatusChip(
                            icon: Icons.place,
                            label: tr('Lokalizacja'),
                            value: tracker == 'home'
                                ? tr('W domu')
                                : tracker == 'not_home'
                                ? tr('Poza domem')
                                : tracker,
                            color: tracker == 'home' ? k.ok : k.secondaryLabel,
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (_err != null) Text(_err!, style: context.text.bodyMedium?.copyWith(color: k.danger)),
                      if (_info != null) Text(_info!, style: context.text.bodyMedium?.copyWith(color: k.warning)),
                      if (_busy != null)
                        Text(
                          tr('Wysyłanie: {_busy}… (auto odpowiada do minuty)', {'_busy': _busy}),
                          style: context.text.labelSmall,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              SizedBox(
                width: 420,
                child: TvCard(
                  title: tr('Sterowanie'),
                  aside: tr('OK — wyślij'),
                  child: Column(
                    children: [
                      TvActionButton(
                        icon: locked ? Icons.lock_open : Icons.lock,
                        label: locked ? tr('Odblokuj') : tr('Zablokuj'),
                        autofocus: true,
                        onPressed: widget.actions == null
                            ? null
                            : () => _run(
                                locked ? 'odblokuj' : 'zablokuj',
                                () => locked
                                    ? widget.actions!.unlock(_flock('doorlock'))
                                    : widget.actions!.lock(_flock('doorlock')),
                              ),
                      ),
                      const SizedBox(height: 14),
                      TvActionButton(
                        icon: Icons.ev_station,
                        label: chargingOn ? tr('Pauza ładowania') : tr('Wznów ładowanie'),
                        onPressed: widget.actions == null
                            ? null
                            : () => _run(
                                tr('ładowanie'),
                                () => widget.actions!.toggle(_fsw('elvehcharge'), timeout: HaActions.vehicleTimeout),
                              ),
                      ),
                      const SizedBox(height: 14),
                      TvActionButton(
                        icon: Icons.sync,
                        label: tr('Odśwież dane'),
                        onPressed: widget.actions == null
                            ? null
                            : () => _run(
                                tr('odśwież'),
                                () =>
                                    widget.actions!.press(_fbtn('request_refresh'), timeout: HaActions.vehicleTimeout),
                              ),
                      ),
                      const SizedBox(height: 14),
                      TvActionButton(
                        icon: Icons.download,
                        label: tr('Sync lokalny'),
                        onPressed: widget.actions == null
                            ? null
                            : () => _run(
                                'sync',
                                () => widget.actions!.press(_fbtn('update_data'), timeout: HaActions.vehicleTimeout),
                              ),
                      ),
                      const Spacer(),
                      Text(Home.config.ford?.name ?? 'Ford · FordPass', style: context.text.labelSmall),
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
}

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
String _fsel(String suffix) => 'select.fordpass_${kFordVin}_$suffix';

/// FordPass remote climate (remote start: heating or air conditioning to the set temperature).
String fordRemoteStart() => _fsw('ignition');

/// `24_0` → `24,0 °C`, `lo` / `hi` → `LO` / `HI`.
String fordTemperatureLabel(String option) {
  final m = RegExp(r'^(\d+)_(\d)$').firstMatch(option);
  if (m == null) return option.toUpperCase();
  return '${m[1]}${I18n.decimal}${m[2]} °C';
}

/// Seat option: `off` → wył., `heated2` → grzanie 2, `cooled1` → chłodzenie 1.
String fordSeatLabel(String option) {
  final m = RegExp(r'^(heated|cooled)(\d)$').firstMatch(option);
  if (option == 'off') return tr('wył.');
  if (m == null) return option;
  return m[1] == 'heated' ? tr('grzanie {n}', {'n': m[2]}) : tr('chłodzenie {n}', {'n': m[2]});
}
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

  /// Remote start: heats or cools the cabin to the set temperature, with heated windows
  /// and seats. Each part shows only if FordPass has the entity for this car.
  Widget _climate(BuildContext context) {
    final k = context.k;
    final t = context.text;
    final a = widget.actions;
    final start = fordRemoteStart();
    final status = ha.text(_f('remotestartstatus'));
    final running = ha.on(start) || status.toLowerCase() == 'active';
    final left = double.tryParse(ha.e(_f('remotestartcountdown'))?.state ?? '');
    final extend = ha.e(_fbtn('extendremotestart'));
    final temp = ha.e(_fsel('rcctemperature'));
    final options = [for (final o in (temp?.attributes['options'] as List? ?? const [])) '$o'];
    final at = temp == null ? -1 : options.indexOf(temp.state);

    void setTemp(int step) {
      final i = at + step;
      if (a == null || at < 0 || i < 0 || i >= options.length) return;
      _run(tr('temperatura'), () => a.selectOption(temp!.id, options[i], timeout: HaActions.vehicleTimeout));
    }

    Widget stepButton(IconData icon, int step) => SizedBox(
      width: 72,
      child: TvFocusable(
        height: 64,
        onPressed: a == null ? null : () => setTemp(step),
        child: Center(child: Icon(icon, size: KTv.icon, color: k.label)),
      ),
    );

    Widget toggleRow(String suffix, IconData icon, String name) {
      final id = _fsw(suffix);
      final on = ha.on(id);
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TvControlRow(
          icon: icon,
          name: name,
          state: on ? tr('przy starcie') : tr('wyłączone'),
          on: on,
          available: ha.e(id)?.available ?? false,
          height: 64,
          onPressed: a == null
              ? null
              : () => _run(name, () => on ? a.turnOff(id) : a.turnOn(id)),
        ),
      );
    }

    final seats = [
      ('rccseatfrontleft', tr('Przód lewy')),
      ('rccseatfrontright', tr('Przód prawy')),
      // FordPass lists rear seats for every car, heated or not: only the front ones are shown.
    ].where((s) => ha.e(_fsel(s.$1)) != null).toList();

    Widget seat((String, String) s) {
      final e = ha.e(_fsel(s.$1))!;
      final opts = [for (final o in (e.attributes['options'] as List? ?? const [])) '$o'];
      final i = opts.indexOf(e.state);
      final on = e.state != 'off' && e.available;
      return TvFocusable(
        height: 66,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        onPressed: a == null || opts.isEmpty
            ? null
            : () => _run(s.$2, () => a.selectOption(e.id, opts[(i + 1) % opts.length])),
        child: Row(
          children: [
            Icon(Icons.airline_seat_recline_normal, size: 22, color: on ? k.heating : k.secondaryLabel),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.$2, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    e.available ? fordSeatLabel(e.state) : '—',
                    style: t.bodySmall?.copyWith(color: on ? k.heating : k.tertiaryLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return TvCard(
      title: tr('Klimatyzacja i grzanie'),
      aside: running
          ? (left != null && left > 0
                ? tr('działa · zostało {min} min', {'min': left.round()})
                : tr('działa'))
          : tr('wyłączona'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TvActionButton(
                  icon: running ? Icons.stop_circle_outlined : Icons.ac_unit,
                  label: running ? tr('Zatrzymaj') : tr('Uruchom zdalnie'),
                  onPressed: a == null
                      ? null
                      : () => _run(
                          tr('zdalny start'),
                          () => running
                              ? a.turnOff(start, timeout: HaActions.vehicleTimeout)
                              : a.turnOn(start, timeout: HaActions.vehicleTimeout),
                        ),
                ),
              ),
              if (running && extend != null && extend.state != 'unavailable') ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 170,
                  child: TvActionButton(
                    icon: Icons.more_time,
                    label: tr('Przedłuż'),
                    onPressed: a == null
                        ? null
                        : () => _run(tr('przedłuż'), () => a.press(extend.id, timeout: HaActions.vehicleTimeout)),
                  ),
                ),
              ],
            ],
          ),
          if (temp != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.thermostat, size: KTv.icon, color: k.secondaryLabel),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('Temperatura'), style: t.titleSmall)),
                stepButton(Icons.remove, -1),
                SizedBox(
                  width: 130,
                  child: Text(
                    temp.available ? fordTemperatureLabel(temp.state) : '—',
                    textAlign: TextAlign.center,
                    style: t.titleLarge,
                  ),
                ),
                stepButton(Icons.add, 1),
              ],
            ),
          ],
          if (ha.e(_fsw('rccdefrostfront')) != null)
            toggleRow('rccdefrostfront', Icons.window, tr('Podgrzewana szyba przednia')),
          if (ha.e(_fsw('rccdefrostrear')) != null)
            toggleRow('rccdefrostrear', Icons.window_outlined, tr('Ogrzewanie tylnej szyby')),
          if (seats.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(tr('Fotele · OK zmienia poziom'), style: t.labelMedium?.copyWith(color: k.secondaryLabel)),
            const SizedBox(height: 8),
            for (var i = 0; i < seats.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: seat(seats[i])),
                  const SizedBox(width: 10),
                  Expanded(child: i + 1 < seats.length ? seat(seats[i + 1]) : const SizedBox.shrink()),
                ],
              ),
            ],
          ],
        ],
      ),
    );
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
              if (ha.e(fordRemoteStart()) != null) ...[
                const SizedBox(width: KTv.section),
                SizedBox(width: 560, child: _climate(context)),
              ],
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

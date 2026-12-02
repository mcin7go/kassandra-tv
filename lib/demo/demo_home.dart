import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../shared/shared.dart';

/// Demo mode (`--dart-define=KASSANDRA_DEMO=true`): a fictional house served by an in-memory
/// Home Assistant. Entity states live in [DemoHaReader]; every HTTP call the app makes
/// (history, services, forecast, areas) is answered by [DemoHome.client], installed for the
/// whole app with `http.runWithClient`. The screens run their real code paths — including
/// discovery — so the demo also shows what Kassandra does with any HA.
class DemoHome {
  static const config = HaConfig('http://demo.local:8123', 'demo');

  /// What discovery cannot find on its own (solar entity names differ per inverter brand).
  static HomeConfig get homeFile => HomeConfig(
    solar: SolarSetup({
      'powerAc': 'sensor.inverter_active_power',
      'powerDc': 'sensor.inverter_input_power',
      'daily': 'sensor.inverter_daily_yield',
      'monthly': 'sensor.inverter_monthly_yield',
      'yearly': 'sensor.inverter_yearly_yield',
      'total': 'sensor.inverter_total_yield',
      'efficiency': 'sensor.inverter_efficiency',
      'temp': 'sensor.inverter_internal_temperature',
      'state': 'sensor.inverter_device_status',
      'pvLink': 'sensor.inverter_pv_connection_status',
      'pv1Current': 'sensor.inverter_pv_1_current',
      'pv2Voltage': 'sensor.inverter_pv_2_voltage',
      'pv2Current': 'sensor.inverter_pv_2_current',
      'battSoc': 'sensor.battery_state_of_capacity',
      'battPower': 'sensor.battery_charge_discharge_power',
      'battChargeDay': 'sensor.battery_day_charge',
      'battDischargeDay': 'sensor.battery_day_discharge',
      'gridPower': 'sensor.power_meter_active_power',
      'gridDay': 'sensor.grid_consumption_today',
      'meterUse': 'sensor.power_meter_consumption',
      'meterExport': 'sensor.power_meter_exported',
      'meterStatus': 'sensor.power_meter_meter_status',
    }),
    cameras: {'camera.brama': CameraSetup(name: tr('Przed domem'))},
    setpointMax: 23,
  );

  static const vin = '1fmcu9j90nua00000';

  final DateTime Function() clock;
  late final DemoHaReader reader;
  late final http.Client client;

  DemoHome({DateTime Function()? clock}) : clock = clock ?? DateTime.now {
    reader = DemoHaReader(config, demoStates(this.clock()));
    client = MockClient(_handle);
  }

  // Rooms: area id, name, floor, temperature, humidity, setpoint, heating.
  static const rooms = [
    ('salon', 'Salon', 'parter', 21.6, 44, 21.5, false),
    ('kuchnia', 'Kuchnia', 'parter', 22.1, 51, 21.0, false),
    ('lazienka', 'Łazienka', 'parter', 22.8, 63, 23.0, true),
    ('przedpokoj', 'Przedpokój', 'parter', 19.4, 47, 19.0, false),
    ('garaz', 'Garaż', 'parter', 11.2, 70, 10.0, false),
    ('sypialnia', 'Sypialnia', 'pietro', 19.8, 49, 19.5, false),
    ('pokoj_kuby', 'Pokój Kuby', 'pietro', 20.6, 46, 21.0, true),
    ('pokoj_oli', 'Pokój Oli', 'pietro', 20.9, 45, 21.0, true),
    ('gabinet', 'Gabinet', 'pietro', 21.2, 41, 20.5, false),
  ];

  static Map<String, dynamic> _s(String id, Object state, [Map<String, dynamic> attrs = const {}, DateTime? at]) => {
    'entity_id': id,
    'state': '$state',
    'attributes': attrs,
    if (at != null) 'last_updated': at.toUtc().toIso8601String(),
  };

  /// Every entity of the demo house.
  static List<HaEntity> demoStates(DateTime now) {
    final fresh = now.subtract(const Duration(minutes: 3));
    Map<String, dynamic> t(String name) => {
      'device_class': 'temperature',
      'unit_of_measurement': '°C',
      'friendly_name': name,
    };
    final list = <Map<String, dynamic>>[
      for (final r in rooms) ...[
        _s('sensor.${r.$1}_temperature', r.$4, t(tr('{room} temperatura', {'room': tr(r.$2)})), fresh),
        _s('sensor.${r.$1}_humidity', r.$5, {
          'device_class': 'humidity',
          'unit_of_measurement': '%',
          'friendly_name': tr('{room} wilgotność', {'room': tr(r.$2)}),
        }, fresh),
        _s('climate.${r.$1}', 'heat', {
          'friendly_name': tr('{room} termostat', {'room': tr(r.$2)}),
          'hvac_action': r.$7 ? 'heating' : 'idle',
          'temperature': r.$6,
          'current_temperature': r.$4,
          'min_temp': 5,
          'max_temp': 30,
          'target_temp_step': 0.5,
        }, fresh),
      ],
      // Weather + boiler (eBUS / Vaillant names as ebusd publishes them).
      _s('weather.dom', 'partlycloudy', {
        'friendly_name': tr('Dom'),
        'attribution': 'Weather forecast from met.no, delivered by the Norwegian Meteorological Institute.',
        'temperature': 3.4,
        'humidity': 86,
        'pressure': 1014,
        'wind_speed': 14.4,
        'wind_bearing': 230,
        'temperature_unit': '°C',
        'wind_speed_unit': 'km/h',
        'pressure_unit': 'hPa',
      }),
      _s('sensor.ebusd_broadcast_outsidetemp', 2.8, t('Temperatura zewnętrzna'), fresh),
      _s('number.ebusd_700_outsidetempavg', 3.6, {'unit_of_measurement': '°C'}),
      _s('sensor.ebusd_700_hwcstoragetemp', 51, t('Zasobnik CWU')),
      _s('sensor.ebusd_bai_flowtemp_temp', 41.5, t('Zasilanie')),
      _s('sensor.ebusd_bai_flowtempdesired', 42.0, t('Zasilanie zadane')),
      _s('sensor.ebusd_bai_returntemp_temp', 34.2, t('Powrót')),
      _s('sensor.ebusd_700_hc1flowtemp', 36.4, t('Obieg 1')),
      _s('sensor.ebusd_700_hc1actualflowtempdesired', 37.0, t('Obieg 1 zadane')),
      _s('sensor.ebusd_bai_status01_temp_4', 44.1, t('Kocioł')),
      _s('sensor.ebusd_bai_status01_temp_2', 2.9, t('Czujnik zewn.')),
      _s('sensor.ebusd_700_displayedoutsidetemp', 2.8, t('Zewn. (regulator)')),
      _s('sensor.ebusd_bai_status01_pumpstate', 'on'),
      _s('sensor.ebusd_bai_statuscirpump', 'off'),
      _s('sensor.ebusd_bai_setmode_hcmode', 'auto'),
      _s('sensor.ebusd_bai_status02_hwcmode', 'auto'),
      _s('sensor.ebusd_bai_status02_temp', 50),
      _s('sensor.ebusd_bai_storagetempdesired', 50),
      _s('sensor.ebusd_bai_storagetemp_temp', 51.2),
      _s('sensor.ebusd_700_hc1pumpstatus', 'on'),
      _s('sensor.ebusd_bai_hchours', 6412),
      _s('sensor.ebusd_bai_hwchours', 1188),
      _s('sensor.ebusd_bai_pumphours', 9830),
      _s('sensor.ebusd_bai_fanhours', 7204),
      _s('sensor.ebusd_bai_templimiter', 'off'),
      _s('binary_sensor.ebusd_global_signal', 'on'),
      // A camera (snapshots only: the demo has no video stream) and its motion sensor.
      _s('camera.brama', 'idle', {'friendly_name': tr('Brama'), 'supported_features': 0}),
      _s('binary_sensor.brama_motion', 'off', {'device_class': 'motion'}, now.subtract(const Duration(minutes: 7))),
      // Scenes (Hue rooms), lights, switches.
      for (final (id, label, room) in const [
        ('scene.salon_jasne', 'Jasne', 'Salon'),
        ('scene.salon_relaks', 'Relaks', 'Salon'),
        ('scene.salon_czytanie', 'Czytanie', 'Salon'),
        ('scene.salon_kino', 'Kino', 'Salon'),
        ('scene.salon_zorza', 'Zorza polarna', 'Salon'),
        ('scene.sypialnia_noc', 'Noc', 'Sypialnia'),
        ('scene.sypialnia_jasne', 'Jasne', 'Sypialnia'),
      ])
        _s(id, 'unknown', {'friendly_name': '${tr(room)} ${tr(label)}', 'group_name': tr(room)}),
      _s('light.salon_sufit', 'on', {'friendly_name': tr('Salon · sufit'), 'brightness': 204}),
      _s('light.salon_lampa', 'on', {'friendly_name': tr('Salon · lampa'), 'brightness': 90}),
      _s('light.salon_listwa', 'off', {'friendly_name': tr('Salon · listwa LED')}),
      _s('light.sypialnia', 'off', {'friendly_name': tr('Sypialnia')}),
      _s('light.pokoj_kuby_led', 'on', {'friendly_name': tr('Kuba · LED'), 'brightness': 40}),
      _s('light.taras', 'off', {'friendly_name': tr('Taras')}),
      _s('switch.kredens', 'on', {'friendly_name': tr('Kredens')}),
      _s('switch.stol_swiatlo', 'off', {'friendly_name': tr('Stół · światło')}),
      _s('switch.choinka', 'off', {'friendly_name': tr('Choinka')}),
      // Water meter (wM-Bus) and a leak sensor.
      _s('sensor.wodomierz', 412.386, {
        'device_class': 'water',
        'state_class': 'total_increasing',
        'unit_of_measurement': 'm³',
        'friendly_name': tr('Wodomierz'),
      }),
      _s('sensor.wodomierz_zuzycie_dzis_litry', 214, {'device_class': 'water', 'unit_of_measurement': 'L'}),
      _s('sensor.wodomierz_zuzycie_miesiac_litry', 6120, {'device_class': 'water', 'unit_of_measurement': 'L'}),
      _s('sensor.wodomierz_przeplyw', 0, {'unit_of_measurement': 'L/h'}),
      _s('binary_sensor.wodomierz_plynie', 'off'),
      _s('sensor.wodomierz_alarmy', 'brak'),
      _s('sensor.wodomierz_bateria', 10.8, {'unit_of_measurement': 'lat'}),
      _s('sensor.wodomierz_rssi', -61, {'device_class': 'signal_strength', 'unit_of_measurement': 'dBm'}),
      _s('binary_sensor.pralnia_zalanie', 'off', {'device_class': 'moisture', 'friendly_name': tr('Pralnia')}),
      // Solar, battery, grid meter.
      _s('sensor.inverter_active_power', 2840, {'unit_of_measurement': 'W'}),
      _s('sensor.inverter_input_power', 2965, {'unit_of_measurement': 'W'}),
      _s('sensor.inverter_daily_yield', 9.42, {'unit_of_measurement': 'kWh'}),
      _s('sensor.inverter_monthly_yield', 168.3, {'unit_of_measurement': 'kWh'}),
      _s('sensor.inverter_yearly_yield', 6120.5, {'unit_of_measurement': 'kWh'}),
      _s('sensor.inverter_total_yield', 21408.7, {'unit_of_measurement': 'kWh'}),
      _s('sensor.inverter_efficiency', 97.8, {'unit_of_measurement': '%'}),
      _s('sensor.inverter_internal_temperature', 38.6, {'unit_of_measurement': '°C'}),
      _s('sensor.inverter_device_status', 'On-grid'),
      _s('sensor.inverter_pv_connection_status', 'Connected'),
      _s('sensor.inverter_pv_1_current', 6.1, {'unit_of_measurement': 'A'}),
      _s('sensor.inverter_pv_2_voltage', 402, {'unit_of_measurement': 'V'}),
      _s('sensor.inverter_pv_2_current', 1.4, {'unit_of_measurement': 'A'}),
      _s('sensor.battery_state_of_capacity', 74, {'unit_of_measurement': '%'}),
      _s('sensor.battery_charge_discharge_power', 1250, {'unit_of_measurement': 'W'}),
      _s('sensor.battery_day_charge', 4.2, {'unit_of_measurement': 'kWh'}),
      _s('sensor.battery_day_discharge', 1.1, {'unit_of_measurement': 'kWh'}),
      _s('sensor.power_meter_active_power', 640, {'unit_of_measurement': 'W'}),
      _s('sensor.grid_consumption_today', 3.8, {'unit_of_measurement': 'kWh'}),
      _s('sensor.power_meter_consumption', 9620.4, {'unit_of_measurement': 'kWh'}),
      _s('sensor.power_meter_exported', 11210.9, {'unit_of_measurement': 'kWh'}),
      _s('sensor.power_meter_meter_status', 'Normal'),
      // FordPass electric car.
      _s('sensor.fordpass_${vin}_soc', 78, {'unit_of_measurement': '%'}),
      _s('sensor.fordpass_${vin}_elveh', 312, {'unit_of_measurement': 'km'}),
      _s('sensor.fordpass_${vin}_odometer', 18452, {'unit_of_measurement': 'km'}),
      _s('sensor.fordpass_${vin}_energytransferlogentry', 21.4, {'unit_of_measurement': 'kWh'}),
      _s('sensor.fordpass_${vin}_elvehcharging', 'NOT_READY'),
      _s('sensor.fordpass_${vin}_elvehplug', 'DISCONNECTED'),
      _s('sensor.fordpass_${vin}_doorstatus', 'Closed'),
      _s('sensor.fordpass_${vin}_windowposition', 'Closed'),
      _s('sensor.fordpass_${vin}_ignitionstatus', 'Off'),
      _s('sensor.fordpass_${vin}_lastrefresh', now.subtract(const Duration(minutes: 12)).toUtc().toIso8601String()),
      _s('lock.fordpass_${vin}_doorlock', 'locked'),
      _s('switch.fordpass_${vin}_elvehcharge', 'off'),
      _s('device_tracker.fordpass_${vin}_tracker', 'home'),
      _s('button.fordpass_${vin}_request_refresh', 'unknown'),
      _s('button.fordpass_${vin}_update_data', 'unknown'),
      // Remote start: cabin heating / air conditioning.
      _s('switch.fordpass_${vin}_ignition', 'off'),
      _s('sensor.fordpass_${vin}_remotestartstatus', 'Inactive'),
      _s('sensor.fordpass_${vin}_remotestartcountdown', 0, {'unit_of_measurement': 'min'}),
      _s('button.fordpass_${vin}_extendremotestart', 'unknown'),
      _s('select.fordpass_${vin}_rcctemperature', '21_0', {
        'options': [
          'lo',
          for (var t = 32; t <= 60; t++) '${t ~/ 2}_${t.isOdd ? 5 : 0}',
          'hi',
        ],
      }),
      _s('switch.fordpass_${vin}_rccdefrostfront', 'on'),
      _s('switch.fordpass_${vin}_rccdefrostrear', 'off'),
      for (final seat in ['frontleft', 'frontright'])
        _s('select.fordpass_${vin}_rccseat$seat', seat == 'frontleft' ? 'heated2' : 'off', {
          'options': ['off', 'heated1', 'heated2', 'heated3'],
        }),
    ];
    return [for (final j in list) HaEntity(j)];
  }

  /// Areas and floors as the template API would return them.
  static Map<String, Object?> layout() => {
    'floors': [
      {'id': 'parter', 'name': tr('Parter')},
      {'id': 'pietro', 'name': tr('Piętro')},
    ],
    'areas': [
      for (final r in rooms)
        {
          'id': r.$1,
          'name': tr(r.$2),
          'floor': r.$3,
          'entities': [
            'sensor.${r.$1}_temperature',
            'sensor.${r.$1}_humidity',
            'climate.${r.$1}',
            if (r.$1 == 'salon') ...['switch.kredens', 'switch.stol_swiatlo', 'switch.choinka'],
          ],
        },
    ],
  };

  Future<http.Response> _handle(http.Request r) async {
    final path = r.url.path;
    if (path == '/api/template') return _json(layout());
    if (path.startsWith('/api/camera_proxy/')) {
      final jpeg = await rootBundle.load('assets/demo/camera.jpg');
      return http.Response.bytes(jpeg.buffer.asUint8List(), 200, headers: {'content-type': 'image/jpeg'});
    }
    if (path.startsWith('/api/history/period/')) return _json(_history(r.url));
    if (path == '/api/services/weather/get_forecasts') {
      final id = (jsonDecode(r.body) as Map)['entity_id'] as String;
      final type = (jsonDecode(r.body) as Map)['type'] as String;
      return _json({
        'service_response': {
          id: {'forecast': _forecast(type)},
        },
      });
    }
    if (path.startsWith('/api/services/')) {
      final parts = path.split('/');
      final body = r.body.isEmpty ? const {} : jsonDecode(r.body) as Map;
      reader.service(parts[3], parts[4], body['entity_id'] as String?, Map<String, dynamic>.from(body), clock());
      return _json(const []);
    }
    return http.Response('{"message":"demo: not found"}', 404);
  }

  static http.Response _json(Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});

  /// History in HA's shape: one list per entity. Temperatures wander around the current value
  /// with a daily rhythm; the water meter rises with morning and evening use.
  List<List<Map<String, Object?>>> _history(Uri url) {
    final now = clock();
    final segs = url.pathSegments;
    final start = DateTime.tryParse(Uri.decodeComponent(segs.last))?.toLocal() ?? now.subtract(const Duration(days: 1));
    final end = DateTime.tryParse(url.queryParameters['end_time'] ?? '')?.toLocal() ?? now;
    final ids = (url.queryParameters['filter_entity_id'] ?? '').split(',').where((s) => s.isNotEmpty);
    final span = end.difference(start);
    final step = span > const Duration(days: 3) ? const Duration(hours: 3) : const Duration(minutes: 30);
    final out = <List<Map<String, Object?>>>[];
    for (final id in ids) {
      final e = reader.entities[id];
      if (e == null) continue;
      final series = <Map<String, Object?>>[];
      final seed = id.hashCode % 100 / 100;
      if (id == 'sensor.wodomierz') {
        var m = (double.tryParse(e.state) ?? 0) - span.inHours * 0.012;
        for (var t = start; t.isBefore(end); t = t.add(const Duration(hours: 1))) {
          final h = t.hour;
          m +=
              (h >= 6 && h <= 8
                  ? 0.045
                  : h >= 18 && h <= 22
                  ? 0.03
                  : h < 6
                  ? 0.0
                  : 0.008) *
              (1 + 0.35 * math.sin(t.day * 1.7) + (t.weekday >= 6 ? 0.25 : 0)); // some days use more
          series.add({'state': m.toStringAsFixed(3), 'last_changed': t.toUtc().toIso8601String()});
        }
      } else if (id.startsWith('climate.')) {
        final cur = (e.attributes['current_temperature'] as num?)?.toDouble() ?? 20;
        for (var t = start; t.isBefore(end); t = t.add(step)) {
          series.add({
            'state': 'heat',
            'attributes': {'current_temperature': _wave(cur, t, now, seed)},
            'last_changed': t.toUtc().toIso8601String(),
          });
        }
      } else {
        final cur = double.tryParse(e.state);
        final unit = e.unit;
        if (cur != null && unit == 'W') {
          for (var t = start; t.isBefore(end); t = t.add(const Duration(minutes: 15))) {
            series.add({
              'entity_id': id,
              'state': _powerWave(id, cur, t, now, seed).toStringAsFixed(0),
              'last_changed': t.toUtc().toIso8601String(),
            });
          }
        } else if (cur == null || unit != '°C') {
          series.add({'entity_id': id, 'state': e.state, 'last_changed': now.toUtc().toIso8601String()});
        } else {
          for (var t = start; t.isBefore(end); t = t.add(step)) {
            series.add({
              'entity_id': id,
              'state': _wave(cur, t, now, seed).toStringAsFixed(1),
              'last_changed': t.toUtc().toIso8601String(),
            });
          }
        }
      }
      if (series.isNotEmpty) series.first['entity_id'] = id;
      out.add(series);
    }
    return out;
  }

  /// Daytime PV / grid / battery-ish curve ending near [current].
  static double _powerWave(String id, double current, DateTime t, DateTime now, double seed) {
    final hour = t.hour + t.minute / 60;
    final sun = hour < 6 || hour > 20 ? 0.05 : math.sin((hour - 6) / 14 * math.pi).clamp(0.0, 1.0);
    final noise = 0.08 * math.sin(t.millisecondsSinceEpoch / 600000 + seed * 9);
    if (id.contains('battery') || id.contains('akumulator')) {
      final charge = hour >= 10 && hour <= 15 ? current.abs() * (0.4 + sun * 0.5) : -current.abs() * 0.35 * (1 - sun);
      return charge + current * noise;
    }
    if (id.contains('power_meter') || id.contains('grid') || id.contains('siec') || id.contains('pomiar_mocy')) {
      // Positive = export when sun is high.
      return current.sign * (current.abs() * (0.3 + sun * 0.9) + current.abs() * noise);
    }
    return (current.abs() * (0.15 + sun * 0.95) * (1 + noise)).clamp(0.0, current.abs() * 1.2);
  }

  /// Daily rhythm plus a slow drift, anchored so the series ends at the current value.
  static double _wave(double current, DateTime t, DateTime now, double seed) {
    double at(DateTime x) {
      final daily = math.sin((x.hour + x.minute / 60 - 9) / 24 * 2 * math.pi);
      final drift = math.sin(x.millisecondsSinceEpoch / 3600000 / 37 + seed * 6);
      return 0.7 * daily + 0.4 * drift;
    }

    return double.parse((current + at(t) - at(now)).toStringAsFixed(2));
  }

  List<Map<String, Object?>> _forecast(String type) {
    final now = clock();
    const conditions = ['partlycloudy', 'cloudy', 'rainy', 'cloudy', 'sunny', 'partlycloudy', 'snowy', 'cloudy'];
    if (type == 'hourly') {
      final first = DateTime(now.year, now.month, now.day, now.hour + 1);
      return [
        for (var i = 0; i < 30; i++)
          {
            'datetime': first.add(Duration(hours: i)).toUtc().toIso8601String(),
            'condition': conditions[(i ~/ 5) % conditions.length],
            'temperature': double.parse((3 + 3 * math.sin((first.hour + i - 9) / 24 * 2 * math.pi)).toStringAsFixed(1)),
            'precipitation': i % 7 == 3 ? 0.4 : 0.0,
            'precipitation_probability': (i * 13) % 60,
            'wind_speed': 10 + (i % 5) * 2.5,
            'wind_bearing': 200 + i * 3,
            'humidity': 80 + i % 10,
          },
      ];
    }
    final today = DateTime(now.year, now.month, now.day, 12);
    return [
      for (var d = 0; d < 7; d++)
        {
          'datetime': today.add(Duration(days: d)).toUtc().toIso8601String(),
          'condition': conditions[d % conditions.length],
          'temperature': [5.1, 4.2, 2.8, 6.0, 7.3, 3.9, 1.2][d],
          'templow': [-0.4, 0.8, -1.9, 1.5, 2.2, -2.6, -4.1][d],
          'precipitation': [0.0, 1.8, 4.2, 0.6, 0.0, 0.2, 2.4][d],
          'precipitation_probability': [10, 60, 85, 40, 5, 20, 70][d],
          'wind_speed': [12.0, 18.5, 24.1, 14.2, 9.0, 11.3, 20.6][d],
          'wind_bearing': 180 + d * 20,
          'humidity': 82,
        },
    ];
  }
}

/// [HaReader] with fixed demo states: never connects, services change states in memory.
class DemoHaReader extends HaReader {
  DemoHaReader(super.config, List<HaEntity> states) {
    entities = {for (final e in states) e.id: e};
    fresh = true;
    status = 'Demo';
  }

  @override
  Future<void> start() async {
    fresh = true;
    status = 'Demo';
    notifyListeners();
  }

  void _set(String id, String state, [Map<String, dynamic>? attrs, DateTime? at]) {
    final old = entities[id];
    if (old == null) return;
    entities = {
      ...entities,
      id: HaEntity({
        'entity_id': id,
        'state': state,
        'attributes': {...old.attributes, ...?attrs},
        'last_updated': (at ?? DateTime.now()).toUtc().toIso8601String(),
      }),
    };
    notifyListeners();
  }

  /// What HA would do for `POST /api/services/<domain>/<service>`.
  void service(String domain, String service, String? id, Map<String, dynamic> data, DateTime now) {
    if (id == null) return;
    final e = entities[id];
    if (e == null) return;
    switch ((domain, service)) {
      case ('scene', 'turn_on'):
        _set(id, now.toUtc().toIso8601String(), null, now);
      case (_, 'toggle'):
        _set(id, e.state == 'on' ? 'off' : 'on', null, now);
      case (_, 'turn_on'):
        _set(id, 'on', null, now);
      case (_, 'turn_off'):
        _set(id, 'off', null, now);
      case ('climate', 'set_temperature'):
        final target = (data['temperature'] as num?)?.toDouble();
        final cur = (e.attributes['current_temperature'] as num?)?.toDouble() ?? 20;
        if (target != null) {
          _set(id, 'heat', {'temperature': target, 'hvac_action': cur + 0.15 < target ? 'heating' : 'idle'}, now);
        }
      case ('select', 'select_option'):
        final option = data['option'];
        if (option is String) _set(id, option, null, now);
      case ('lock', 'lock'):
        _set(id, 'locked', null, now);
      case ('lock', 'unlock'):
        _set(id, 'unlocked', null, now);
    }
  }
}

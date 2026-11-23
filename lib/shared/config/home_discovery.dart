import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/ha/ha_reader.dart';
import 'ha_config.dart';
import 'home_config.dart';

/// One HA area with the entities assigned to it (directly or through its device).
class HaArea {
  final String id;
  final String name;
  final String? floorId;
  final List<String> entities;
  const HaArea(this.id, this.name, {this.floorId, this.entities = const []});
}

/// Areas and floors as HA knows them.
class HaLayout {
  final List<FloorRef> floors;
  final List<HaArea> areas;
  const HaLayout({this.floors = const [], this.areas = const []});
  static const none = HaLayout();
}

/// Areas + floors through one template render (`POST /api/template`), no WebSocket registry.
/// HA answers templates only for admin tokens; a non-admin token gets 401 and discovery runs
/// without areas. Floors need HA 2024.4+; older HA → retried without floors.
class HaLayoutApi {
  final HaConfig config;
  final http.Client Function() clientFactory;
  HaLayoutApi(this.config, {http.Client Function()? clientFactory}) : clientFactory = clientFactory ?? http.Client.new;

  static const withFloors = '''
{%- set ns = namespace(areas=[], floors=[]) -%}
{%- for f in floors() -%}{%- set ns.floors = ns.floors + [{'id': f, 'name': floor_name(f)}] -%}{%- endfor -%}
{%- for a in areas() -%}{%- set ns.areas = ns.areas + [{'id': a, 'name': area_name(a), 'floor': floor_id(a), 'entities': area_entities(a)}] -%}{%- endfor -%}
{{ {'floors': ns.floors, 'areas': ns.areas} | tojson }}''';

  static const areasOnly = '''
{%- set ns = namespace(areas=[]) -%}
{%- for a in areas() -%}{%- set ns.areas = ns.areas + [{'id': a, 'name': area_name(a), 'entities': area_entities(a)}] -%}{%- endfor -%}
{{ {'floors': [], 'areas': ns.areas} | tojson }}''';

  /// Never throws: without areas discovery still works from entity states alone.
  Future<HaLayout> fetch() async {
    if (config.error != null) return HaLayout.none;
    for (final template in [withFloors, areasOnly]) {
      final layout = await _render(template);
      if (layout != null) return layout;
    }
    return HaLayout.none;
  }

  Future<HaLayout?> _render(String template) async {
    final client = clientFactory();
    try {
      final r = await client
          .post(
            config.endpoint('/api/template'),
            headers: {'Authorization': 'Bearer ${config.token}', 'Content-Type': 'application/json'},
            body: jsonEncode({'template': template}),
          )
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      return parse(jsonDecode(utf8.decode(r.bodyBytes)));
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  static HaLayout? parse(Object? j) {
    if (j is! Map) return null;
    String? s(Object? v) => v is String && v.isNotEmpty ? v : null;
    return HaLayout(
      floors: [
        for (final f in j['floors'] as List? ?? const [])
          if (f is Map && s(f['id']) != null) FloorRef(s(f['id'])!, s(f['name']) ?? s(f['id'])!),
      ],
      areas: [
        for (final a in j['areas'] as List? ?? const [])
          if (a is Map && s(a['id']) != null)
            HaArea(
              s(a['id'])!,
              s(a['name']) ?? s(a['id'])!,
              floorId: s(a['floor']),
              entities: [
                for (final e in a['entities'] as List? ?? const [])
                  if (e is String) e,
              ],
            ),
      ],
    );
  }
}

/// Known eBUS (Vaillant / ebusd MQTT) entities: ebusd names them the same in every house.
const kEbusdOutdoor = [
  'sensor.ebusd_broadcast_outsidetemp',
  'sensor.ebusd_bai_outdoorstempsensor_temp',
  'sensor.ebusd_700_displayedoutsidetemp',
];
const kEbusdOutdoorAverage = 'number.ebusd_700_outsidetempavg';
const kEbusdHouse = HouseIds(
  hotWater: 'sensor.ebusd_700_hwcstoragetemp',
  boilerFlow: 'sensor.ebusd_bai_flowtemp_temp',
  boilerReturn: 'sensor.ebusd_bai_returntemp_temp',
  circuitFlow: 'sensor.ebusd_700_hc1flowtemp',
  circuitDesired: 'sensor.ebusd_700_hc1actualflowtempdesired',
);

/// Builds a full [HomeConfig] from what HA has. Deterministic (sorted), so the same HA
/// always gives the same screens.
HomeConfig discoverHome(Map<String, HaEntity> entities, [HaLayout layout = HaLayout.none]) {
  final all = entities.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  bool ok(HaEntity e) => e.state != 'unavailable';
  Iterable<HaEntity> domain(String d) => all.where((e) => e.id.startsWith('$d.') && ok(e));
  String? dc(HaEntity e) => e.attributes['device_class'] as String?;

  // Rooms: areas with a thermostat or a room thermometer (temperature + humidity), then
  // every thermostat that is in no such area.
  final floors = layout.floors;
  final rooms = <RoomHaMap>[];
  final usedClimates = <String>{};
  for (final area in layout.areas) {
    final inArea = [for (final id in area.entities) ?entities[id]].where(ok).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final climate = inArea.where((e) => e.id.startsWith('climate.')).firstOrNull;
    final temps = inArea.where((e) => e.id.startsWith('sensor.') && dc(e) == 'temperature' && !_technical(e)).toList();
    final hums = inArea.where((e) => e.id.startsWith('sensor.') && dc(e) == 'humidity').toList();
    if (climate == null && (temps.isEmpty || hums.isEmpty)) continue;
    // Prefer a thermometer that also measures humidity (same device prefix).
    final temp = temps.where((t) => hums.any((h) => _prefix(h.id) == _prefix(t.id))).firstOrNull ?? temps.firstOrNull;
    final hum = temp == null
        ? hums.firstOrNull
        : (hums.where((h) => _prefix(h.id) == _prefix(temp.id)).firstOrNull ?? hums.firstOrNull);
    if (climate != null) usedClimates.add(climate.id);
    rooms.add(
      RoomHaMap(
        id: slug(area.id),
        name: area.name,
        floorId: area.floorId ?? (floors.isEmpty ? kDefaultFloor.id : floors.first.id),
        icon: guessRoomIcon(area.name),
        temperature: temp?.id,
        humidity: hum?.id,
        climate: climate?.id,
      ),
    );
  }
  for (final c in domain('climate')) {
    if (usedClimates.contains(c.id)) continue;
    final name = cleanThermostatName(c.name);
    rooms.add(
      RoomHaMap(
        id: slug(c.id.substring('climate.'.length)),
        name: name,
        floorId: floors.isEmpty ? kDefaultFloor.id : floors.first.id,
        icon: guessRoomIcon(name),
        climate: c.id,
      ),
    );
  }

  // House sensors.
  final outdoor = <String>[
    for (final id in kEbusdOutdoor)
      if (entities.containsKey(id)) id,
    for (final e in domain('sensor'))
      if (dc(e) == 'temperature' && _outdoorName(e) && !kEbusdOutdoor.contains(e.id)) e.id,
  ];
  final weather = domain('weather').firstOrNull?.id;
  final ebusd = kEbusdHouse;
  String? has(String? id) => id != null && entities.containsKey(id) ? id : null;
  final house = HouseIds(
    outdoor: outdoor,
    outdoorAverage: has(kEbusdOutdoorAverage),
    weather: weather,
    hotWater: has(ebusd.hotWater),
    boilerFlow: has(ebusd.boilerFlow),
    boilerReturn: has(ebusd.boilerReturn),
    circuitFlow: has(ebusd.circuitFlow),
    circuitDesired: has(ebusd.circuitDesired),
  );

  // Controls: everything usable, alphabetical. Switches only from areas (integrations
  // create many technical switches), unless HA has no areas at all.
  final inSomeArea = {for (final a in layout.areas) ...a.entities};
  ControlItem item(HaEntity e) => ControlItem(e.id, e.name);
  // Scenes: Hue room scenes when there are any (the others are often helper scenes used by
  // automations), else all.
  final hue = domain('scene').where((e) => e.attributes['group_name'] is String).toList();
  final scenes = (hue.isNotEmpty ? hue : domain('scene')).map(item).toList()..sort(_byLabel);
  final lights = domain('light').where((e) => e.attributes['entity_id'] is! List && !_unnamed(e)).map(item).toList()
    ..sort(_byLabel);
  final switches =
      domain('switch')
          .where((e) => !_technical(e) && (inSomeArea.isEmpty ? dc(e) == 'outlet' : inSomeArea.contains(e.id)))
          .map(item)
          .toList()
        ..sort(_byLabel);

  // Water meter: the house meter reading (m³, total_increasing) — the biggest one, so day /
  // month counters and irrigation meters are not taken for it.
  final meters = domain('sensor').where(
    (e) =>
        dc(e) == 'water' &&
        e.attributes['state_class'] == 'total_increasing' &&
        e.unit == 'm³' &&
        !_notHouseMeter.hasMatch(e.id) &&
        double.tryParse(e.state) != null,
  );
  final meter = meters.isEmpty ? null : meters.reduce((a, b) => double.parse(b.state) > double.parse(a.state) ? b : a);
  WaterSetup? water;
  if (meter != null) {
    final object = meter.id.substring('sensor.'.length);
    // Siblings share the meter's id (`sensor.<meter>_…`); the shortest id wins among matches.
    String? sibling(String domain, bool Function(HaEntity) test) {
      final found = all.where((e) => e.id.startsWith('$domain.${object}_') && ok(e) && test(e)).toList()
        ..sort((a, b) => a.id.length.compareTo(b.id.length));
      return found.firstOrNull?.id;
    }

    bool litres(HaEntity e) => e.unit == 'L';
    water = WaterSetup(
      meter: meter.id,
      today: sibling('sensor', (e) => litres(e) && _today.hasMatch(e.id)),
      month: sibling('sensor', (e) => litres(e) && _month.hasMatch(e.id) && !e.id.contains('temu')),
      flow: sibling('sensor', (e) => dc(e) == 'volume_flow_rate' || e.unit == 'L/h' || e.unit == 'm³/h'),
      running: sibling('binary_sensor', (_) => true),
      alarms: sibling('sensor', (e) => e.id.contains('alarm')),
      battery: sibling('sensor', (e) => dc(e) == 'battery' || _battery.hasMatch(e.id)),
      rssi: sibling('sensor', (e) => dc(e) == 'signal_strength' || e.id.contains('rssi')),
      leak: domain('binary_sensor').where((e) => dc(e) == 'moisture').firstOrNull?.id,
    );
  }

  // FordPass car.
  FordSetup? ford;
  for (final e in all) {
    final m = RegExp(r'^sensor\.fordpass_([a-z0-9]{17})_').firstMatch(e.id);
    if (m != null) {
      ford = FordSetup(m.group(1)!);
      break;
    }
  }

  return HomeConfig(
    floors: floors,
    rooms: rooms,
    house: house,
    scenes: scenes,
    switches: switches,
    lights: lights,
    water: water,
    ford: ford,
  );
}

int _byLabel(ControlItem a, ControlItem b) => a.label.toLowerCase().compareTo(b.label.toLowerCase());

/// `sensor.0x1000000000001111_temperature` → `sensor.0x1000000000001111`.
String _prefix(String id) {
  final i = id.lastIndexOf('_');
  return i < 0 ? id : id.substring(0, i);
}

final _notHouseMeter = RegExp(r'podlew|irrig|sprinkl|ogrod|garden|dzien|dzis|today|daily|day|miesi|month|tydz|week');
final _today = RegExp(r'dzis|today|dzien|day');
final _month = RegExp(r'miesi|month');
final _battery = RegExp(r'batter|bateri');

/// Zigbee lights nobody named (`0x1000000000009907`).
bool _unnamed(HaEntity e) => RegExp(r'^0x[0-9a-f]{8,}$', caseSensitive: false).hasMatch(e.name.trim());

bool _technical(HaEntity e) {
  final s = '${e.id} ${e.name}'.toLowerCase();
  return RegExp(
    r'chip|cpu|processor|soc_temp|battery|bateri|inverter|inwerter|ebusd|fordpass|router|nas|disk|_internal|wewnętrzn',
  ).hasMatch(s);
}

bool _outdoorName(HaEntity e) {
  final s = '${e.id} ${e.name}'.toLowerCase();
  return RegExp(r'outdoor|outside|exterior|zewn|na_dworze|na dworze|ogród|ogrod').hasMatch(s) && !_technical(e);
}

/// `Salon termostat`, `SalonTermo`, `Thermostat Kitchen` → readable room name.
String cleanThermostatName(String name) {
  var n = name
      .replaceAll(RegExp(r'\b(thermostat|termostat|głowica|glowica|grzejnik|radiator|trv)\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'termo$|thermo$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[\s_\-·]+'), ' ')
      .trim();
  if (n.isEmpty) n = name.trim();
  return n[0].toUpperCase() + n.substring(1);
}

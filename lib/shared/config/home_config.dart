/// What Kassandra shows for one household: rooms, controls, cameras and the optional
/// modules (water meter, solar, car, boiler). Nothing household-specific lives in code.
///
/// Sources, strongest first:
///  1. `assets/config/home.json` (local, git-ignored; see `docs/home.example.json`),
///  2. discovery from Home Assistant ([HomeDiscovery]) for every section the file leaves out.
///
/// Screens read the active configuration through [Home.config].
library;

/// One floor (tab row on Dom).
class FloorRef {
  final String id;
  final String name;
  const FloorRef(this.id, this.name);

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

/// One room on Dom / Ogrzewanie.
class RoomHaMap {
  final String id;
  final String name;
  final String floorId;

  /// sofa · door · bath · car · bed · desk · person.
  final String icon;

  /// `sensor.*` temperature; when null the thermostat's `current_temperature` is used.
  final String? temperature;
  final String? humidity;

  /// `climate.*` — heating state, setpoint and the − / + control on Ogrzewanie.
  final String? climate;

  /// Short label for narrow places (chart legend); defaults to [name].
  final String? heatingLabel;

  const RoomHaMap({
    required this.id,
    required this.name,
    required this.floorId,
    required this.icon,
    this.temperature,
    this.humidity,
    this.climate,
    this.heatingLabel,
  });

  factory RoomHaMap.fromJson(Map<String, dynamic> j, String defaultFloor) {
    final name = _str(j['name']) ?? _str(j['id']) ?? 'Pokój';
    return RoomHaMap(
      id: _str(j['id']) ?? slug(name),
      name: name,
      floorId: _str(j['floor']) ?? defaultFloor,
      icon: _str(j['icon']) ?? guessRoomIcon(name),
      temperature: _str(j['temperature']),
      humidity: _str(j['humidity']),
      climate: _str(j['climate']),
      heatingLabel: _str(j['label']),
    );
  }

  Map<String, Object?> toJson() => _compact({
    'id': id,
    'name': name,
    'floor': floorId,
    'icon': icon,
    'temperature': temperature,
    'humidity': humidity,
    'climate': climate,
    'label': heatingLabel,
  });
}

/// A scene, switch or light row.
class ControlItem {
  final String entityId;
  final String label;
  const ControlItem(this.entityId, this.label);

  String get domain => entityId.split('.').first;

  static ControlItem? fromJson(Object? j) {
    if (j is String && j.contains('.')) return ControlItem(j, j.split('.').last);
    if (j is! Map) return null;
    final id = _str(j['entity']);
    if (id == null) return null;
    return ControlItem(id, _str(j['label']) ?? id.split('.').last);
  }

  Map<String, Object?> toJson() => {'entity': entityId, 'label': label};

  @override
  bool operator ==(Object other) => other is ControlItem && other.entityId == entityId && other.label == label;
  @override
  int get hashCode => Object.hash(entityId, label);
}

/// House-level sensors (Dom KPI strip, Pogoda, Ogrzewanie footer). All optional.
class HouseIds {
  /// Outdoor temperature sensors in priority order (first available wins).
  final List<String> outdoor;
  final String? outdoorAverage;
  final String? weather;
  final String? hotWater;
  final String? boilerFlow;
  final String? boilerReturn;
  final String? circuitFlow;
  final String? circuitDesired;

  const HouseIds({
    this.outdoor = const [],
    this.outdoorAverage,
    this.weather,
    this.hotWater,
    this.boilerFlow,
    this.boilerReturn,
    this.circuitFlow,
    this.circuitDesired,
  });

  factory HouseIds.fromJson(Map<String, dynamic> j) => HouseIds(
    outdoor: _strList(j['outdoor']),
    outdoorAverage: _str(j['outdoorAverage']),
    weather: _str(j['weather']),
    hotWater: _str(j['hotWater']),
    boilerFlow: _str(j['boilerFlow']),
    boilerReturn: _str(j['boilerReturn']),
    circuitFlow: _str(j['circuitFlow']),
    circuitDesired: _str(j['circuitDesired']),
  );

  Map<String, Object?> toJson() => _compact({
    'outdoor': outdoor.isEmpty ? null : outdoor,
    'outdoorAverage': outdoorAverage,
    'weather': weather,
    'hotWater': hotWater,
    'boilerFlow': boilerFlow,
    'boilerReturn': boilerReturn,
    'circuitFlow': circuitFlow,
    'circuitDesired': circuitDesired,
  });

  /// Fields set here win; the rest come from [base].
  HouseIds over(HouseIds base) => HouseIds(
    outdoor: outdoor.isNotEmpty ? outdoor : base.outdoor,
    outdoorAverage: outdoorAverage ?? base.outdoorAverage,
    weather: weather ?? base.weather,
    hotWater: hotWater ?? base.hotWater,
    boilerFlow: boilerFlow ?? base.boilerFlow,
    boilerReturn: boilerReturn ?? base.boilerReturn,
    circuitFlow: circuitFlow ?? base.circuitFlow,
    circuitDesired: circuitDesired ?? base.circuitDesired,
  );
}

/// Which half of a dual-lens frame the PTZ motor turns.
enum PtzLens { whole, top, bottom }

class CameraSetup {
  /// Display name (default: cleaned-up friendly name).
  final String? name;

  /// Lens turned by `onvif.ptz`; null = the camera does not turn.
  final PtzLens? ptz;

  /// Camera mounted / reporting mirrored: ◀ must send RIGHT.
  final bool invertPan;

  const CameraSetup({this.name, this.ptz, this.invertPan = false});

  factory CameraSetup.fromJson(Map<String, dynamic> j) => CameraSetup(
    name: _str(j['name']),
    ptz: switch (_str(j['ptz'])) {
      'whole' || 'true' => PtzLens.whole,
      'top' => PtzLens.top,
      'bottom' => PtzLens.bottom,
      _ => j['ptz'] == true ? PtzLens.whole : null,
    },
    invertPan: j['invertPan'] == true,
  );

  Map<String, Object?> toJson() => _compact({'name': name, 'ptz': ptz?.name, 'invertPan': invertPan ? true : null});
}

/// Water meter (any `device_class: water`, `total_increasing` sensor in m³).
class WaterSetup {
  final String meter;
  final String? today, month, flow, running, alarms, battery, rssi, leak;

  const WaterSetup({
    required this.meter,
    this.today,
    this.month,
    this.flow,
    this.running,
    this.alarms,
    this.battery,
    this.rssi,
    this.leak,
  });

  static WaterSetup? fromJson(Object? j) {
    if (j is! Map) return null;
    final meter = _str(j['meter']);
    if (meter == null) return null;
    return WaterSetup(
      meter: meter,
      today: _str(j['today']),
      month: _str(j['month']),
      flow: _str(j['flow']),
      running: _str(j['running']),
      alarms: _str(j['alarms']),
      battery: _str(j['battery']),
      rssi: _str(j['rssi']),
      leak: _str(j['leak']),
    );
  }

  Map<String, Object?> toJson() => _compact({
    'meter': meter,
    'today': today,
    'month': month,
    'flow': flow,
    'running': running,
    'alarms': alarms,
    'battery': battery,
    'rssi': rssi,
    'leak': leak,
  });
}

/// Solar inverter, battery and grid meter. Keys: see `docs/home.example.json`; the PV tab
/// appears when `powerAc` exists in HA.
class SolarSetup {
  final Map<String, String> ids;
  const SolarSetup(this.ids);

  static const keys = [
    'powerAc', 'powerDc', 'daily', 'monthly', 'yearly', 'total', 'efficiency', 'temp', 'state', //
    'pvLink', 'pv1Current', 'pv2Voltage', 'pv2Current', //
    'battSoc', 'battPower', 'battPackPower', 'battChargeDay', 'battDischargeDay', //
    'gridPower', 'gridImport', 'gridDay', 'gridKwh', 'meterUse', 'meterExport', 'meterStatus',
  ];

  /// Entity for [key], or a placeholder that never exists in HA (renders as „—”).
  String operator [](String key) => ids[key] ?? 'sensor.kassandra_missing_$key';

  List<String> get watched => [
    for (final k in keys)
      if (ids[k] != null) ids[k]!,
  ];

  /// Card title and footer (`"name": "Inwerter SUN2000"`, `"source": "Huawei · FusionSolar · HA"`).
  String get name => ids['name'] ?? 'Inwerter';
  String get source => ids['source'] ?? 'Fotowoltaika · Home Assistant';

  static SolarSetup? fromJson(Object? j) {
    if (j is! Map) return null;
    final ids = <String, String>{
      for (final e in j.entries)
        if (e.key is String && _str(e.value) != null) e.key as String: _str(e.value)!,
    };
    return ids.isEmpty ? null : SolarSetup(ids);
  }

  Map<String, Object?> toJson() => {
    for (final k in [...keys, 'name', 'source'])
      if (ids[k] != null) k: ids[k],
  };
}

/// Car through the FordPass integration (entities `*.fordpass_<vin>_*`).
class FordSetup {
  final String vin;

  /// Shown under the controls, e.g. „Ford · Kuga PHEV”.
  final String? name;
  const FordSetup(this.vin, {this.name});
}

/// The whole household. Sections left null are filled by discovery.
class HomeConfig {
  final List<FloorRef>? floors;
  final List<RoomHaMap>? rooms;
  final HouseIds house;
  final List<ControlItem>? scenes, switches, lights;

  /// Dom: quick switches and the favourite scenes row.
  final List<ControlItem>? quick, domScenes;
  final Map<String, CameraSetup> cameras;
  final WaterSetup? water;
  final SolarSetup? solar;
  final FordSetup? ford;

  /// Highest setpoint the − / + on the TV may set (kids…).
  final double setpointMax;

  /// Tabs to show, in order (labels as in the app). Null = every tab with data.
  final List<String>? tabs;

  /// Interface language: `pl` or `en` (null = the TV's language).
  final String? language;

  const HomeConfig({
    this.floors,
    this.rooms,
    this.house = const HouseIds(),
    this.scenes,
    this.switches,
    this.lights,
    this.quick,
    this.domScenes,
    this.cameras = const {},
    this.water,
    this.solar,
    this.ford,
    this.setpointMax = 24,
    this.tabs,
    this.language,
  });

  static const empty = HomeConfig();

  factory HomeConfig.fromJson(Map<String, dynamic> j) {
    final floors = j['floors'] is List
        ? [
            for (final f in j['floors'] as List)
              if (f is Map && _str(f['id']) != null) FloorRef(_str(f['id'])!, _str(f['name']) ?? _str(f['id'])!),
          ]
        : null;
    final firstFloor = (floors == null || floors.isEmpty) ? kDefaultFloor.id : floors.first.id;
    List<ControlItem>? items(Object? v) => v is List ? [for (final i in v) ?ControlItem.fromJson(i)] : null;
    final controls = j['controls'] is Map ? j['controls'] as Map : const {};
    final dom = j['dom'] is Map ? j['dom'] as Map : const {};
    final heating = j['heating'] is Map ? j['heating'] as Map : const {};
    final ford = j['ford'] is Map ? _str((j['ford'] as Map)['vin']) : _str(j['ford']);
    final fordName = j['ford'] is Map ? _str((j['ford'] as Map)['name']) : null;
    return HomeConfig(
      floors: floors,
      rooms: j['rooms'] is List
          ? [
              for (final r in j['rooms'] as List)
                if (r is Map) RoomHaMap.fromJson(Map<String, dynamic>.from(r), firstFloor),
            ]
          : null,
      house: j['house'] is Map ? HouseIds.fromJson(Map<String, dynamic>.from(j['house'] as Map)) : const HouseIds(),
      scenes: items(controls['scenes']),
      switches: items(controls['switches']),
      lights: items(controls['lights']),
      quick: items(dom['quick']),
      domScenes: items(dom['scenes']),
      cameras: j['cameras'] is Map
          ? {
              for (final e in (j['cameras'] as Map).entries)
                if (e.value is Map) '${e.key}': CameraSetup.fromJson(Map<String, dynamic>.from(e.value as Map)),
            }
          : const {},
      water: WaterSetup.fromJson(j['water']),
      solar: SolarSetup.fromJson(j['solar']),
      ford: ford == null ? null : FordSetup(ford.toLowerCase(), name: fordName),
      setpointMax: (heating['setpointMax'] as num?)?.toDouble() ?? 24,
      tabs: j['tabs'] is List ? _strList(j['tabs']) : null,
      language: _str(j['language']),
    );
  }

  Map<String, Object?> toJson() => _compact({
    'floors': floors?.map((f) => f.toJson()).toList(),
    'rooms': rooms?.map((r) => r.toJson()).toList(),
    'house': house.toJson().isEmpty ? null : house.toJson(),
    'controls': _compact({
      'scenes': scenes?.map((c) => c.toJson()).toList(),
      'switches': switches?.map((c) => c.toJson()).toList(),
      'lights': lights?.map((c) => c.toJson()).toList(),
    }),
    'dom': _compact({
      'quick': quick?.map((c) => c.toJson()).toList(),
      'scenes': domScenes?.map((c) => c.toJson()).toList(),
    }),
    'cameras': cameras.isEmpty ? null : {for (final e in cameras.entries) e.key: e.value.toJson()},
    'water': water?.toJson(),
    'solar': solar?.toJson(),
    'ford': ford == null ? null : _compact({'vin': ford!.vin, 'name': ford!.name}),
    'heating': setpointMax == 24 ? null : {'setpointMax': setpointMax},
    'tabs': tabs,
    'language': language,
  });

  /// Sections set here win; the missing ones come from [base] (usually discovery).
  HomeConfig over(HomeConfig base) => HomeConfig(
    floors: floors ?? base.floors,
    rooms: rooms ?? base.rooms,
    house: house.over(base.house),
    scenes: scenes ?? base.scenes,
    switches: switches ?? base.switches,
    lights: lights ?? base.lights,
    quick: quick ?? base.quick,
    domScenes: domScenes ?? base.domScenes,
    cameras: {...base.cameras, ...cameras},
    water: water ?? base.water,
    solar: solar ?? base.solar,
    ford: ford ?? base.ford,
    setpointMax: setpointMax,
    tabs: tabs ?? base.tabs,
    language: language ?? base.language,
  );

  // Resolved views (never null) for the screens.
  List<FloorRef> get floorList => (floors == null || floors!.isEmpty) ? const [kDefaultFloor] : floors!;
  List<RoomHaMap> get roomList => rooms ?? const [];
  List<ControlItem> get sceneList => scenes ?? const [];
  List<ControlItem> get switchList => switches ?? const [];
  List<ControlItem> get lightList => lights ?? const [];
  List<ControlItem> get quickList => quick ?? switchList.take(3).toList();
  List<ControlItem> get domSceneList => domScenes ?? sceneList.take(4).toList();
}

const kDefaultFloor = FloorRef('dom', 'Dom');

/// The configuration the screens use. Set once at start-up and again when discovery
/// finishes; widgets that depend on it are rebuilt by the app shell.
abstract final class Home {
  static HomeConfig config = HomeConfig.empty;
}

/// Room icon from a (Polish or English) room name.
String guessRoomIcon(String name) {
  final n = name.toLowerCase();
  bool any(List<String> w) => w.any(n.contains);
  if (any(['łazien', 'lazien', 'bath', 'wc', 'toalet'])) return 'bath';
  if (any(['sypial', 'bed'])) return 'bed';
  if (any(['salon', 'living', 'kuchni', 'kitchen', 'jadal', 'dining'])) return 'sofa';
  if (any(['garaż', 'garaz', 'garage', 'warsztat'])) return 'car';
  if (any(['biur', 'gabinet', 'office', 'study'])) return 'desk';
  if (any(['sień', 'sien', 'korytarz', 'przedpok', 'hol', 'hall', 'wiatroł', 'entr'])) return 'door';
  return 'person';
}

/// `Łazienka na dole` → `lazienka_na_dole`.
String slug(String s) {
  const pl = {'ą': 'a', 'ć': 'c', 'ę': 'e', 'ł': 'l', 'ń': 'n', 'ó': 'o', 'ś': 's', 'ź': 'z', 'ż': 'z'};
  final lower = s.toLowerCase().split('').map((c) => pl[c] ?? c).join();
  return lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

List<String> _strList(Object? v) => v is List ? [for (final s in v) ?_str(s)] : const [];

Map<String, Object?> _compact(Map<String, Object?> m) => {
  for (final e in m.entries)
    if (e.value != null && !(e.value is Map && (e.value as Map).isEmpty)) e.key: e.value,
};

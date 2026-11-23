import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../../support/test_home.dart';

HaEntity _e(String id, String state, [Map<String, dynamic> attrs = const {}]) =>
    HaEntity({'entity_id': id, 'state': state, 'attributes': attrs});

Map<String, HaEntity> _states(List<HaEntity> list) => {for (final e in list) e.id: e};

class _Bundle extends CachingAssetBundle {
  final String? body;
  _Bundle(this.body);
  @override
  Future<ByteData> load(String key) async {
    if (body == null || key != kHomeConfigAsset) throw StateError('missing $key');
    return ByteData.sublistView(utf8.encode(body!));
  }
}

void main() {
  group('household file', () {
    final example = HomeConfig.fromJson(
      jsonDecode(File('docs/pl/home.example.json').readAsStringSync()) as Map<String, dynamic>,
    );
    final english = HomeConfig.fromJson(
      jsonDecode(File('docs/home.example.json').readAsStringSync()) as Map<String, dynamic>,
    );

    test('the English example has the same sections as the Polish one', () {
      expect(english.floorList.map((f) => f.name), ['Ground floor', 'First floor']);
      expect(english.roomList, hasLength(example.roomList.length));
      expect(english.roomList.where((r) => r.temperature == null), hasLength(2));
      expect(english.sceneList, hasLength(example.sceneList.length));
      expect(english.cameras['camera.gate_mainstream']!.ptz, PtzLens.bottom);
      expect(english.water!.leak, 'binary_sensor.laundry_leak');
      expect(english.solar!.watched, hasLength(SolarSetup.keys.length));
      expect(english.language, 'en');
      expect(english.tabs, example.tabs);
    });

    test('the published example parses into every section', () {
      expect(example.floorList.map((f) => f.name), ['Parter', 'Piętro']);
      expect(example.roomList, hasLength(5));
      final kuba = example.roomList.firstWhere((r) => r.id == 'pokoj_kuby');
      expect(kuba.floorId, 'pietro');
      expect(kuba.climate, 'climate.pokoj_kuby');
      expect(kuba.temperature, isNull); // thermostat-only room
      expect(kuba.heatingLabel, 'Kuba');
      expect(example.house.outdoor.first, 'sensor.ebusd_broadcast_outsidetemp');
      expect(example.house.weather, 'weather.forecast_home');
      expect(example.sceneList.first, const ControlItem('scene.salon_jasne', 'Salon · Jasne'));
      // Dom quick switches may be plain ids.
      expect(example.quickList.map((c) => c.entityId), ['switch.lampka_kredens', 'switch.oswietlenie_tarasu']);
      expect(example.domSceneList.map((c) => c.label), ['Jasne', 'Relaks']);
      final cam = example.cameras['camera.brama_mainstream']!;
      expect((cam.name, cam.ptz, cam.invertPan), ('Przed domem', PtzLens.bottom, true));
      expect(example.cameras['camera.ogrod']!.ptz, isNull);
      expect(example.water!.meter, 'sensor.wodomierz');
      expect(example.solar!['powerAc'], 'sensor.inverter_active_power');
      expect(example.solar!.watched, hasLength(SolarSetup.keys.length));
      expect(example.ford!.vin, '1fmcu9j90nua00000');
      expect(example.setpointMax, 23);
      expect(example.tabs, contains('boiler'));
    });

    test('toJson → fromJson keeps everything', () {
      final again = HomeConfig.fromJson(jsonDecode(jsonEncode(example.toJson())) as Map<String, dynamic>);
      expect(jsonEncode(again.toJson()), jsonEncode(example.toJson()));
    });

    test('a minimal file: defaults for the rest', () {
      final c = HomeConfig.fromJson({
        'rooms': [
          {'name': 'Łazienka na dole', 'climate': 'climate.lazienka'},
        ],
      });
      final r = c.roomList.single;
      expect(r.id, 'lazienka_na_dole');
      expect(r.icon, 'bath');
      expect(r.floorId, kDefaultFloor.id);
      expect(c.floorList, [kDefaultFloor]);
      expect(c.setpointMax, 24);
      expect(c.scenes, isNull); // left to discovery
      expect(c.water, isNull);
    });

    test('file sections win, the missing ones come from discovery', () {
      const file = HomeConfig(
        rooms: [RoomHaMap(id: 'a', name: 'A', floorId: 'dom', icon: 'bed', climate: 'climate.a')],
        house: HouseIds(weather: 'weather.mine'),
        cameras: {'camera.x': CameraSetup(name: 'Brama')},
        setpointMax: 22,
      );
      const found = HomeConfig(
        rooms: [RoomHaMap(id: 'b', name: 'B', floorId: 'dom', icon: 'bed')],
        house: HouseIds(weather: 'weather.other', outdoor: ['sensor.out']),
        lights: [ControlItem('light.l', 'L')],
        cameras: {
          'camera.x': CameraSetup(name: 'X'),
          'camera.y': CameraSetup(),
        },
        ford: FordSetup('vin'),
      );
      final c = file.over(found);
      expect(c.roomList.single.id, 'a');
      expect(c.house.weather, 'weather.mine');
      expect(c.house.outdoor, ['sensor.out']);
      expect(c.lightList.single.entityId, 'light.l');
      expect(c.cameras['camera.x']!.name, 'Brama');
      expect(c.cameras.keys, containsAll(['camera.x', 'camera.y']));
      expect(c.ford!.vin, 'vin');
      expect(c.setpointMax, 22);
    });

    test('room icons and ids from Polish and English names', () {
      expect(guessRoomIcon('Łazienka na górze'), 'bath');
      expect(guessRoomIcon('Bathroom'), 'bath');
      expect(guessRoomIcon('Sypialnia'), 'bed');
      expect(guessRoomIcon('Salon z kuchnią'), 'sofa');
      expect(guessRoomIcon('Garaż'), 'car');
      expect(guessRoomIcon('Gabinet'), 'desk');
      expect(guessRoomIcon('Przedpokój'), 'door');
      expect(guessRoomIcon('Pokój Kuby'), 'person');
      expect(slug('Łazienka na dole'), 'lazienka_na_dole');
      expect(slug('  Żółw & Kot! '), 'zolw_kot');
      expect(cleanThermostatName('Salon termostat'), 'Salon');
      expect(cleanThermostatName('Thermostat kitchen'), 'Kitchen');
      expect(cleanThermostatName('biurotermo'), 'Biuro');
      expect(cleanThermostatName('Termostat'), 'Termostat');
    });

    test('loadHomeFile: file, no file, broken file', () async {
      final ok = await loadHomeFile(bundle: _Bundle('{"heating": {"setpointMax": 21.5}}'));
      expect(ok!.setpointMax, 21.5);
      expect(await loadHomeFile(bundle: _Bundle(null)), isNull);
      Object? error;
      expect(await loadHomeFile(bundle: _Bundle('{not json'), onError: (e) => error = e), isNull);
      expect(error, isA<FormatException>());
      error = null;
      expect(await loadHomeFile(bundle: _Bundle('[1, 2]'), onError: (e) => error = e), isNull);
      expect(error, isNotNull);
    });
  });

  group('discovery from Home Assistant', () {
    final states = _states([
      // Room thermometer + humidity (same device) and a thermostat in area "salon".
      _e('sensor.0xaaa_temperature', '21.5', {'device_class': 'temperature', 'friendly_name': 'Salon T'}),
      _e('sensor.0xaaa_humidity', '44', {'device_class': 'humidity'}),
      _e('sensor.0xbbb_temperature', '22.0', {'device_class': 'temperature'}), // no humidity
      _e('climate.salon_trv', 'heat', {'friendly_name': 'Salon termostat', 'current_temperature': 21.4}),
      // Area with technical temperatures only (no thermostat, no humidity) → no room.
      _e('sensor.router_cpu_temperature', '55', {'device_class': 'temperature'}),
      // Thermostats outside any area → own rooms.
      _e('climate.kubatermo', 'heat', {'friendly_name': 'KubaTermo'}),
      _e('climate.lazienka_gora', 'heat', {'friendly_name': 'Łazienka góra thermostat'}),
      _e('climate.broken', 'unavailable'),
      // House.
      _e('sensor.ebusd_broadcast_outsidetemp', '3.5', {'device_class': 'temperature'}),
      _e('sensor.ogrod_temperatura_zewnetrzna', '4.0', {'device_class': 'temperature', 'friendly_name': 'Ogród'}),
      _e('number.ebusd_700_outsidetempavg', '4.1'),
      _e('sensor.ebusd_700_hwcstoragetemp', '48'),
      _e('weather.forecast_home', 'cloudy'),
      _e('weather.zz_other', 'sunny'),
      // Controls.
      _e('scene.salon_relaks', '2026-11-20T10:00:00+00:00', {'friendly_name': 'Salon Relaks'}),
      _e('scene.salon_jasne', 'unknown', {'friendly_name': 'Salon Jasne'}),
      _e('scene.mniej_niz_20', 'unknown', {'friendly_name': 'koko mniej niż 20.5'}),
      _e('light.salon', 'on', {'friendly_name': 'Salon'}),
      _e('light.all_lights', 'on', {
        'friendly_name': 'Wszystkie',
        'entity_id': ['light.salon'],
      }),
      _e('light.dead', 'unavailable', {'friendly_name': 'Dead'}),
      _e('switch.kredens', 'off', {'friendly_name': 'Kredens'}),
      _e('switch.fordpass_1fmcu9j90nua00000_elvehcharge', 'on'),
      _e('switch.adguard_filtering', 'on'),
      // Water meter and its siblings.
      _e('sensor.wodomierz', '123.456', {
        'device_class': 'water',
        'state_class': 'total_increasing',
        'unit_of_measurement': 'm³',
      }),
      _e('sensor.wodomierz_dzien', '0.366', {
        'device_class': 'water',
        'state_class': 'total_increasing',
        'unit_of_measurement': 'm³',
      }),
      _e('sensor.podlewacz', '9999', {
        'device_class': 'water',
        'state_class': 'total_increasing',
        'unit_of_measurement': 'm³',
      }),
      _e('sensor.wodomierz_zuzycie_dzis_litry', '366', {'device_class': 'water', 'unit_of_measurement': 'L'}),
      _e('sensor.wodomierz_zuzycie_miesiac_litry', '6784', {'device_class': 'water', 'unit_of_measurement': 'L'}),
      _e('sensor.wodomierz_zuzycie_miesiac_ha_litry', '6588', {'device_class': 'water', 'unit_of_measurement': 'L'}),
      _e('sensor.wodomierz_stan_miesiac_temu', '351.9', {'device_class': 'water', 'unit_of_measurement': 'm³'}),
      _e('sensor.wodomierz_flow', '0', {'unit_of_measurement': 'L/h'}),
      _e('sensor.wodomierz_battery', '9.5', {'device_class': 'battery'}),
      _e('sensor.wodomierz_rssi', '-80', {'device_class': 'signal_strength'}),
      _e('sensor.wodomierz_alarmy', 'brak'),
      _e('binary_sensor.wodomierz_leci', 'off'),
      _e('light.0x1000000000009907', 'off', {'friendly_name': '0x1000000000009907'}),
      _e('binary_sensor.pralnia_zalanie', 'off', {'device_class': 'moisture'}),
      // FordPass.
      _e('sensor.fordpass_1fmcu9j90nua00000_soc', '80'),
    ]);
    const layout = HaLayout(
      floors: [FloorRef('parter', 'Parter'), FloorRef('pietro', 'Piętro')],
      areas: [
        HaArea(
          'salon',
          'Salon',
          floorId: 'parter',
          entities: [
            'sensor.0xbbb_temperature',
            'sensor.0xaaa_temperature',
            'sensor.0xaaa_humidity',
            'climate.salon_trv',
            'switch.kredens',
            'light.salon',
          ],
        ),
        HaArea('serwerownia', 'Serwerownia', entities: ['sensor.router_cpu_temperature']),
        HaArea('kuchnia', 'Kuchnia'),
      ],
    );

    test('rooms: areas with a thermostat / thermometer, then lone thermostats', () {
      final c = discoverHome(states, layout);
      expect(c.roomList.map((r) => r.name), ['Salon', 'Kuba', 'Łazienka góra']);
      final salon = c.roomList.first;
      expect(salon.floorId, 'parter');
      expect(salon.icon, 'sofa');
      expect(salon.temperature, 'sensor.0xaaa_temperature'); // the one with humidity
      expect(salon.humidity, 'sensor.0xaaa_humidity');
      expect(salon.climate, 'climate.salon_trv');
      final kuba = c.roomList[1];
      expect(kuba.climate, 'climate.kubatermo');
      expect(kuba.temperature, isNull);
      expect(kuba.floorId, 'parter'); // first floor when the thermostat has no area
      expect(c.roomList[2].icon, 'bath');
      expect(c.floorList.map((f) => f.id), ['parter', 'pietro']);
    });

    test('house sensors, controls, water meter and car', () {
      final c = discoverHome(states, layout);
      expect(c.house.outdoor, ['sensor.ebusd_broadcast_outsidetemp', 'sensor.ogrod_temperatura_zewnetrzna']);
      expect(c.house.outdoorAverage, 'number.ebusd_700_outsidetempavg');
      expect(c.house.hotWater, 'sensor.ebusd_700_hwcstoragetemp');
      expect(c.house.boilerFlow, isNull); // not in this HA
      expect(c.house.weather, 'weather.forecast_home');
      expect(c.sceneList.map((s) => s.label), ['koko mniej niż 20.5', 'Salon Jasne', 'Salon Relaks']);
      expect(c.lightList.map((l) => l.entityId), ['light.salon']); // no groups, no dead
      expect(c.switchList.map((s) => s.entityId), ['switch.kredens']); // only from areas
      expect(c.quickList.map((s) => s.entityId), ['switch.kredens']);
      final w = c.water!;
      expect(w.meter, 'sensor.wodomierz'); // not the irrigation meter, not the day counter
      expect(w.today, 'sensor.wodomierz_zuzycie_dzis_litry');
      expect(w.month, 'sensor.wodomierz_zuzycie_miesiac_litry');
      expect(w.running, 'binary_sensor.wodomierz_leci');
      expect(w.alarms, 'sensor.wodomierz_alarmy');
      expect(w.flow, 'sensor.wodomierz_flow');
      expect(w.battery, 'sensor.wodomierz_battery');
      expect(w.rssi, 'sensor.wodomierz_rssi');
      expect(w.leak, 'binary_sensor.pralnia_zalanie');
      expect(c.ford!.vin, '1fmcu9j90nua00000');
    });

    test('scenes: Hue room scenes first; all scenes when HA has no Hue', () {
      final hue = {
        ...states,
        'scene.salon_relaks': _e('scene.salon_relaks', 'unknown', {
          'friendly_name': 'Salon Relaks',
          'group_name': 'Salon',
        }),
      };
      expect(discoverHome(hue, layout).sceneList.map((s) => s.entityId), ['scene.salon_relaks']);
      expect(discoverHome(states, layout).sceneList, hasLength(3));
    });

    test('without areas: every thermostat is a room, switches only if outlets', () {
      final c = discoverHome({
        ...states,
        'switch.gniazdko': _e('switch.gniazdko', 'on', {'device_class': 'outlet', 'friendly_name': 'Gniazdko'}),
      });
      expect(c.roomList.map((r) => r.climate), ['climate.kubatermo', 'climate.lazienka_gora', 'climate.salon_trv']);
      expect(c.floorList, [kDefaultFloor]);
      expect(c.switchList.map((s) => s.entityId), ['switch.gniazdko']);
    });

    test('an empty HA gives an empty, usable household', () {
      final c = discoverHome(const {});
      expect(c.roomList, isEmpty);
      expect(c.water, isNull);
      expect(c.ford, isNull);
      expect(availableModules(c, const {}), {HomeModule.dom});
    });

    test('tabs only for what HA has', () {
      final c = discoverHome(states, layout);
      expect(availableModules(c, states), {
        HomeModule.dom,
        HomeModule.controls,
        HomeModule.weather,
        HomeModule.heating,
        HomeModule.water,
        HomeModule.ford,
        HomeModule.boiler,
      });
      final withCam = {...states, 'camera.brama': _e('camera.brama', 'idle')};
      expect(availableModules(c, withCam), contains(HomeModule.cameras));
      final solar = c.over(const HomeConfig()).over(c);
      expect(availableModules(solar, states), isNot(contains(HomeModule.solar)));
      final withPv = const HomeConfig(solar: SolarSetup({'powerAc': 'sensor.pv'})).over(c);
      expect(availableModules(withPv, {...states, 'sensor.pv': _e('sensor.pv', '1200')}), contains(HomeModule.solar));
    });
  });

  group('tabs', () {
    test('default order, or the order from the file (names or labels)', () {
      final all = HomeModule.values.toSet();
      expect(tabOrder({HomeModule.water, HomeModule.dom, HomeModule.cameras}, null), [
        HomeModule.dom,
        HomeModule.cameras,
        HomeModule.water,
      ]);
      expect(tabOrder(all, ['Pogoda', 'cameras', 'DOM', 'nope', 'pogoda']), [
        HomeModule.weather,
        HomeModule.cameras,
        HomeModule.dom,
      ]);
      // Dom cannot be hidden; modules without data are skipped even when listed.
      expect(tabOrder({HomeModule.dom, HomeModule.heating}, ['ford', 'Ogrzewanie']), [
        HomeModule.dom,
        HomeModule.heating,
      ]);
    });

    test('before HA answers only the file decides', () {
      expect(fileModules(const HomeConfig()), {HomeModule.dom});
      expect(fileModules(testHome), HomeModule.values.toSet());
      expect(moduleLabel(HomeModule.boiler), 'Vaillant');
    });
  });

  group('areas and floors from HA', () {
    test('one template render; older HA without floors gets the second template', () async {
      final sent = <String>[];
      final api = HaLayoutApi(
        const HaConfig('http://192.168.1.10:8123', 't'),
        clientFactory: () => MockClient((r) async {
          expect(r.url.path, '/api/template');
          expect(r.headers['Authorization'], 'Bearer t');
          final t = (jsonDecode(r.body) as Map)['template'] as String;
          sent.add(t.contains('floors()') ? 'floors' : 'areas');
          if (t.contains('floors()')) return http.Response('{"message":"UndefinedError: floors"}', 400);
          return http.Response(
            jsonEncode({
              'floors': [],
              'areas': [
                {
                  'id': 'salon',
                  'name': 'Salon',
                  'entities': ['climate.a', 7],
                },
              ],
            }),
            200,
          );
        }),
      );
      final l = await api.fetch();
      expect(sent, ['floors', 'areas']);
      expect(l.areas.single.name, 'Salon');
      expect(l.areas.single.entities, ['climate.a']);
      expect(l.floors, isEmpty);
    });

    test('HA down or not configured → no areas, never throws', () async {
      final down = HaLayoutApi(
        const HaConfig('http://192.168.1.10:8123', 't'),
        clientFactory: () => MockClient((_) async => throw http.ClientException('down')),
      );
      expect((await down.fetch()).areas, isEmpty);
      expect((await HaLayoutApi(const HaConfig('', '')).fetch()).areas, isEmpty);
    });

    test('parse: floors with areas', () {
      final l = HaLayoutApi.parse({
        'floors': [
          {'id': 'pietro', 'name': 'Piętro'},
          {'name': 'no id'},
        ],
        'areas': [
          {
            'id': 'biuro',
            'name': 'Biuro',
            'floor': 'pietro',
            'entities': ['climate.b'],
          },
          {'id': 'x', 'floor': null},
        ],
      })!;
      expect(l.floors.single.name, 'Piętro');
      expect(l.areas.first.floorId, 'pietro');
      expect(l.areas.last.name, 'x');
      expect(l.areas.last.floorId, isNull);
      expect(HaLayoutApi.parse('nope'), isNull);
    });
  });
}

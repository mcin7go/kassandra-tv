import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

const _cfg = HaConfig('http://192.168.1.10:8123', 't');

HaEntity _e(String id, String state, [Map<String, dynamic> a = const {}, DateTime? at]) => HaEntity({
  'entity_id': id,
  'state': state,
  'attributes': a,
  if (at != null) 'last_updated': at.toUtc().toIso8601String(),
});

void main() {
  final now = DateTime(2026, 11, 22, 16);
  late HaReader ha;
  final requests = <Uri>[];

  setUp(() {
    requests.clear();
    Home.config = const HomeConfig(
      floors: [FloorRef('dom', 'Dom')],
      rooms: [
        RoomHaMap(
          id: 'salon',
          name: 'Salon',
          floorId: 'dom',
          icon: 'sofa',
          temperature: 'sensor.salon_t',
          climate: 'climate.salon',
        ),
        RoomHaMap(id: 'kuba', name: 'Pokój Kuby', floorId: 'dom', icon: 'person', climate: 'climate.kuba'),
      ],
      house: HouseIds(outdoor: ['sensor.dead_out', 'sensor.out'], outdoorAverage: 'number.out_avg'),
    );
    ha = HaReader(_cfg)
      ..entities = {
        for (final e in [
          _e('sensor.salon_t', '21.4', {}, now.subtract(const Duration(minutes: 5))),
          _e('climate.salon', 'heat', {'hvac_action': 'heating', 'temperature': 22, 'current_temperature': 21.3}),
          _e('climate.kuba', 'heat', {'hvac_action': 'idle', 'temperature': 20, 'current_temperature': 20.6}),
          _e('sensor.dead_out', 'unavailable'),
          _e('sensor.out', '2.5'),
          _e('number.out_avg', '3.1'),
        ])
          e.id: e,
      };
  });
  tearDown(() {
    ha.dispose();
    Home.config = HomeConfig.empty;
  });

  HaHomeSource source() => HaHomeSource(
    ha,
    clock: () => now,
    clientFactory: () => MockClient((r) async {
      requests.add(r.url);
      final id = r.url.queryParameters['filter_entity_id'];
      final climate = id!.startsWith('climate.');
      final points = [
        for (final (h, v) in [(20, 19.5), (14, 21.0), (2, 22.4)])
          {
            'state': climate ? 'heat' : '$v',
            if (climate) 'attributes': {'current_temperature': v - 1},
            'last_changed': now.subtract(Duration(hours: h)).toUtc().toIso8601String(),
          },
      ];
      return http.Response(jsonEncode([points]), 200);
    }),
  );

  test('rooms come from the active household; thermostat-only rooms use current_temperature', () async {
    final snap = await source().home();
    expect(snap.rooms.map((r) => r.name), ['Salon', 'Pokój Kuby']);
    final salon = snap.rooms.first;
    expect(salon.temperature.value, 21.4);
    expect(salon.heating, LoopState.on);
    final kuba = snap.rooms.last;
    expect(kuba.temperature.value, 20.6);
    expect(kuba.heating, LoopState.off);
    expect(kuba.humidity.value, isNull);
  });

  test('outdoor: first available sensor; the average from the configured entity', () async {
    final h = (await source().home()).house;
    expect(h.outdoor.value, 2.5);
    expect(h.outdoorAvg.value, 3.1);
  });

  test('min / max of 24 h: fetched in the background, then cached', () async {
    final s = source();
    final first = await s.home();
    expect(first.rooms.first.min24, isNull); // not loaded yet
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final second = await s.home();
    expect(second.rooms.first.min24, 19.5);
    expect(second.rooms.first.max24, 22.4);
    // A thermostat-only room charts the thermostat's current_temperature attribute.
    expect(second.rooms.last.min24, 18.5);
    expect(second.rooms.last.max24, 21.4);
    final climateReq = requests.firstWhere((u) => u.queryParameters['filter_entity_id'] == 'climate.kuba');
    expect(climateReq.queryParameters.containsKey('minimal_response'), isFalse);
    final n = requests.length;
    await s.home();
    expect(requests.length, n); // cached for 10 minutes
  });
}

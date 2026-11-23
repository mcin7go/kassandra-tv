import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/features/weather/weather_api.dart';
import 'package:kassandra_android_tv/features/weather/weather_page.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';

const _cfg = HaConfig('http://192.168.1.10:8123', 'tok');
const _met = 'weather.forecast_home';

HaEntity _e(String id, String state, [Map<String, dynamic> a = const {}]) =>
    HaEntity({'entity_id': id, 'state': state, 'attributes': a});

HaReader _ha(List<HaEntity> list) {
  final ha = HaReader(_cfg)..fresh = true;
  ha.entities = {for (final x in list) x.id: x};
  return ha;
}

final _now = DateTime(2026, 11, 22, 12, 30);

Map<String, dynamic> _response(String type) {
  final f = type == 'daily'
      ? [
          for (var d = 0; d < 6; d++)
            {
              'datetime': DateTime(2026, 11, 22 + d, 12).toUtc().toIso8601String(),
              'condition': ['rainy', 'pouring', 'cloudy', 'snowy', 'partlycloudy', 'sunny'][d],
              'temperature': 3.3 + d,
              'templow': 1.8 - d,
              'precipitation': d == 1 ? 9.3 : 0.4,
              'precipitation_probability': 84.3,
              'wind_speed': 18.0 + d,
            },
        ]
      : [
          for (var h = 0; h < 48; h++)
            {
              'datetime': DateTime(2026, 11, 22, 12 + h).toUtc().toIso8601String(),
              'condition': 'rainy',
              'temperature': 3.0 + (h % 5) * 0.5,
              'precipitation': h % 4 == 0 ? 0.6 : 0.0,
            },
        ];
  return {
    'changed_states': [],
    'service_response': {
      _met: {'forecast': f},
    },
  };
}

void main() {
  group('Vaillant outdoor temperature', () {
    test('broadcast sensor first, then the other Vaillant readings', () {
      final ha = _ha([
        _e('sensor.ebusd_broadcast_outsidetemp', '3.75'),
        _e('sensor.ebusd_bai_outdoorstempsensor_temp', '4.25'),
        _e('sensor.ebusd_700_displayedoutsidetemp', '4'),
      ]);
      addTearDown(ha.dispose);
      expect(outdoorTemp(ha), (3.75, 'sensor.ebusd_broadcast_outsidetemp'));
      ha.entities['sensor.ebusd_broadcast_outsidetemp'] = _e('sensor.ebusd_broadcast_outsidetemp', 'unavailable');
      expect(outdoorTemp(ha)!.$2, 'sensor.ebusd_bai_outdoorstempsensor_temp');
      expect(outdoorTemp(_ha([])), isNull);
      expect(outdoorTemp(null), isNull);
    });
  });

  group('WeatherApi', () {
    test('POSTs weather.get_forecasts with return_response and parses the forecast', () async {
      late http.Request req;
      final api = WeatherApi(
        _cfg,
        clientFactory: () => MockClient((r) async {
          req = r;
          return http.Response(jsonEncode(_response('daily')), 200);
        }),
      );
      final days = await api.forecast(_met, 'daily');
      expect(req.method, 'POST');
      expect(req.url.path, '/api/services/weather/get_forecasts');
      expect(req.url.queryParameters.containsKey('return_response'), isTrue);
      expect(req.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(req.body), {'entity_id': _met, 'type': 'daily'});
      expect(days, hasLength(6));
      expect(days[1].condition, 'pouring');
      expect(days[1].precipitation, 9.3);
      expect(days.first.at.day, 22);
    });

    test('bad answers do not crash', () async {
      expect(WeatherApi.parse(null, _met), isEmpty);
      expect(WeatherApi.parse({'service_response': {}}, _met), isEmpty);
      expect(
        WeatherApi.parse({
          'service_response': {
            _met: {
              'forecast': [
                {'datetime': 'x'},
                {'datetime': '2026-11-22T11:00:00+00:00', 'condition': 'rainy'},
              ],
            },
          },
        }, _met),
        hasLength(1),
      );
      final api = WeatherApi(_cfg, clientFactory: () => MockClient((_) async => http.Response('', 500)));
      await expectLater(api.forecast(_met, 'daily'), throwsA(isA<HaFailure>()));
    });

    test('Polish names, icons and wind directions', () {
      expect(conditionPl('rainy'), 'Deszcz');
      expect(conditionPl('partlycloudy'), 'Częściowe zachmurzenie');
      expect(conditionPl('nowy-stan'), 'nowy-stan');
      expect(conditionIcon('sunny'), Icons.wb_sunny_outlined);
      expect(windDirPl(282), 'W');
      expect(windDirPl(10), 'N');
      expect(windDirPl(135), 'SE');
    });
  });

  testWidgets('Pogoda: Vaillant temperature big, met.no conditions, 6 days', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ha = _ha([
      _e(_met, 'rainy', {
        'attribution': 'Weather forecast from met.no, delivered by the Norwegian Meteorological Institute.',
        'temperature': 2.7,
        'humidity': 98,
        'pressure': 1004.0,
        'wind_speed': 18.0,
        'wind_gust_speed': 31.7,
        'wind_bearing': 282.0,
      }),
      _e('sensor.ebusd_broadcast_outsidetemp', '3.75'),
      _e('number.ebusd_700_outsidetempavg', '1.96875'),
    ]);
    addTearDown(ha.dispose);
    final api = WeatherApi(
      _cfg,
      clientFactory: () => MockClient((r) async {
        final type = (jsonDecode(r.body) as Map)['type'] as String;
        return http.Response(jsonEncode(_response(type)), 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        builder: (context, child) => TvCanvas(child: child!),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
            child: WeatherPage(ha: ha, api: api, clock: () => _now),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    // Vaillant 3.75 → 3,8 (not met.no 2,7).
    expect(find.textContaining('3,8', findRichText: true), findsWidgets);
    expect(find.textContaining('2,7', findRichText: true), findsOneWidget); // only in the met.no line
    expect(find.textContaining('średnia Vaillant 2,0 °C'), findsOneWidget);
    expect(find.textContaining('met.no 2,7 °C'), findsOneWidget);
    expect(find.text('Deszcz'), findsWidgets);
    expect(find.text('98 %'), findsOneWidget);
    expect(find.text('18 km/h W'), findsOneWidget);
    expect(find.text('1004 hPa'), findsOneWidget);
    expect(find.text('Dziś'), findsOneWidget);
    expect(find.text('Jutro'), findsOneWidget);
    expect(find.text('Środa'), findsOneWidget); // 25.11.2026
    expect(find.text('Ulewa'), findsOneWidget);
    expect(find.text('9,3 mm · 84 %'), findsOneWidget);
    expect(find.byType(HourlyChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header badge: Vaillant temperature with the weather icon', (tester) async {
    final ha = _ha([
      _e(_met, 'sunny', {'temperature': 9.0}),
      _e('sensor.ebusd_broadcast_outsidetemp', '-1.25'),
    ]);
    addTearDown(ha.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        home: Scaffold(body: OutdoorBadge(ha: ha)),
      ),
    );
    expect(find.text('-1,3 °C'), findsOneWidget);
    expect(find.byIcon(Icons.wb_sunny_outlined), findsOneWidget);
    final noVaillant = _ha([
      _e(_met, 'sunny', {'temperature': 9.0}),
    ]);
    addTearDown(noVaillant.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        home: Scaffold(body: OutdoorBadge(ha: noVaillant)),
      ),
    );
    expect(find.text('9,0 °C'), findsOneWidget); // met.no when Vaillant is gone
  });

  test('source labels come from the data, not from one house', () {
    HaEntity w(String attribution) => HaEntity({
      'entity_id': 'weather.x',
      'state': 'sunny',
      'attributes': {'attribution': attribution},
    });
    expect(
      forecastSource(w('Weather forecast from met.no, delivered by the Norwegian Meteorological Institute.')),
      'met.no',
    );
    expect(forecastSource(w('Data provided by OpenWeatherMap')), 'OpenWeather');
    expect(forecastSource(null), 'prognoza');
    expect(outdoorSource('sensor.ebusd_broadcast_outsidetemp'), 'czujnik Vaillant');
    expect(outdoorSource('sensor.ogrod_temperature'), 'czujnik zewnętrzny');
  });
}

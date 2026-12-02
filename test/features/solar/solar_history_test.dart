import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/features/solar/solar_history.dart';
import 'package:kassandra_android_tv/features/solar/solar_ids.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../../support/test_home.dart';

void main() {
  setUp(useTestHome);

  test('history URI keeps ISO timestamp in path and entities in query', () {
    final h = SolarHistory(const HaConfig('http://192.168.1.10:8123', 'token'));
    final uri = h.historyUri(DateTime.utc(2026, 11, 21, 19));
    expect(uri.scheme, 'http');
    expect(uri.host, '192.168.1.10');
    expect(uri.port, 8123);
    expect(uri.path, startsWith('/api/history/period/2026-11-20T'));
    expect(uri.path, isNot(contains('%3A')), reason: 'colons must stay unencoded');
    expect(uri.path, isNot(contains('?')), reason: 'query must not live in path');
    expect(uri.queryParameters['filter_entity_id'], contains(SolarIds.daily));
    expect(uri.queryParameters.containsKey('minimal_response'), isTrue);
  });

  test('refresh keeps last samples and today power series in watts', () async {
    final ac = SolarIds.powerAc;
    final grid = SolarIds.gridPower;
    final day = DateTime.now();
    final morning = DateTime(day.year, day.month, day.day, 8).toUtc().toIso8601String();
    final noon = DateTime(day.year, day.month, day.day, 12).toUtc().toIso8601String();
    final client = MockClient((req) async {
      final body = jsonEncode([
        [
          {'entity_id': ac, 'state': '800', 'last_changed': morning},
          {'entity_id': ac, 'state': '2840', 'last_changed': noon},
        ],
        [
          {'entity_id': grid, 'state': '-200', 'last_changed': morning},
          {'entity_id': grid, 'state': '640', 'last_changed': noon},
        ],
      ]);
      return http.Response(body, 200);
    });
    final h = SolarHistory(const HaConfig('http://192.168.1.10:8123', 'token'), clientFactory: () => client);
    await h.refresh();
    expect(h.error, isNull);
    expect(h.last[ac]?.state, '2840');
    expect(h.series[ac], hasLength(2));
    expect(h.series[ac]!.last.watts, 2840);
    expect(h.series[grid]!.first.watts, -200);
  });
}

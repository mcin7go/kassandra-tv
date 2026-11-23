import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/features/solar/solar_history.dart';
import 'package:kassandra_android_tv/features/solar/solar_ids.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

void main() {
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
}

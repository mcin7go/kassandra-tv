import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/shared/config/ha_config.dart';
import 'package:kassandra_android_tv/shared/core/ha/transport.dart';

void main() {
  test('configuration rejects missing token and external cleartext', () {
    expect(const HaConfig('http://192.168.1.10:8123', '').error, isNotNull);
    expect(const HaConfig('http://example.org', 'fake').error, isNotNull);
    expect(const HaConfig('http://192.168.1.10:8123', 'fake').error, isNull);
    expect(const HaConfig('https://example.org', 'fake').error, isNull);
  });

  test('plain HTTP only inside the home network', () {
    for (final ok in [
      'http://10.0.0.5:8123',
      'http://172.20.1.1',
      'http://192.168.0.2:8123',
      'http://homeassistant.local:8123',
      'http://100.97.171.108:8123', // Tailscale
      'http://ha.tail1234.ts.net:8123',
    ]) {
      expect(HaConfig(ok, 't').error, isNull, reason: ok);
    }
    for (final bad in [
      'http://172.32.0.1',
      'http://8.8.8.8',
      'http://192.169.1.1',
      'http://ha.example.com',
      'http://300.1.1.1',
      'http://100.128.0.1',
    ]) {
      expect(HaConfig(bad, 't').error, isNotNull, reason: bad);
    }
  });

  test('web proxy base paths on localhost', () {
    const ha = HaConfig('http://localhost:8091/ha', 't');
    expect(ha.error, isNull);
    expect(ha.endpoint('/api/states').toString(), 'http://localhost:8091/ha/api/states');
    expect(const HaConfig('http://localhost:8091/h.a', 't').error, isNotNull);
    expect(const HaConfig('http://localhost:8091/ha?x=1', 't').error, isNotNull);
  });

  test('HA transport sends bearer, maps errors, GET allowlist', () async {
    late http.BaseRequest seen;
    final transport = HttpHaTransport(
      const HaConfig('http://localhost:8091/ha', 'secret-token'),
      clientFactory: () => MockClient((request) async {
        seen = request;
        if (request.url.path.endsWith('/api/conversation/process')) {
          return http.Response('{}', 402);
        }
        return http.Response('[{"entity_id":"sensor.x"}]', 200);
      }),
    );
    expect(await transport.get('/api/states'), isA<List>());
    expect(seen.url.toString(), 'http://localhost:8091/ha/api/states');
    expect(seen.headers['Authorization'], 'Bearer secret-token');
    expect(seen.followRedirects, isFalse);
    await expectLater(() => transport.conversation({'text': 'x'}), throwsA(predicate((e) => '$e'.contains('402'))));
    await expectLater(() => transport.get('/api/services/light/turn_on'), throwsA(isA<HaFailure>()));
  });
}

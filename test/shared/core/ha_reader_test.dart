import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/shared/config/ha_config.dart';
import 'package:kassandra_android_tv/shared/core/ha/transport.dart';
import 'package:kassandra_android_tv/shared/core/ha/ha_reader.dart';

class FakeSocket implements HaSocket {
  final controller = StreamController<dynamic>();
  final List<Map<String, dynamic>> sent = [];
  bool denyRegistry = false;
  bool denyAuth = false;
  @override
  Stream<dynamic> get messages => controller.stream;
  @override
  void send(Map<String, dynamic> m) {
    sent.add(m);
    if (m['type'] == 'auth') {
      controller.add({'type': denyAuth ? 'auth_invalid' : 'auth_ok'});
    } else {
      controller.add({
        'type': 'result',
        'id': m['id'],
        'success': !(denyRegistry && m['type'].toString().contains('registry')),
        'result': m['type'] == 'subscribe_events' ? null : [],
      });
    }
  }

  @override
  Future<void> close() async {
    if (!controller.isClosed) unawaited(controller.close());
  }
}

Map<String, dynamic> state(String value, String time) => {
  'entity_id': 'sensor.room',
  'state': value,
  'attributes': {'device_class': 'temperature', 'unit_of_measurement': '°C'},
  'last_updated': time,
};

class FakeTransport implements HaTransport {
  FakeSocket socket = FakeSocket();
  Completer<dynamic>? snapshot;
  int connects = 0;
  @override
  Future<HaSocket> connect() async {
    if (connects++ > 0) socket = FakeSocket();
    scheduleMicrotask(() => socket.controller.add({'type': 'auth_required'}));
    return socket;
  }

  @override
  Future<dynamic> get(String path) async => snapshot == null ? [state('20', '2026-11-17T10:00:00Z')] : snapshot!.future;
  @override
  Future<dynamic> conversation(Map<String, dynamic> body) async => {};
}

void main() {
  test('invalid token stops automatic reconnect', () async {
    final transport = FakeTransport();
    transport.socket.denyAuth = true;
    final reader = HaReader(
      const HaConfig('http://192.168.1.10:8123', 'fake'),
      transport: transport,
      retryDelay: const Duration(milliseconds: 10),
    );
    await reader.start();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(reader.status, contains('token'));
    expect(reader.fresh, false);
    expect(transport.connects, 1);
    reader.dispose();
  });
  const config = HaConfig('http://192.168.1.10:8123', 'fake');
  test('buffers changes during snapshot, registry denial does not block states', () async {
    final transport = FakeTransport()..snapshot = Completer<dynamic>();
    transport.socket.denyRegistry = true;
    final reader = HaReader(config, transport: transport);
    await reader.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    transport.socket.controller.add({
      'type': 'event',
      'event': {
        'data': {'entity_id': 'sensor.room', 'new_state': state('22', '2026-11-17T11:00:00Z')},
      },
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    transport.snapshot!.complete([state('20', '2026-11-17T10:00:00Z')]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(reader.entities['sensor.room']!.state, '22');
    expect(reader.fresh, true);
    expect(reader.registryStatus, contains('niedostępny'));
    expect(transport.socket.sent.map((m) => m['type']), isNot(contains('call_service')));
    reader.dispose();
  });
  test('disconnect marks stale and reconnects with a new snapshot', () async {
    final transport = FakeTransport();
    final reader = HaReader(config, transport: transport, retryDelay: const Duration(milliseconds: 20));
    await reader.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(reader.fresh, true);
    await transport.socket.controller.close();
    expect(reader.fresh, false);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(transport.connects, 2);
    expect(reader.fresh, true);
    reader.dispose();
  });
  test('transport rejects write paths before connecting', () {
    final io = HttpHaTransport(config);
    expect(() => io.get('/api/services/light/turn_on'), throwsA(isA<HaFailure>()));
  });
}

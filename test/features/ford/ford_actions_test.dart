import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/features/dom/ha_actions.dart';
import 'package:kassandra_android_tv/features/ford/ford_page.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';

const _cfg = HaConfig('http://192.168.1.10:8123', 'secret-token');
final _vin = kFordVin;

/// Captures every request and answers with [respond].
class _Recorder {
  final requests = <http.Request>[];
  Future<http.Response> Function(http.Request r) respond = (_) async => http.Response('[]', 200);
  HaActions actions() => HaActions(
    _cfg,
    clientFactory: () => MockClient((r) {
      requests.add(r);
      return respond(r);
    }),
  );
  ({String path, String entity}) last() =>
      (path: requests.last.url.path, entity: (jsonDecode(requests.last.body) as Map)['entity_id'] as String);
}

void main() {
  group('HaActions', () {
    test('every action posts the right HA service with token and entity', () async {
      final r = _Recorder();
      final a = r.actions();
      final cases = <(Future<void> Function(), String, String)>[
        (() => a.lock('lock.fordpass_${_vin}_doorlock'), '/api/services/lock/lock', 'lock.fordpass_${_vin}_doorlock'),
        (
          () => a.unlock('lock.fordpass_${_vin}_doorlock'),
          '/api/services/lock/unlock',
          'lock.fordpass_${_vin}_doorlock',
        ),
        (
          () => a.toggle('switch.fordpass_${_vin}_elvehcharge'),
          '/api/services/switch/toggle',
          'switch.fordpass_${_vin}_elvehcharge',
        ),
        (() => a.toggle('light.salon'), '/api/services/light/toggle', 'light.salon'),
        (
          () => a.press('button.fordpass_${_vin}_request_refresh'),
          '/api/services/button/press',
          'button.fordpass_${_vin}_request_refresh',
        ),
        (() => a.activateScene('scene.salon_jasne'), '/api/services/scene/turn_on', 'scene.salon_jasne'),
      ];
      for (final (call, path, entity) in cases) {
        await call();
        final req = r.requests.last;
        expect(req.method, 'POST');
        expect(req.url.toString(), 'http://192.168.1.10:8123$path');
        expect(req.headers['Authorization'], 'Bearer secret-token');
        expect(req.headers['Content-Type'], startsWith('application/json'));
        expect(r.last().entity, entity);
      }
      expect(r.requests, hasLength(cases.length));
    });

    test('HA errors map to Polish messages', () async {
      final r = _Recorder();
      final a = r.actions();
      Future<String> msg() async {
        try {
          await a.lock('lock.x');
          return 'ok';
        } on HaFailure catch (e) {
          return '${e.runtimeType}: ${e.message}';
        }
      }

      r.respond = (_) async => http.Response('', 401);
      expect(await msg(), 'HaFailure: Brak autoryzacji HA.');
      r.respond = (_) async => http.Response('', 403);
      expect(await msg(), 'HaFailure: Brak autoryzacji HA.');
      r.respond = (_) async => http.Response('', 500);
      expect(await msg(), 'HaFailure: HA HTTP 500.');
      r.respond = (_) async => throw http.ClientException('Connection refused');
      expect(await msg(), 'HaFailure: Błąd połączenia z HA.');
      r.respond = (_) async => http.Response('[]', 200);
      expect(await msg(), 'ok');
    });

    test('no HA config: nothing is sent', () async {
      var sent = 0;
      final a = HaActions(
        const HaConfig('', ''),
        clientFactory: () => MockClient((_) async {
          sent++;
          return http.Response('[]', 200);
        }),
      );
      await expectLater(a.unlock('lock.x'), throwsA(isA<HaFailure>()));
      expect(sent, 0);
    });

    test('slow HA answer is "pending", not a connection error', () async {
      final r = _Recorder()
        ..respond = (_) => Future.delayed(const Duration(milliseconds: 300), () => http.Response('[]', 200));
      await expectLater(
        r.actions().unlock('lock.x', timeout: const Duration(milliseconds: 50)),
        throwsA(isA<HaPending>().having((e) => e.message, 'message', contains('Sprawdź stan'))),
      );
    });

    test('car commands wait long enough for Ford (measured unlock took 16 s)', () {
      expect(HaActions.vehicleTimeout, greaterThanOrEqualTo(const Duration(seconds: 60)));
      expect(HaActions.defaultTimeout, const Duration(seconds: 15));
    });
  });

  group('FordPage buttons', () {
    HaEntity e(String id, String state) => HaEntity({'entity_id': id, 'state': state, 'attributes': {}});

    Future<(_Recorder, HaReader)> pump(WidgetTester tester, {String lock = 'locked', String charge = 'on'}) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ha = HaReader(_cfg);
      addTearDown(ha.dispose);
      ha.fresh = true;
      ha.entities = {
        for (final x in [
          e('lock.fordpass_${_vin}_doorlock', lock),
          e('switch.fordpass_${_vin}_elvehcharge', charge),
          e('sensor.fordpass_${_vin}_soc', '29'),
        ])
          x.id: x,
      };
      final r = _Recorder();
      await tester.pumpWidget(
        MaterialApp(
          theme: kassandraTvTheme(),
          builder: (context, child) => TvCanvas(child: child!),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
              child: FordPage(ha: ha, actions: r.actions()),
            ),
          ),
        ),
      );
      await tester.pump();
      return (r, ha);
    }

    testWidgets('each button sends its own HA service', (tester) async {
      final (r, _) = await pump(tester);
      final expected = {
        'Odblokuj': ('/api/services/lock/unlock', 'lock.fordpass_${_vin}_doorlock'),
        'Pauza ładowania': ('/api/services/switch/toggle', 'switch.fordpass_${_vin}_elvehcharge'),
        'Odśwież dane': ('/api/services/button/press', 'button.fordpass_${_vin}_request_refresh'),
        'Sync lokalny': ('/api/services/button/press', 'button.fordpass_${_vin}_update_data'),
      };
      for (final MapEntry(key: label, value: (path, entity)) in expected.entries) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect((r.last().path, r.last().entity), (path, entity), reason: label);
      }
      expect(find.textContaining('Błąd'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no remote-start entities: no climate card', (tester) async {
      await pump(tester);
      expect(find.text('KLIMATYZACJA I GRZANIE'), findsNothing);
    });

    testWidgets('climate card: remote start, temperature, windows and seats', (tester) async {
      final (r, ha) = await pump(tester);
      HaEntity ent(String id, String state, [Map<String, dynamic> attrs = const {}]) =>
          HaEntity({'entity_id': id, 'state': state, 'attributes': attrs});
      final seat = 'select.fordpass_${_vin}_rccseatfrontleft';
      final temp = 'select.fordpass_${_vin}_rcctemperature';
      final start = 'switch.fordpass_${_vin}_ignition';
      ha.entities = {
        ...ha.entities,
        for (final x in [
          ent(start, 'off'),
          ent('sensor.fordpass_${_vin}_remotestartstatus', 'Inactive'),
          ent(temp, '21_0', {
            'options': ['lo', '20_5', '21_0', '21_5', 'hi'],
          }),
          ent('switch.fordpass_${_vin}_rccdefrostfront', 'on'),
          ent(seat, 'heated3', {
            'options': ['off', 'heated1', 'heated2', 'heated3'],
          }),
        ])
          x.id: x,
      };
      ha.notifyListeners();
      await tester.pump();
      expect(find.text('KLIMATYZACJA I GRZANIE'), findsOneWidget);
      expect(find.text('21,0 °C'), findsOneWidget);
      expect(find.text('grzanie 3'), findsOneWidget);
      expect(find.text('Ogrzewanie tylnej szyby'), findsNothing); // this car has no such entity

      Map body() => jsonDecode(r.requests.last.body) as Map;

      await tester.tap(find.text('Uruchom zdalnie'));
      await tester.pumpAndSettle();
      expect((r.last().path, r.last().entity), ('/api/services/switch/turn_on', start));

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect((r.last().path, r.last().entity), ('/api/services/select/select_option', temp));
      expect(body()['option'], '21_5');
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(body()['option'], '20_5');

      await tester.tap(find.text('Podgrzewana szyba przednia'));
      await tester.pumpAndSettle();
      expect(r.last().path, '/api/services/switch/turn_off');

      await tester.tap(find.text('Przód lewy'));
      await tester.pumpAndSettle();
      expect((r.last().entity, body()['option']), (seat, 'off')); // heated3 wraps round to off

      // Running: Stop turns it off, and the time left is shown.
      ha.entities = {
        ...ha.entities,
        start: ent(start, 'on'),
        'sensor.fordpass_${_vin}_remotestartcountdown': ent(
          'sensor.fordpass_${_vin}_remotestartcountdown',
          '12.0',
        ),
      };
      ha.notifyListeners();
      await tester.pump();
      expect(find.text('działa · zostało 12 min'), findsOneWidget);
      await tester.tap(find.text('Zatrzymaj'));
      await tester.pumpAndSettle();
      expect((r.last().path, r.last().entity), ('/api/services/switch/turn_off', start));
      expect(find.textContaining('Błąd'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('FordPass option labels', () {
      expect(fordTemperatureLabel('24_0'), '24,0 °C');
      expect(fordTemperatureLabel('lo'), 'LO');
      expect(fordSeatLabel('off'), 'wył.');
      expect(fordSeatLabel('heated2'), 'grzanie 2');
      expect(fordSeatLabel('cooled1'), 'chłodzenie 1');
    });

    testWidgets('unlocked car offers Zablokuj and paused charging offers Wznów', (tester) async {
      final (r, _) = await pump(tester, lock: 'unlocked', charge: 'off');
      await tester.tap(find.text('Zablokuj'));
      await tester.pumpAndSettle();
      expect(r.last().path, '/api/services/lock/lock');
      expect(find.text('Wznów ładowanie'), findsOneWidget);
    });

    testWidgets('car answering after 16 s is not an error (Mi Box report)', (tester) async {
      final (r, _) = await pump(tester);
      r.respond = (_) => Future.delayed(const Duration(seconds: 16), () => http.Response('[]', 200));
      await tester.tap(find.text('Odblokuj'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Wysyłanie: odblokuj'), findsOneWidget);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.textContaining('Błąd'), findsNothing);
      expect(find.textContaining('Wysyłanie'), findsNothing);
    });

    testWidgets('no answer at all shows "pending", HA errors show the HA reason', (tester) async {
      final (r, _) = await pump(tester);
      final never = Completer<http.Response>();
      r.respond = (_) => never.future;
      await tester.tap(find.text('Odblokuj'));
      await tester.pump(HaActions.vehicleTimeout + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('HA nie potwierdziło'), findsOneWidget);
      expect(find.textContaining('Błąd połączenia'), findsNothing);

      r.respond = (_) async => http.Response('', 401);
      await tester.tap(find.text('Pauza ładowania'));
      await tester.pumpAndSettle();
      expect(find.text('Brak autoryzacji HA.'), findsOneWidget);
      expect(find.textContaining('HA nie potwierdziło'), findsNothing);
    });
  });
}

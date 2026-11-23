import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/features/dom/ha_actions.dart';
import 'package:kassandra_android_tv/features/heating/heating_page.dart';
import 'package:kassandra_android_tv/features/heating/setpoint_control.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';

const _room = Thermostat('climate.olatermo', target: 22.5, min: 15, max: 25);

void main() {
  group('nextSetpoint', () {
    test('snaps to 0.5 °C both ways', () {
      expect(nextSetpoint(22.5, 1, _room), 23.0);
      expect(nextSetpoint(23.6, 1, _room), 24.0);
      expect(nextSetpoint(23.6, -1, _room), 23.5);
      expect(nextSetpoint(23.5, -1, _room), 23.0);
      expect(nextSetpoint(22.6000001, -1, _room), 22.5);
    });

    test('TV never goes above 24 °C, even when the thermostat allows 30', () {
      const kuba = Thermostat('climate.kubatermo', target: 23.5, min: 15, max: 30);
      expect(kuba.tvMax, 24.0);
      expect(nextSetpoint(23.5, 1, kuba), 24.0);
      expect(nextSetpoint(24.0, 1, kuba), 24.0);
      // Set higher elsewhere (HA app): TV keeps it, only lowering works.
      expect(nextSetpoint(26.0, 1, kuba), 26.0);
      expect(nextSetpoint(26.0, -1, kuba), 25.5);
    });

    test('thermostat limits: garage (5–20) and min', () {
      const garaz = Thermostat('climate.garaz_termostat', target: 9, min: 5, max: 20);
      expect(garaz.tvMax, 20.0);
      expect(nextSetpoint(20.0, 1, garaz), 20.0);
      expect(nextSetpoint(5.0, -1, garaz), 5.0);
      expect(nextSetpoint(9.0, -1, garaz), 8.5);
    });

    test('fromHa reads climate attributes', () {
      final ha = HaReader(const HaConfig('http://192.168.1.10:8123', 't'));
      addTearDown(ha.dispose);
      ha.entities = {
        'climate.olatermo': HaEntity({
          'entity_id': 'climate.olatermo',
          'state': 'heat',
          'attributes': {'temperature': 23.6, 'min_temp': 15.0, 'max_temp': 25.0, 'current_temperature': 22.5},
        }),
        'climate.biuronapietrze': HaEntity({
          'entity_id': 'climate.biuronapietrze',
          'state': 'unavailable',
          'attributes': {},
        }),
      };
      final z = Thermostat.fromHa(ha, 'climate.olatermo')!;
      expect((z.target, z.min, z.max, z.available, z.off), (23.6, 15.0, 25.0, true, false));
      expect(Thermostat.fromHa(ha, 'climate.biuronapietrze')!.available, isFalse);
      expect(Thermostat.fromHa(ha, 'climate.missing'), isNull);
      expect(Thermostat.fromHa(null, 'climate.olatermo'), isNull);
    });
  });

  test('HaActions.setTemperature posts climate/set_temperature with the value', () async {
    late http.Request req;
    final a = HaActions(
      const HaConfig('http://192.168.1.10:8123', 'tok'),
      clientFactory: () => MockClient((r) async {
        req = r;
        return http.Response('[]', 200);
      }),
    );
    await a.setTemperature('climate.olatermo', 23.5);
    expect(req.url.path, '/api/services/climate/set_temperature');
    expect(req.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(req.body), {'entity_id': 'climate.olatermo', 'temperature': 23.5});
  });

  group('SetpointControl', () {
    Future<List<(String, double)>> pump(WidgetTester tester, Thermostat t, {Future<void> Function()? fail}) async {
      final calls = <(String, double)>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: kassandraTvTheme(),
          home: Scaffold(
            body: Center(
              child: SetpointControl(
                thermostat: t,
                onSet: (id, v) async {
                  calls.add((id, v));
                  if (fail != null) await fail();
                },
              ),
            ),
          ),
        ),
      );
      return calls;
    }

    testWidgets('three quick presses = one HA call with the final value', (tester) async {
      final calls = await pump(tester, _room);
      expect(find.text('22,5 °C'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byIcon(Icons.add));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('24,0 °C'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();
      expect(calls, [('climate.olatermo', 24.0)]);
      expect(find.text('Ustawiono 24,0 °C'), findsOneWidget);
    });

    testWidgets('at the TV limit + only explains, nothing is sent', (tester) async {
      final calls = await pump(tester, const Thermostat('climate.kubatermo', target: 24, min: 15, max: 30));
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      expect(find.text('Na TV najwyżej 24,0 °C'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(calls, isEmpty);
    });

    testWidgets('going back to the same value sends nothing', (tester) async {
      final calls = await pump(tester, _room);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pump(const Duration(seconds: 2));
      expect(calls, isEmpty);
      expect(find.text('22,5 °C'), findsOneWidget);
    });

    testWidgets('HA error is shown and the old value comes back', (tester) async {
      await pump(tester, _room, fail: () async => throw const HaFailure('Brak autoryzacji HA.'));
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Brak autoryzacji HA.'), findsOneWidget);
      expect(find.text('22,5 °C'), findsOneWidget);
    });

    testWidgets('unavailable thermostat: no calls', (tester) async {
      final calls = await pump(tester, const Thermostat('climate.biuronapietrze', available: false));
      expect(find.text('Termostat niedostępny'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump(const Duration(seconds: 2));
      expect(calls, isEmpty);
    });
  });

  testWidgets('Ogrzewanie shows − / + for the selected room and sends its climate id', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 11, 21, 18);
    final c = DashboardController(DemoSource(clock: () => now), clock: () => now);
    addTearDown(c.dispose);
    await c.refresh();
    final sent = <(String, double)>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        builder: (context, child) => TvCanvas(child: child!),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(80),
            child: HeatingPage(
              controller: c,
              thermostat: (r) => Thermostat('climate.${r.roomId}', target: 21.0),
              onSetTarget: (id, v) async => sent.add((id, v)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ustaw temperaturę'), findsOneWidget);
    expect(find.text('21,0 °C'), findsOneWidget);
    await tester.tap(find.text('Pokój Kuby'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(sent.single.$2, 21.5);
    expect(sent.single.$1, startsWith('climate.'));
    expect(sent.single.$1, isNot('climate.sien'));
    expect(tester.takeException(), isNull);
  });
}

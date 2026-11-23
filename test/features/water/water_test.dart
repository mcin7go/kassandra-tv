import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/features/water/water_history.dart';
import 'package:kassandra_android_tv/features/water/water_page.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';

void main() {
  final now = DateTime(2026, 11, 21, 20, 30);

  test('usageBuckets turns cumulative m³ into litres per interval', () {
    final samples = <MeterSample>[
      (DateTime(2026, 11, 19, 23), 357.500),
      (DateTime(2026, 11, 20, 8), 357.650),
      (DateTime(2026, 11, 20, 22), 357.877),
      (DateTime(2026, 11, 21, 9), 358.100),
      (DateTime(2026, 11, 21, 19, 50), 358.314),
    ];
    final days = usageBuckets(samples, dayStarts(now, 3), now);
    expect(days.map((d) => d.start.day), [19, 20, 21]);
    expect(days.map((d) => d.litres.round()), [0, 377, 437]);
  });

  test('days before the first sample are left out', () {
    final s = <MeterSample>[(DateTime(2026, 11, 14, 3, 46), 355.424), (DateTime(2026, 11, 21, 19), 358.3)];
    final starts = coveredStarts(dayStarts(now, 14), s);
    expect(starts.first, DateTime(2026, 11, 15));
    expect(starts.length, 7);
  });

  test('meter glitches never give negative usage', () {
    final b = usageBuckets(
      [(DateTime(2026, 11, 21, 1), 10.0), (DateTime(2026, 11, 21, 2), 9.0)],
      [DateTime(2026, 11, 21, 1), DateTime(2026, 11, 21, 2)],
      now,
    );
    expect(b.every((x) => x.litres >= 0), isTrue);
  });

  test('history request asks only for the house meter and parses HA JSON', () {
    final h = WaterHistory(const HaConfig('http://192.168.1.10:8123', 't'), clock: () => now);
    final uri = h.historyUri();
    expect(uri.path, startsWith('/api/history/period/2026-11-0'));
    expect(uri.queryParameters['filter_entity_id'], WaterIds.meter);
    expect(uri.queryParameters['end_time'], startsWith('2026-11-21'));
    final parsed = WaterHistory.parse([
      [
        {'state': '358.100', 'last_changed': '2026-11-21T08:00:00+00:00'},
        {'state': 'unavailable', 'last_changed': '2026-11-21T09:00:00+00:00'},
        {'state': '358.314', 'last_changed': '2026-11-21T18:50:00+00:00'},
      ],
    ]);
    expect(parsed.map((s) => s.$2), [358.1, 358.314]);
  });

  testWidgets('Woda shows KPIs, 14-day bars and status from HA', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    HaEntity e(String id, String state) => HaEntity({'entity_id': id, 'state': state, 'attributes': {}});
    final ha = HaReader(const HaConfig('http://192.168.1.10:8123', 't'));
    addTearDown(ha.dispose);
    ha.fresh = true;
    ha.entities = {
      for (final x in [
        e(WaterIds.meter, '358.314'),
        e(WaterIds.today, '437'),
        e(WaterIds.month, '6378'),
        e(WaterIds.flow, '0'),
        e(WaterIds.running, 'off'),
        e(WaterIds.alarms, 'brak'),
        e(WaterIds.battery, '11.5'),
        e(WaterIds.rssi, '-54'),
        e(WaterIds.leakLaundry, 'off'),
      ])
        x.id: x,
    };
    final history = WaterHistory(
      ha.config,
      clock: () => now,
      clientFactory: () => MockClient(
        (_) async => http.Response(
          jsonEncode([
            [
              for (var d = 14; d >= 0; d--)
                {
                  'state': (358.314 - d * 0.4).toStringAsFixed(3),
                  'last_changed': DateTime(2026, 11, 21 - d, 0, 5).toUtc().toIso8601String(),
                },
            ],
          ]),
          200,
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        builder: (context, child) => TvCanvas(child: child!),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
            child: WaterPage(ha: ha, history: history, clock: () => now),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('Dziś'), findsWidgets);
    expect(find.textContaining('437'), findsWidgets);
    expect(find.textContaining('6,38'), findsOneWidget);
    expect(find.textContaining('358,314'), findsOneWidget);
    expect(find.text('nie leci'), findsOneWidget);
    expect(find.text('sucho'), findsOneWidget);
    expect(find.byType(WaterChart), findsOneWidget);
    expect(find.textContaining('średnio 400 L'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Godzinowo'));
    await tester.pumpAndSettle();
    expect(find.text('ZUŻYCIE DZIŚ · GODZINOWO'), findsOneWidget);
  });
}

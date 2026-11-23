import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/features/heating/heating_chart.dart';
import 'package:kassandra_android_tv/features/heating/heating_page.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';

void main() {
  final now = DateTime(2026, 11, 21, 18);

  Future<void> pump(WidgetTester tester, {double? Function(RoomSummary)? target}) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = DashboardController(DemoSource(clock: () => now), clock: () => now);
    addTearDown(c.dispose);
    await c.refresh();
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        builder: (context, child) => TvCanvas(child: child!),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(80),
            child: HeatingPage(controller: c, target: target),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens on a heating room with fresh sensor and draws its chart', (tester) async {
    await pump(tester);
    expect(find.text('Przedpokój · Parter'), findsOneWidget);
    expect(find.textContaining('Grzeje · obieg A2'), findsOneWidget);
    expect(find.byType(HeatingChart), findsOneWidget);
    expect(find.text('Wilgotność'), findsOneWidget);
  });

  testWidgets('focusing another room shows it; silent sensor gets a warning badge', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Pokój Kuby'));
    await tester.pumpAndSettle();
    expect(find.text('Pokój Kuby · Piętro'), findsOneWidget);
    expect(find.textContaining('czujnik milczy'), findsOneWidget);
    expect(find.text('Brak odczytów czujnika w tym okresie.'), findsOneWidget);
  });

  testWidgets('range pills switch the chart range; target shows as stat', (tester) async {
    await pump(tester, target: (_) => 22);
    expect(find.text('Cel (HA climate)'), findsOneWidget);
    expect(find.text('22,0 °C'), findsOneWidget);
    await tester.tap(find.text('7 dni'));
    await tester.pumpAndSettle();
    expect(tester.widget<HeatingChart>(find.byType(HeatingChart)).range, Range.week);
  });

  test('chart bounds are whole degrees, at least 3 °C, include target', () {
    final b = [Bucket(now, 21.4, 21.6, 21.8), Bucket(now, 22.0, 22.3, 22.5)];
    expect(HeatingChartPainter.bounds(b, null), (20.0, 23.0));
    expect(HeatingChartPainter.bounds(b, 19.0), (18.0, 23.0));
  });

  test('time ticks fall on round hours and midnights', () {
    final end = DateTime(2026, 11, 21, 19, 59);
    final day = HeatingChartPainter.ticks(end.subtract(const Duration(hours: 24)), end, Range.day);
    expect(day.map((e) => e.$2), ['00:00', '06:00', '12:00', '18:00']);
    final week = HeatingChartPainter.ticks(end.subtract(const Duration(days: 7)), end, Range.week);
    expect(week.length, 7);
    expect(week.every((e) => e.$1.hour == 0), isTrue);
  });
}

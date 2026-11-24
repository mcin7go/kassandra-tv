import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/features/dom/dom_page.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';

/// What a house without HA floors and room thermometers looks like after discovery: one floor,
/// ten thermostat-only rooms (no humidity).
class _TenRooms implements DashboardSource {
  static const names = [
    'Pokój Kuby', 'Biuro', 'Garaż', 'Buda', 'Łazienka (na dole)', //
    'Łazienka (na górze)', 'Przedpokój', 'Salon i Kuchnia', 'Sypialnia', 'Pokój Oli',
  ];
  final now = DateTime(2026, 11, 22, 15);

  @override
  Future<HomeSnapshot> home() async => HomeSnapshot(
    evaluatedAt: now,
    demo: false,
    floors: const [Floor('dom', 'Dom')],
    rooms: [
      for (var i = 0; i < names.length; i++)
        RoomSummary(
          roomId: 'r$i',
          name: names[i],
          floorId: 'dom',
          icon: guessRoomIcon(names[i]),
          temperature: Reading(20.0 + i / 10, Quality.fresh, now),
          humidity: const Reading(null, Quality.unknown, null),
          heating: i < 3 ? LoopState.on : LoopState.off,
        ),
    ],
    house: HouseSummary(
      outdoor: Reading(2.1, Quality.fresh, now),
      outdoorAvg: const Reading(null, Quality.unknown, null),
      hotWaterStorage: const Reading(null, Quality.unknown, null),
      boilerFlow: const Reading(null, Quality.unknown, null),
      boilerReturn: const Reading(null, Quality.unknown, null),
      circuitFlow: const Reading(null, Quality.unknown, null),
      circuitFlowDesired: const Reading(null, Quality.unknown, null),
    ),
  );

  @override
  Future<List<Bucket>> history(String roomId, Range range) async => const [];
  @override
  Future<List<Bucket>> outdoorHistory(Range range) async => const [];
  @override
  Future<List<(DateTime, DateTime)>> heatingRuns(String roomId, Range range) async => const [];
}

void main() {
  test('Dom scenes card: one room → „Salon · sceny” without the repeated word', () {
    final salon = domScenesTitle(const [
      ControlItem('scene.salon_cancun', 'Salon Cancun'),
      ControlItem('scene.salon_relaks', 'Relaks'),
      ControlItem('scene.salon_x', 'Salon'),
    ]);
    expect(salon.title, 'Salon · sceny');
    expect(salon.labels, ['Cancun', 'Relaks', 'Salon']);
    final mixed = domScenesTitle(const [
      ControlItem('scene.salon_jasne', 'Salon Jasne'),
      ControlItem('scene.sypialnia_noc', 'Sypialnia Noc'),
    ]);
    expect(mixed.title, 'Sceny');
    expect(mixed.labels, ['Salon Jasne', 'Sypialnia Noc']);
    expect(domScenesTitle(const []).title, 'Sceny');
  });

  testWidgets('ten rooms on one floor: two rows, full names, no „—%”, loops counted', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = DashboardController(_TenRooms())..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        builder: (context, child) => TvCanvas(child: child!),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
            child: DomPage(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final n in _TenRooms.names) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    // Two rows of five: the sixth room sits under the first one.
    final first = tester.getTopLeft(find.text('Pokój Kuby'));
    final sixth = tester.getTopLeft(find.text('Łazienka (na górze)'));
    expect(sixth.dx, closeTo(first.dx, 4)); // the focused first tile is scaled up a little
    expect(sixth.dy, greaterThan(first.dy + 80));
    expect(find.text('—%'), findsNothing);
    expect(find.textContaining('/ 10', findRichText: true), findsOneWidget); // ten loops, three heating
    expect(find.text('Pokój Kuby · Biuro · Garaż'), findsOneWidget); // no relay labels: room names
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('quick switches follow HA live, without waiting for a dashboard refresh', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Home.config = const HomeConfig(quick: [ControlItem('switch.kredens', 'Kredens')]);
    addTearDown(() => Home.config = HomeConfig.empty);
    final ha = HaReader(const HaConfig('http://192.168.1.10:8123', 't'));
    addTearDown(ha.dispose);
    void set(String state) {
      ha.entities = {
        'switch.kredens': HaEntity({'entity_id': 'switch.kredens', 'state': state, 'attributes': {}}),
      };
      ha.notifyListeners();
    }

    set('off');
    ha.fresh = true;
    final controller = DashboardController(_TenRooms(), interval: const Duration(hours: 1))..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        builder: (context, child) => TvCanvas(child: child!),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
            child: DomPage(controller: controller, ha: ha),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    bool on() => tester.widget<TvSwitch>(find.byType(TvSwitch)).on;
    expect(on(), isFalse);
    set('on'); // a state_changed event from HA
    await tester.pumpAndSettle();
    expect(on(), isTrue);
    expect(find.text('Włączone'), findsOneWidget);
    set('off');
    await tester.pumpAndSettle();
    expect(on(), isFalse);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/features/controls/controls_page.dart';
import 'package:kassandra_android_tv/features/dom/controls_config.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

HaEntity e(String id, String state, [Map<String, dynamic> attrs = const {}]) =>
    HaEntity({'entity_id': id, 'state': state, 'attributes': attrs});

void main() {
  const lamp = ControlItem('light.salon', 'Salon · Lampa 1');
  const kredens = ControlItem('switch.kredens', 'Kredens');

  test('controlView maps HA states to row text', () {
    expect(controlView(lamp, null).state, 'HA nie skonfigurowany');
    final ha = HaReader(const HaConfig('http://localhost:8123', 't'));
    addTearDown(ha.dispose);
    expect(controlView(lamp, ha).available, isTrue); // still loading → status text
    ha.entities = {
      'light.salon': e('light.salon', 'on', {'brightness': 204}),
      'switch.kredens': e('switch.kredens', 'off'),
      'light.x': e('light.x', 'unavailable'),
    };
    final v = controlView(lamp, ha);
    expect((v.on, v.state), (true, 'Włączona · 80%'));
    expect(controlView(kredens, ha).state, 'Wyłączone');
    expect(controlView(const ControlItem('light.x', 'X'), ha).state, 'Niedostępna w HA');
    expect(controlView(const ControlItem('light.missing', 'M'), ha).available, isFalse);
  });

  testWidgets('without HA rows are dimmed and OK explains why', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: kassandraTvTheme(),
        home: Scaffold(
          body: Padding(padding: const EdgeInsets.all(80), child: ControlsPage(ha: null, actions: null)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HA nie skonfigurowany'), findsNWidgets(kTvSwitches.length + kTvLights.length));
    await tester.tap(find.text('Jasne').first);
    await tester.pump();
    expect(find.textContaining('Sterowanie HA niedostępne'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('sceneGroups: Hue scenes from HA, favourites first, small rooms merged', () {
    final ha = HaReader(const HaConfig('http://localhost:8123', 't'));
    addTearDown(ha.dispose);
    HaEntity hue(String id, String name, String room, [String state = 'unknown']) =>
        e(id, state, {'friendly_name': name, 'group_name': room});
    ha.entities = {
      for (final x in [
        hue('scene.salon_cancun', 'Salon Cancun', 'Salon', '2026-11-21T19:27:00+00:00'),
        hue('scene.salon_jasne', 'Salon Jasne', 'Salon', '2026-11-21T19:26:00+00:00'),
        hue('scene.salon_energia', 'Salon Energia', 'Salon'),
        hue('scene.salon_rozowy', 'Salon różowy', 'Salon'),
        hue('scene.salon_lala', 'Salon lala', 'Salon'),
        hue('scene.sypialnia_rozowy', 'Sypialnia różowy', 'Sypialnia'),
        hue('scene.taras_wieczor', 'Taras Lampka nocna', 'Taras'),
        e('scene.taras_krokus', 'unavailable', {'friendly_name': 'Taras - Krokus', 'group_name': 'Taras'}),
        e('scene.koko_mniej', 'unknown', {'friendly_name': 'koko mniej niz 20.5'}),
      ])
        x.id: x,
    };
    final g = sceneGroups(ha, kTvScenes);
    expect(g.map((x) => x.name), ['Salon', 'Pozostałe']);
    expect(g[0].scenes.map((s) => s.label), ['Jasne', 'Cancun', 'Energia', 'Lala', 'Różowy']);
    expect(g[1].scenes.map((s) => s.label), ['Sypialnia · Różowy', 'Taras · Lampka nocna']);
    expect(lastScene(ha), 'scene.salon_cancun');
  });

  test('sceneGroups falls back to the favourites without HA', () {
    final g = sceneGroups(null, kTvScenes);
    expect(g.first.name, 'Salon');
    expect(g.first.scenes.first.label, 'Jasne');
  });
}

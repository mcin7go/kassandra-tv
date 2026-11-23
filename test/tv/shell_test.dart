import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/main.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

Future<void> pumpApp(WidgetTester tester, {Size screen = const Size(1920, 1080), double dpr = 1}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    KassandraTvApp(
      haConfig: const HaConfig('', ''),
      source: DemoSource(clock: () => DateTime(2026, 11, 21, 18)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shell shows tabs, HA status and footer hints', (tester) async {
    await pumpApp(tester);
    expect(find.text('Kassandra'), findsOneWidget);
    expect(find.text('Sterowanie'), findsOneWidget);
    expect(find.text('Ogrzewanie'), findsWidgets);
    expect(find.text('Ford'), findsOneWidget);
    expect(find.text('PV'), findsOneWidget);
    expect(find.text('Vaillant'), findsOneWidget);
    expect(find.text('Home Assistant nie skonfigurowany'), findsOneWidget);
    expect(find.text('Pokoje: dane przykładowe'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selecting tabs swaps pages without overflow', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Sterowanie').first);
    await tester.pumpAndSettle();
    expect(find.text('Kredens'), findsOneWidget);
    expect(find.text('Salon · Lampa 1'), findsOneWidget);
    expect(find.text('SCENY HUE'), findsOneWidget);

    await tester.tap(find.text('Ogrzewanie').first);
    await tester.pumpAndSettle();
    expect(find.text('Min 24 h'), findsOneWidget);
    expect(find.textContaining('Kocioł: zasilanie'), findsOneWidget);

    await tester.tap(find.text('Ford').first);
    await tester.pumpAndSettle();
    expect(find.text('Home Assistant nie skonfigurowany'), findsWidgets);
    expect(find.text('FordPass · Home Assistant'), findsOneWidget);

    await tester.tap(find.text('PV').first);
    await tester.pumpAndSettle();
    expect(find.text('Fotowoltaika · Home Assistant'), findsOneWidget);

    await tester.tap(find.text('Vaillant').first);
    await tester.pumpAndSettle();
    expect(find.text('Piec · eBUSd'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back from a page returns focus to the active tab', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Ogrzewanie').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gabinet'));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel ?? '', isNot(startsWith('tab')));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'tab Ogrzewanie');
  });

  testWidgets('canvas keeps the 1920×1080 layout on a 960×540 dp TV', (tester) async {
    await pumpApp(tester, dpr: 2);
    await tester.tap(find.text('Ogrzewanie').first);
    await tester.pumpAndSettle();
    expect(find.text('Min 24 h'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back on the tabs asks first; the second Back closes the app', (tester) async {
    var closed = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') closed++;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpApp(tester);
    await tester.tap(find.text('Ogrzewanie').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gabinet'));
    await tester.pumpAndSettle();

    // Page → tabs. The same press echoed (key + system back) must not count twice.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'tab Ogrzewanie');
    expect(find.text('Naciśnij Wstecz ponownie, aby zamknąć Kassandrę'), findsNothing);

    // Tabs: first Back only warns.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Naciśnij Wstecz ponownie, aby zamknąć Kassandrę'), findsOneWidget);
    expect(closed, 0);

    // The warning expires; Back after that warns again instead of closing.
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Naciśnij Wstecz ponownie, aby zamknąć Kassandrę'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(closed, 0);

    // Second Back within the window closes.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(closed, 1);
    await tester.pump(const Duration(seconds: 4));
  });
}

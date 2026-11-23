// Renders every tab of the demo house (1920×1080):
//
//   flutter test tool/screenshots_test.dart                                  # English → docs/screenshots/
//   flutter test tool/screenshots_test.dart --dart-define=KASSANDRA_LANG=pl   # Polish → docs/screenshots/pl/
//
// Not part of the normal test run (lives outside test/). Uses the real app, the demo
// Home Assistant (lib/demo) and the bundled Inter + Material Icons fonts.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kassandra_android_tv/demo/demo_home.dart';
import 'package:kassandra_android_tv/main.dart';
import 'package:kassandra_android_tv/setup/setup_screen.dart';
import 'package:kassandra_android_tv/setup/setup_server.dart';
import 'package:kassandra_android_tv/setup/setup_store.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final w in ['Light', 'Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$w.ttf').readAsBytesSync())));
  }
  await inter.load();
  // Material Icons from the Flutter SDK (tests otherwise draw boxes).
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  } else {
    stderr.writeln('MaterialIcons not found at ${icons.path}: icons will be boxes');
  }
}

void main() {
  testWidgets('demo screenshots', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Home.config = HomeConfig.empty;
    const lang = String.fromEnvironment('KASSANDRA_LANG');
    final pl = lang == 'pl';
    I18n.lang = pl ? Lang.pl : Lang.en;
    final dir = pl ? 'docs/screenshots/pl' : 'docs/screenshots';

    final now = DateTime.now();
    final demo = DemoHome(clock: () => now);
    final boundary = GlobalKey();
    await http.runWithClient(() async {
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: KassandraTvApp(haConfig: DemoHome.config, reader: demo.reader, home: DemoHome.homeFile),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await settle();
      Directory(dir).createSync(recursive: true);
      Future<void> shot(String name) async {
        await settle();
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final bytes = await tester.runAsync(() async {
          final image = await render.toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          return png!.buffer.asUint8List();
        });
        File('$dir/$name.png').writeAsBytesSync(bytes!);
      }

      // Tab label (Polish source text) → file name (Polish, English).
      const tabs = {
        'Dom': ('01-dom', '01-home'),
        'Sterowanie': ('02-sterowanie', '02-controls'),
        'Kamery': ('09-kamery', '09-cameras'),
        'Pogoda': ('03-pogoda', '03-weather'),
        'Ogrzewanie': ('04-ogrzewanie', '04-heating'),
        'Woda': ('05-woda', '05-water'),
        'Ford': ('06-ford', '06-ford'),
        'PV': ('07-pv', '07-solar'),
        'Vaillant': ('08-vaillant', '08-boiler'),
      };
      for (final MapEntry(key: label, value: (plFile, enFile)) in tabs.entries) {
        final file = pl ? plFile : enFile;
        final tab = find.text(tr(label)).first;
        expect(tab, findsOneWidget, reason: label);
        await tester.tap(tab);
        await shot(file);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      // First start: the setup screen with its QR code.
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: kassandraTvTheme(),
            builder: (context, child) => TvCanvas(child: child!),
            home: SetupScreen(
              store: MemorySetupStore(),
              onConfigured: (_) {},
              onDemo: () {},
              address: () async => '192.168.1.40',
              serverFactory: (submit, url) => SetupServer(onSubmit: submit, initialUrl: url, code: '482913'),
            ),
          ),
        ),
      );
      await shot(pl ? '00-konfiguracja' : '00-setup');
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    }, () => demo.client);
  });
}

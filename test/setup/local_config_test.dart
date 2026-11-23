import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/app_root.dart';
import 'package:kassandra_android_tv/main.dart';
import 'package:kassandra_android_tv/setup/local_config.dart';
import 'package:kassandra_android_tv/setup/setup_screen.dart';
import 'package:kassandra_android_tv/setup/setup_store.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('kassandra_ini'));
  tearDown(() => dir.deleteSync(recursive: true));

  void write(String name, String text) => File('${dir.path}/$name').writeAsStringSync(text);

  test('ini: sections, comments, quotes, any key case, BOM', () {
    expect(
      parseIni('﻿[homeassistant]\n; comment\n# another\nURL = "http://ha.local:8123"\ntoken=abc=def\n\nbroken line\n'),
      {'url': 'http://ha.local:8123', 'token': 'abc=def'},
    );
  });

  test('no files: nothing', () async {
    expect(await LocalConfig.load(dir: dir), isNull);
  });

  test('address + token + household file next to the program', () async {
    write('kassandra.ini', '[homeassistant]\nurl = http://192.168.1.10:8123\ntoken = t0k3n\n');
    write('home.json', '{"language": "en", "heating": {"setpointMax": 22}}');
    final c = (await LocalConfig.load(dir: dir))!;
    expect(c.ha!.url, 'http://192.168.1.10:8123');
    expect(c.ha!.token, 't0k3n');
    expect(c.home!.language, 'en');
    expect(c.home!.setpointMax, 22);
    expect(c.problems, isEmpty);
  });

  test('problems are reported, not fatal', () async {
    write('kassandra.ini', 'url = http://example.org\ntoken = x\nhome = missing.json\n');
    final c = (await LocalConfig.load(dir: dir))!;
    expect(c.ha, isNull); // plain http outside the home network
    expect(c.problems, hasLength(2));
    write('kassandra.ini', 'url = http://192.168.1.10:8123\ntoken = x\n');
    write('home.json', '[1, 2]');
    final d = (await LocalConfig.load(dir: dir))!;
    expect(d.ha, isNotNull);
    expect(d.home, isNull);
    expect(d.problems.single, contains('home.json'));
  });

  test('Tailscale addresses are fine over plain http', () async {
    write('kassandra.ini', 'url = http://100.97.171.108:8123\ntoken = t\n');
    expect((await LocalConfig.load(dir: dir))!.ha!.url, 'http://100.97.171.108:8123');
  });

  testWidgets('root: a broken ini opens the setup screen with the reason', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      KassandraRoot(
        store: MemorySetupStore(const SavedSetup('http://192.168.1.99:8123', 'old')),
        envConfig: const HaConfig('', ''),
        local: const LocalConfig(problems: ['kassandra.ini: the token is missing.']),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.byType(KassandraTvApp), findsNothing); // not the other, saved HA
    expect(find.text('kassandra.ini: the token is missing.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  });

  testWidgets('root: the ini wins over a saved setup and skips the setup screen', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemorySetupStore(const SavedSetup('http://192.168.1.99:8123', 'old'));
    await tester.pumpWidget(
      KassandraRoot(
        store: store,
        envConfig: const HaConfig('', ''),
        local: const LocalConfig(
          ha: HaConfig('http://192.168.1.10:8123', 't0k3n'),
          home: HomeConfig(setpointMax: 22),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.byType(SetupScreen), findsNothing);
    final app = tester.widget<KassandraTvApp>(find.byType(KassandraTvApp));
    expect(app.haConfig.url, 'http://192.168.1.10:8123');
    expect(app.home!.setpointMax, 22);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(seconds: 30)); // the reader's reconnect timers
    Home.config = HomeConfig.empty;
    AppHttp.demo = null;
  });
}

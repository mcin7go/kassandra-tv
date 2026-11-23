import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/app_root.dart';
import 'package:kassandra_android_tv/main.dart';
import 'package:kassandra_android_tv/setup/setup_screen.dart';
import 'package:kassandra_android_tv/setup/setup_server.dart';
import 'package:kassandra_android_tv/setup/setup_store.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

const _token = 'eyJhbGciOiJIUzI1NiJ9.test';

Future<(int, String)> _send(Uri uri, {String? form}) async {
  final client = HttpClient();
  try {
    final req = form == null ? await client.getUrl(uri) : await client.postUrl(uri);
    if (form != null) {
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      req.write(form);
    }
    final res = await req.close();
    return (res.statusCode, await utf8.decoder.bind(res).join());
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('setup address: the real network card, not Hyper-V / WSL / VPN / Tailscale', () {
    expect(
      pickLanAddress([
        ('vEthernet (NAT-Network)', '192.168.100.1'),
        ('Mostek sieciowy', '169.254.38.190'),
        ('vEthernet (WSL)', '172.31.128.1'),
        ('Ethernet', '192.168.1.205'),
        ('Tailscale', '100.116.127.93'),
        ('vpn-do-biura', '10.0.0.2'),
        ('Loopback Pseudo-Interface 1', '127.0.0.1'),
      ]),
      '192.168.1.205',
    );
    expect(pickLanAddress([('wlan0', '10.1.2.3'), ('tun0', '192.168.50.2')]), '10.1.2.3');
    expect(pickLanAddress([('Tailscale', '100.100.1.1')]), '100.100.1.1');
    expect(pickLanAddress([('lo', '127.0.0.1'), ('eth0', '169.254.1.1')]), isNull);
  });

  group('phone page served by the TV', () {
    // flutter_test answers every HttpClient request with 400; these talk to a real local server.
    setUp(() {
      final saved = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = saved);
    });

    test('only /<code> answers; the form reaches onSubmit; errors go back to the page', () async {
      final got = <SetupForm>[];
      final server = SetupServer(
        code: '123456',
        initialUrl: 'http://192.168.1.10:8123',
        onSubmit: (f) async {
          got.add(f);
          return f.token == 'bad' ? 'Home Assistant odrzucił token.' : null;
        },
      );
      final port = await server.start(port: 18099);
      addTearDown(server.stop);
      final base = Uri.parse('http://127.0.0.1:$port');

      expect((await _send(base.replace(path: '/'))).$1, 404);
      expect((await _send(base.replace(path: '/654321'))).$1, 404);

      final (status, page) = await _send(base.replace(path: '/123456'));
      expect(status, 200);
      expect(page, contains('value="http://192.168.1.10:8123"'));
      expect(page, contains('Tokeny długoterminowe'));

      String form(String token, [String home = '']) =>
          'url=${Uri.encodeQueryComponent('http://192.168.1.10:8123')}&token=${Uri.encodeQueryComponent(token)}'
          '&home=${Uri.encodeQueryComponent(home)}';
      final bad = await _send(base.replace(path: '/123456'), form: form('bad'));
      expect(bad.$2, contains('Home Assistant odrzucił token.'));
      expect(bad.$2, contains('>bad</textarea>')); // keeps what was typed

      final ok = await _send(base.replace(path: '/123456'), form: form(_token, '{"heating":{"setpointMax":22}}'));
      expect(ok.$2, contains('Połączono'));
      expect(got.last.token, _token);
      expect(got.last.homeJson, '{"heating":{"setpointMax":22}}');
    });

    test('the page escapes what it echoes back', () {
      final html = SetupServer.page(url: '"><script>x</script>', error: '<b>');
      expect(html, isNot(contains('<script>x')));
      expect(html, contains('&lt;b&gt;'));
    });

    test('a busy port moves to the next one; codes are 6 random digits', () async {
      final a = SetupServer(onSubmit: (_) async => null);
      final b = SetupServer(onSubmit: (_) async => null);
      final pa = await a.start(port: 18120);
      final pb = await b.start(port: pa);
      addTearDown(a.stop);
      addTearDown(b.stop);
      expect(pb, greaterThan(pa));
      expect(a.code, matches(RegExp(r'^\d{6}$')));
    });
  });

  group('checking Home Assistant', () {
    http.Client Function() ha(int status, [String body = '{"message":"API running."}']) =>
        () => MockClient((r) async {
          expect(r.url.path, '/api/');
          expect(r.headers['Authorization'], 'Bearer $_token');
          return http.Response(body, status);
        });

    test('ok, bad token, not HA, unreachable, bad input', () async {
      const cfg = HaConfig('http://192.168.1.10:8123', _token);
      expect(await checkHomeAssistant(cfg, clientFactory: ha(200)), isNull);
      expect(await checkHomeAssistant(cfg, clientFactory: ha(401)), 'Home Assistant odrzucił token.');
      expect(await checkHomeAssistant(cfg, clientFactory: ha(200, '<html>')), contains('Telewizor nie łączy się'));
      expect(await checkHomeAssistant(cfg, clientFactory: ha(200, '[]')), contains('nie ma API'));
      expect(
        await checkHomeAssistant(cfg, clientFactory: () => MockClient((_) async => throw http.ClientException('x'))),
        contains('Telewizor nie łączy się'),
      );
      expect(await checkHomeAssistant(const HaConfig('nonsense', _token)), contains('Wpisz poprawny adres'));
      expect(await checkHomeAssistant(const HaConfig('http://ha.example.com', _token)), contains('https://'));
      expect(await checkHomeAssistant(const HaConfig('http://192.168.1.10:8123', ' ')), 'Wklej token.');
    });

    test('saved setup: pasted household file parsed, broken one ignored', () {
      expect(const SavedSetup('u', 't', homeJson: '{"heating":{"setpointMax":21}}').home!.setpointMax, 21);
      expect(const SavedSetup('u', 't', homeJson: '{oops').home, isNull);
      expect(const SavedSetup('u', 't').home, isNull);
    });
  });

  group('TV screens', () {
    void tvSize(WidgetTester tester) {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets('first start: QR + link, the phone form saves and starts Kassandra', (tester) async {
      tvSize(tester);
      final store = MemorySetupStore();
      Future<String?> Function(SetupForm)? submit;
      SavedSetup? configured;
      await tester.pumpWidget(
        MaterialApp(
          theme: kassandraTvTheme(),
          home: SetupScreen(
            store: store,
            onConfigured: (s) => configured = s,
            onDemo: () {},
            address: () async => '192.168.1.40',
            check: (c) async => c.token == _token ? null : 'Home Assistant odrzucił token.',
            serverFactory: (onSubmit, url) {
              submit = onSubmit;
              return SetupServer(onSubmit: onSubmit, initialUrl: url, code: '424242');
            },
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(find.text('Połącz telewizor z Home Assistant'), findsOneWidget);
      expect(find.textContaining(':', findRichText: true), findsWidgets);
      expect(find.textContaining('/424242'), findsOneWidget);
      expect(find.text('Czekam na telefon…'), findsOneWidget);
      expect(find.text('Tryb demo (bez Home Assistant)'), findsOneWidget);

      expect(
        await tester.runAsync(() => submit!(const SetupForm('http://192.168.1.10:8123', 'nope', null))),
        'Home Assistant odrzucił token.',
      );
      await tester.pump();
      expect(find.text('Home Assistant odrzucił token.'), findsOneWidget);
      expect(store.value, isNull);

      expect(
        await tester.runAsync(() => submit!(const SetupForm('http://192.168.1.10:8123', _token, '[1]'))),
        contains('obiekt JSON'),
      );

      expect(await tester.runAsync(() => submit!(const SetupForm('http://192.168.1.10:8123', _token, null))), isNull);
      await tester.pump();
      expect(find.text('Połączono. Uruchamiam Kassandrę…'), findsOneWidget);
      expect(store.value!.token, _token);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
      expect(configured!.url, 'http://192.168.1.10:8123');
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    });

    testWidgets('root: no setup → setup screen; demo button → demo house; gear → setup again', (tester) async {
      tvSize(tester);
      await tester.pumpWidget(KassandraRoot(store: MemorySetupStore(), envConfig: const HaConfig('', '')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(find.byType(SetupScreen), findsOneWidget);

      await tester.tap(find.text('Tryb demo (bez Home Assistant)'));
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(KassandraTvApp), findsOneWidget);
      expect(AppHttp.demo, isNotNull);
      expect(find.text('Ogrzewanie'), findsWidgets);

      await tester.tap(find.byType(SettingsButton));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.text('Wróć'), findsOneWidget); // back to the demo
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      AppHttp.demo = null;
      Home.config = HomeConfig.empty;
    });

    testWidgets('root: a saved setup starts Kassandra directly', (tester) async {
      tvSize(tester);
      final store = MemorySetupStore(const SavedSetup('http://192.168.1.10:8123', _token));
      await tester.pumpWidget(KassandraRoot(store: store, envConfig: const HaConfig('', '')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(find.byType(SetupScreen), findsNothing);
      final app = tester.widget<KassandraTvApp>(find.byType(KassandraTvApp));
      expect(app.haConfig.url, 'http://192.168.1.10:8123');
      expect(app.onSettings, isNotNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 30)); // the reader's reconnect timers
    });
  });

  testWidgets('HA rejects the token later: the app says so and OK reconnects', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reader = _RejectingReader();
    var settings = 0;
    await tester.pumpWidget(
      KassandraTvApp(
        haConfig: const HaConfig('http://192.168.1.10:8123', _token),
        reader: reader,
        layout: (_) async => HaLayout.none,
        onSettings: () => settings++,
      ),
    );
    await tester.pump();
    expect(find.text('Home Assistant odrzucił token'), findsNothing);

    reader.reject();
    await tester.pump();
    await tester.pump();
    expect(find.text('Home Assistant odrzucił token'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(settings, 1);
    await tester.pumpWidget(const SizedBox()); // the app disposes the reader
    Home.config = HomeConfig.empty;
  });
}

class _RejectingReader extends HaReader {
  _RejectingReader() : super(const HaConfig('http://192.168.1.10:8123', _token)) {
    entities = {
      'climate.salon': HaEntity({'entity_id': 'climate.salon', 'state': 'heat', 'attributes': {}}),
    };
    fresh = true;
  }

  @override
  Future<void> start() async {}

  void reject() {
    authInvalid = true;
    fresh = false;
    notifyListeners();
  }
}

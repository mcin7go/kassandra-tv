import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../shared/i18n/i18n.dart';

/// The form the phone sends.
class SetupForm {
  final String url;
  final String token;
  final String? homeJson;
  const SetupForm(this.url, this.token, this.homeJson);
}

/// Tiny web page served by the TV during setup, so the long HA token is pasted on a phone
/// instead of typed with the remote. Only `/<code>` answers (the code is in the QR), only
/// while the setup screen is open, only in the home network.
class SetupServer {
  /// Checks and saves the form; returns an error for the page, or null when done.
  final Future<String?> Function(SetupForm form) onSubmit;

  /// Prefill for the address field (e.g. the current HA address when reconfiguring).
  final String initialUrl;
  final String code;

  SetupServer({required this.onSubmit, this.initialUrl = 'http://homeassistant.local:8123', String? code})
    : code = code ?? _newCode();

  static String _newCode() {
    final r = Random.secure();
    return List.generate(6, (_) => r.nextInt(10)).join();
  }

  HttpServer? _server;
  int? get port => _server?.port;

  /// Binds the first free port from [port] up.
  Future<int> start({int port = 8099, int tries = 10}) async {
    Object? last;
    for (var p = port; p < port + tries; p++) {
      try {
        final server = await HttpServer.bind(InternetAddress.anyIPv4, p);
        _server = server;
        server.listen(_handle, onError: (_) {});
        return p;
      } on SocketException catch (e) {
        last = e;
      }
    }
    throw last ?? StateError('no free port');
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      if (req.uri.path != '/$code') {
        res.statusCode = HttpStatus.notFound;
        res.write('Not found');
        return;
      }
      res.headers.contentType = ContentType.html;
      res.headers.set('Cache-Control', 'no-store');
      if (req.method == 'GET') {
        res.write(page(url: initialUrl));
        return;
      }
      if (req.method != 'POST') {
        res.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final body = await utf8.decoder.bind(req).fold<String>('', (a, b) {
        if (a.length + b.length > 512 * 1024) throw const FormatException('too big');
        return a + b;
      });
      final f = Uri.splitQueryString(body);
      final form = SetupForm(f['url'] ?? '', f['token'] ?? '', f['home']);
      final error = await onSubmit(form);
      res.write(
        error == null
            ? page(done: true)
            : page(url: form.url, token: form.token, home: form.homeJson ?? '', error: error),
      );
    } catch (_) {
      res.statusCode = HttpStatus.badRequest;
      res.write(page(error: tr('Nie udało się odczytać formularza.')));
    } finally {
      await res.close();
    }
  }

  /// The phone page (Polish, no external resources).
  static String page({String url = '', String token = '', String home = '', String? error, bool done = false}) {
    String e(String s) => const HtmlEscape(HtmlEscapeMode.attribute).convert(s);
    final body = done
        ? '''
<div class="ok">✓ ${tr('Połączono z Home Assistant.')}</div>
<p>${tr('Telewizor uruchamia Kassandrę. Możesz zamknąć tę stronę.')}</p>'''
        : '''
${error == null ? '' : '<div class="err">${e(error)}</div>'}
<form method="post">
  <label>${tr('Adres Home Assistant')}
    <input name="url" value="${e(url)}" placeholder="http://homeassistant.local:8123" autocapitalize="off" autocorrect="off" inputmode="url">
  </label>
  <label>${tr('Token (długoterminowy)')}
    <textarea name="token" rows="4" autocapitalize="off" autocorrect="off" spellcheck="false" placeholder="eyJ...">${e(token)}</textarea>
  </label>
  <p class="hint">${tr('W Home Assistant: twój profil → Bezpieczeństwo → Tokeny długoterminowe → Utwórz token. Najlepiej dla osobnego użytkownika „Telewizor”.')}</p>
  <details${home.isEmpty ? '' : ' open'}><summary>${tr('Plik domu (opcjonalnie)')}</summary>
    <p class="hint">${tr('Bez pliku Kassandra sama znajdzie pokoje, termostaty, sceny i kamery. Wklej home.json, żeby zmienić nazwy, kolejność albo dodać fotowoltaikę.')}</p>
    <textarea name="home" rows="8" spellcheck="false" placeholder="{ }">${e(home)}</textarea>
  </details>
  <button type="submit">${tr('Połącz telewizor')}</button>
</form>''';
    return '''<!doctype html>
<html lang="${I18n.english ? 'en' : 'pl'}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${tr('Kassandra — konfiguracja')}</title>
<style>
 body{font-family:system-ui,sans-serif;background:#0b0c0e;color:#eee;margin:0;padding:20px;max-width:560px}
 h1{font-size:22px;margin:0 0 16px} label{display:block;margin:14px 0 4px;font-weight:600}
 input,textarea{box-sizing:border-box;width:100%;margin-top:6px;padding:12px;border-radius:10px;border:1px solid #333;
   background:#16181c;color:#eee;font-size:16px;font-family:ui-monospace,monospace}
 button{margin-top:18px;width:100%;padding:14px;border:0;border-radius:12px;background:#2dd4bf;color:#04201c;
   font-size:17px;font-weight:700} .hint{color:#9aa;font-size:14px} summary{margin-top:16px;cursor:pointer}
 .err{background:#3a1414;color:#ffb4b4;padding:12px;border-radius:10px} .ok{background:#0f2e2a;color:#7ff0dd;
   padding:14px;border-radius:10px;font-size:18px}
</style></head><body><h1>${tr('Kassandra · telewizor')}</h1>$body</body></html>''';
  }
}

/// The TV's (or PC's) address in the home network, or null.
Future<String?> lanAddress() async {
  try {
    final all = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return pickLanAddress([
      for (final i in all)
        for (final a in i.addresses) (i.name, a.address),
    ]);
  } catch (_) {
    return null;
  }
}

/// Virtual and tunnel adapters: Hyper-V / WSL / Docker switches, VMs, VPNs, Tailscale.
final _virtual = RegExp(
  r'vEthernet|WSL|Hyper-V|Default Switch|VirtualBox|VMware|vmnet|docker|^br-|veth|virbr|Tailscale|ZeroTier|'
  r'VPN|WireGuard|^wg|^tun|^tap|^utun|Loopback|Bluetooth',
  caseSensitive: false,
);

/// Picks the address a phone on the same Wi-Fi can reach: physical adapters before virtual ones,
/// then 192.168/16, 10/8, 172.16/12. Link-local, loopback and CGNAT (100.64/10, Tailscale) come last.
String? pickLanAddress(List<(String, String)> candidates) {
  int rank((String, String) c) {
    final (name, a) = c;
    final o = a.split('.').map(int.tryParse).toList();
    if (o.length != 4 || o.contains(null)) return 1000;
    if (o[0] == 127 || (o[0] == 169 && o[1] == 254)) return 1000;
    var r = switch (o) {
      [192, 168, ...] => 0,
      [10, ...] => 1,
      [172, final b, ...] when b! >= 16 && b <= 31 => 2,
      [100, final b, ...] when b! >= 64 && b <= 127 => 5,
      _ => 4,
    };
    if (_virtual.hasMatch(name)) r += 10;
    return r;
  }

  final usable = candidates.where((c) => rank(c) < 1000).toList();
  if (usable.isEmpty) return null;
  usable.sort((a, b) => rank(a).compareTo(rank(b)));
  return usable.first.$2;
}

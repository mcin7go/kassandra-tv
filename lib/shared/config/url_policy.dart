/// URL rules for the Home Assistant address.
///
/// Plain HTTP is accepted only inside the home network: private IPv4 ranges
/// (10/8, 172.16/12, 192.168/16), `*.local` / `*.lan` / `*.home.arpa` names and `localhost`,
/// plus Tailscale (100.64/10 and `*.ts.net`), whose traffic is encrypted by WireGuard.
/// Anything else needs HTTPS.
const localHosts = {'localhost', '127.0.0.1'};

/// True for hosts that are only reachable inside the home network.
bool isLanHost(String host) {
  final h = host.toLowerCase();
  if (localHosts.contains(h) ||
      h.endsWith('.local') ||
      h.endsWith('.lan') ||
      h.endsWith('.home.arpa') ||
      h.endsWith('.ts.net')) {
    return true;
  }
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(h);
  if (m == null) return false;
  final o = [for (var i = 1; i <= 4; i++) int.parse(m.group(i)!)];
  if (o.any((x) => x > 255)) return false;
  return o[0] == 10 ||
      (o[0] == 172 && o[1] >= 16 && o[1] <= 31) ||
      (o[0] == 192 && o[1] == 168) ||
      (o[0] == 100 && o[1] >= 64 && o[1] <= 127); // Tailscale / CGNAT
}

String? validateBaseUrl(String url, String name) {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      !['http', 'https'].contains(uri.scheme) ||
      !RegExp(r'^(/[A-Za-z0-9_-]+)*/?$').hasMatch(uri.path)) {
    return 'Ustaw poprawny $name w lokalnym .env.';
  }
  if (uri.scheme == 'http' && !isLanHost(uri.host)) {
    return 'HTTP ($name) dozwolone tylko w sieci domowej; poza nią użyj HTTPS.';
  }
  return null;
}

/// Joins an API path onto an optional base path prefix (e.g. `/ha` + `/api/states`).
Uri joinEndpoint(String base, String path) {
  final uri = Uri.parse(base);
  final prefix = uri.path.endsWith('/') ? uri.path.substring(0, uri.path.length - 1) : uri.path;
  return uri.replace(path: '$prefix$path');
}

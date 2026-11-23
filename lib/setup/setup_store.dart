import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../shared/config/url_policy.dart';
import '../shared/shared.dart';

/// What the user entered on the phone during setup, kept on the TV.
class SavedSetup {
  final String url;
  final String token;

  /// Optional household file pasted on the phone (wins over the bundled one).
  final String? homeJson;

  const SavedSetup(this.url, this.token, {this.homeJson});

  HaConfig get config => HaConfig(url.trim(), token.trim());

  /// The pasted household file, or null when none / broken.
  HomeConfig? get home {
    final raw = homeJson;
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      return j is Map ? HomeConfig.fromJson(Map<String, dynamic>.from(j)) : null;
    } catch (_) {
      return null;
    }
  }
}

abstract class SetupStore {
  Future<SavedSetup?> load();
  Future<void> save(SavedSetup setup);
  Future<void> clear();
}

/// Android SharedPreferences (app-private storage; removed with the app).
class PrefsSetupStore implements SetupStore {
  static const _url = 'kasandra.ha_url', _token = 'kasandra.ha_token', _home = 'kasandra.home_json';

  @override
  Future<SavedSetup?> load() async {
    final p = await SharedPreferences.getInstance();
    final url = p.getString(_url), token = p.getString(_token);
    if (url == null || token == null) return null;
    return SavedSetup(url, token, homeJson: p.getString(_home));
  }

  @override
  Future<void> save(SavedSetup s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_url, s.url.trim());
    await p.setString(_token, s.token.trim());
    if (s.homeJson == null || s.homeJson!.trim().isEmpty) {
      await p.remove(_home);
    } else {
      await p.setString(_home, s.homeJson!);
    }
  }

  @override
  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_url);
    await p.remove(_token);
    await p.remove(_home);
  }
}

class MemorySetupStore implements SetupStore {
  SavedSetup? value;
  MemorySetupStore([this.value]);
  @override
  Future<SavedSetup?> load() async => value;
  @override
  Future<void> save(SavedSetup s) async => value = s;
  @override
  Future<void> clear() async => value = null;
}

/// Checks address + token against HA (`GET /api/`). Null when HA answered „API running.”,
/// else a message for the phone page (Polish).
Future<String?> checkHomeAssistant(HaConfig config, {http.Client Function()? clientFactory}) async {
  if (config.error != null) {
    if (validateBaseUrl(config.url, 'HA_URL') != null) {
      final uri = Uri.tryParse(config.url);
      return uri != null && uri.scheme == 'http' && uri.hasAuthority
          ? tr('Poza siecią domową użyj adresu https://.')
          : tr('Wpisz poprawny adres, np. http://homeassistant.local:8123.');
    }
    return tr('Wklej token.');
  }
  final client = (clientFactory ?? http.Client.new)();
  try {
    final r = await client
        .get(config.endpoint('/api/'), headers: {'Authorization': 'Bearer ${config.token}'})
        .timeout(const Duration(seconds: 10));
    if (r.statusCode == 401 || r.statusCode == 403) return tr('Home Assistant odrzucił token.');
    if (r.statusCode != 200) return tr('Home Assistant odpowiedział HTTP {statusCode}.', {'statusCode': r.statusCode});
    final body = jsonDecode(utf8.decode(r.bodyBytes));
    if (body is! Map || body['message'] == null) return tr('Pod tym adresem nie ma API Home Assistant.');
    return null;
  } catch (_) {
    return tr('Telewizor nie łączy się z {url} — sprawdź adres i sieć.', {'url': config.url});
  } finally {
    client.close();
  }
}

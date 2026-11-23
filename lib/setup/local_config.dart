import 'dart:convert';
import 'dart:io';

import '../shared/config/url_policy.dart';
import '../shared/shared.dart';

/// Settings from a `kassandra.ini` file next to the program (Windows / desktop), so a PC can be
/// set up by writing a file instead of using the setup page:
///
/// ```ini
/// [homeassistant]
/// url = http://192.168.1.10:8123
/// token = eyJhbGciOi...
/// ; optional: household file, relative to this file
/// home = home.json
/// ```
///
/// A `home.json` next to the program is picked up even without the `home` line.
class LocalConfig {
  final HaConfig? ha;
  final HomeConfig? home;

  /// What was wrong with the file (shown in the log; the app then falls back to the setup page).
  final List<String> problems;
  const LocalConfig({this.ha, this.home, this.problems = const []});

  static const fileName = 'kassandra.ini';

  /// Reads `kassandra.ini` (and `home.json`) from [dir], by default the program's folder.
  /// Null on Android (no such folder for the user) or when neither file exists.
  static Future<LocalConfig?> load({Directory? dir}) async {
    if (dir == null && (Platform.isAndroid || Platform.isIOS)) return null;
    final folder = dir ?? File(Platform.resolvedExecutable).parent;
    final ini = File('${folder.path}${Platform.pathSeparator}$fileName');
    final values = await ini.exists() ? parseIni(await ini.readAsString()) : const <String, String>{};
    final problems = <String>[];

    HaConfig? ha;
    final url = values['url'] ?? '';
    final token = values['token'] ?? '';
    if (url.isNotEmpty || token.isNotEmpty) {
      final c = HaConfig(url, token);
      final uri = Uri.tryParse(url);
      if (c.error == null) {
        ha = c;
      } else if (url.isEmpty || uri == null || !uri.hasAuthority) {
        problems.add(tr('{file}: niepoprawny adres „{url}”.', {'file': fileName, 'url': url}));
      } else if (validateBaseUrl(url, 'url') != null) {
        problems.add(
          tr('{file}: {url} jest poza siecią domową — użyj https:// albo adresu z sieci domowej.', {
            'file': fileName,
            'url': url,
          }),
        );
      } else {
        problems.add(tr('{file}: brak tokenu.', {'file': fileName}));
      }
    }

    HomeConfig? home;
    final homeName = values['home'] ?? 'home.json';
    final homeFile = File(
      File(homeName).isAbsolute ? homeName : '${folder.path}${Platform.pathSeparator}$homeName',
    );
    if (await homeFile.exists()) {
      try {
        final j = jsonDecode(await homeFile.readAsString());
        if (j is! Map) throw const FormatException('expected a JSON object');
        home = HomeConfig.fromJson(Map<String, dynamic>.from(j));
      } catch (e) {
        problems.add(tr('{file}: niepoprawny plik domu ({e}).', {'file': homeFile.path, 'e': e}));
      }
    } else if (values.containsKey('home')) {
      problems.add(tr('{file}: nie ma pliku {home}.', {'file': fileName, 'home': homeFile.path}));
    }

    if (ha == null && home == null && problems.isEmpty) return null;
    return LocalConfig(ha: ha, home: home, problems: problems);
  }
}

/// `key = value` lines; `[sections]`, blank lines and `;` / `#` comments are ignored. Keys are
/// case-insensitive; values may be quoted.
Map<String, String> parseIni(String text) {
  final out = <String, String>{};
  for (var line in const LineSplitter().convert(text.replaceFirst('﻿', ''))) {
    line = line.trim();
    if (line.isEmpty || line.startsWith(';') || line.startsWith('#') || line.startsWith('[')) continue;
    final i = line.indexOf('=');
    if (i <= 0) continue;
    var v = line.substring(i + 1).trim();
    if (v.length >= 2 && (v.startsWith('"') && v.endsWith('"') || v.startsWith("'") && v.endsWith("'"))) {
      v = v.substring(1, v.length - 1);
    }
    out[line.substring(0, i).trim().toLowerCase()] = v;
  }
  return out;
}

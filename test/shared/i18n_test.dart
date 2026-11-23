import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

/// Every `tr('…')` literal in lib/.
Map<String, String> _trKeys() {
  final rx = RegExp(r"""\btr\(\s*(?:'((?:[^'\\\n]|\\.)*)'|"((?:[^"\\\n]|\\.)*)")""");
  final keys = <String, String>{};
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart')) continue;
    for (final m in rx.allMatches(f.readAsStringSync())) {
      // Source text → runtime string (the only escapes used are \n and \').
      final k = (m.group(1) ?? m.group(2)!).replaceAll(r'\n', '\n').replaceAll(r"\'", "'");
      keys[k] = f.path;
    }
  }
  return keys;
}

Set<String> _placeholders(String s) => {for (final m in RegExp(r'\{(\w+)\}').allMatches(s)) m.group(1)!};

void main() {
  tearDown(() => I18n.lang = Lang.pl);

  test('every tr() text has an English translation with the same placeholders', () {
    final keys = _trKeys();
    expect(keys.length, greaterThan(300));
    final missing = [
      for (final k in keys.keys)
        if (!kEnglish.containsKey(k)) '${keys[k]}: $k',
    ];
    expect(missing, isEmpty, reason: 'add these to lib/shared/i18n/en.dart');
    for (final k in keys.keys) {
      expect(_placeholders(kEnglish[k]!), _placeholders(k), reason: k);
    }
  });

  test('English texts contain no Polish letters', () {
    final pl = RegExp('[ąćęłńóśźżĄĆĘŁŃÓŚŹŻ]');
    expect([
      for (final e in kEnglish.entries)
        if (pl.hasMatch(e.value)) e.key,
    ], isEmpty);
  });

  test('tr: Polish by default, English when chosen, placeholders filled', () {
    expect(tr('Ostatni ruch: {ago}', {'ago': '5 min'}), 'Ostatni ruch: 5 min');
    I18n.lang = Lang.en;
    expect(tr('Ostatni ruch: {ago}', {'ago': '5 min'}), 'Last motion: 5 min');
    expect(tr('Ogrzewanie'), 'Heating');
    expect(tr('tekst bez tłumaczenia'), 'tekst bez tłumaczenia');
    expect(decimal(21.46), '21.5');
    expect(weekdayShort(DateTime.monday), 'Mon');
    expect(weekdayLong(DateTime.sunday), 'Sunday');
    I18n.lang = Lang.pl;
    expect(decimal(21.46), '21,5');
    expect(weekdayShort(DateTime.wednesday), 'śr');
  });

  test('language: household file first, then the TV', () {
    expect(I18n.pick(configured: 'en', deviceLanguage: 'pl'), Lang.en);
    expect(I18n.pick(configured: 'PL', deviceLanguage: 'en'), Lang.pl);
    expect(I18n.pick(configured: '', deviceLanguage: 'pl'), Lang.pl);
    expect(I18n.pick(deviceLanguage: 'de'), Lang.en);
    expect(HomeConfig.fromJson({'language': 'en'}).language, 'en');
    expect(const HomeConfig(language: 'pl').over(const HomeConfig(language: 'en')).language, 'pl');
  });

  test('tabs named in Polish still work when the interface is English', () {
    I18n.lang = Lang.en;
    expect(moduleLabel(HomeModule.heating), 'Heating');
    for (final m in HomeModule.values) {
      expect(
        moduleLabel(m),
        isNot(matches(RegExp('[ąćęłńóśźż]|^(Dom|Sterowanie|Kamery|Pogoda|Ogrzewanie|Woda)\$'))),
        reason: m.name,
      );
    }
    expect(tabOrder(HomeModule.values.toSet(), ['Ogrzewanie', 'weather', 'Cameras']), [
      HomeModule.dom,
      HomeModule.heating,
      HomeModule.weather,
      HomeModule.cameras,
    ]);
  });
}

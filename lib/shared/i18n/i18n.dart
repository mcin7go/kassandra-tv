/// Interface language. Polish is the source language: every user-visible text is written in
/// Polish and wrapped in [tr]; the English text comes from [kEnglish] (`en.dart`).
/// A test checks that every `tr('…')` in lib/ has an English entry.
library;

import 'en.dart';

export 'en.dart' show kEnglish;

enum Lang { pl, en }

abstract final class I18n {
  static Lang lang = Lang.pl;
  static bool get english => lang == Lang.en;

  /// Decimal separator of the language (21,5 °C / 21.5 °C).
  static String get decimal => english ? '.' : ',';

  /// `language` from the household file wins; else Polish TVs get Polish, the rest English.
  static Lang pick({String? configured, String? deviceLanguage}) {
    final c = configured?.trim().toLowerCase();
    if (c == 'pl' || c == 'polski' || c == 'polish') return Lang.pl;
    if (c == 'en' || c == 'english' || c == 'angielski') return Lang.en;
    return deviceLanguage?.toLowerCase() == 'pl' ? Lang.pl : Lang.en;
  }
}

/// [pl] in the current language. `{name}` placeholders are filled from [args]:
/// `tr('Ostatni ruch: {ago}', {'ago': x})`.
String tr(String pl, [Map<String, Object?> args = const {}]) {
  var s = I18n.english ? (kEnglish[pl] ?? pl) : pl;
  for (final e in args.entries) {
    s = s.replaceAll('{${e.key}}', '${e.value ?? ''}');
  }
  return s;
}

const _shortPl = ['pn', 'wt', 'śr', 'cz', 'pt', 'sb', 'nd'];
const _shortEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _longPl = ['Poniedziałek', 'Wtorek', 'Środa', 'Czwartek', 'Piątek', 'Sobota', 'Niedziela'];
const _longEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// `DateTime.weekday` (1 = Monday) → „pn” / „Mon”.
String weekdayShort(int weekday) => (I18n.english ? _shortEn : _shortPl)[(weekday - 1) % 7];

/// `DateTime.weekday` → „Poniedziałek” / „Monday”.
String weekdayLong(int weekday) => (I18n.english ? _longEn : _longPl)[(weekday - 1) % 7];

/// A number with the language's decimal separator.
String decimal(double v, [int digits = 1]) => v.toStringAsFixed(digits).replaceAll('.', I18n.decimal);

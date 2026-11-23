import 'package:kassandra_android_tv/shared/shared.dart';

/// Solar entities of the active household ([Home.config] `solar`; keys as in
/// `docs/home.example.json`). Missing ones never exist in HA, so they render as „—”.
abstract final class SolarIds {
  static SolarSetup get _s => Home.config.solar ?? const SolarSetup({});

  // Inverter
  static String get powerAc => _s['powerAc']; // W
  static String get powerDc => _s['powerDc']; // W
  static String get daily => _s['daily']; // kWh
  static String get monthly => _s['monthly']; // kWh
  static String get yearly => _s['yearly']; // kWh
  static String get total => _s['total']; // kWh
  static String get efficiency => _s['efficiency']; // %
  static String get temp => _s['temp']; // °C
  static String get state => _s['state'];
  static String get pvLink => _s['pvLink'];
  static String get pv1Current => _s['pv1Current']; // A
  static String get pv2Voltage => _s['pv2Voltage']; // V
  static String get pv2Current => _s['pv2Current']; // A

  // Battery
  static String get battSoc => _s['battSoc']; // %
  static String get battPower => _s['battPower']; // W
  static String get battPackPower => _s['battPackPower']; // W
  static String get battChargeDay => _s['battChargeDay']; // kWh
  static String get battDischargeDay => _s['battDischargeDay']; // kWh

  // Grid meter
  static String get gridPower => _s['gridPower']; // W (+ export, − import)
  static String get gridImport => _s['gridImport']; // W
  static String get gridDay => _s['gridDay']; // kWh
  static String get gridKwh => _s['gridKwh']; // kWh net
  static String get meterUse => _s['meterUse']; // kWh
  static String get meterExport => _s['meterExport']; // kWh
  static String get meterStatus => _s['meterStatus'];

  static List<String> get watched => _s.watched;
}

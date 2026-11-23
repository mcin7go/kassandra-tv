import '../design/widgets.dart';
import '../i18n/i18n.dart';

// Re-exported so screens get the whole snapshot vocabulary from one import.
export '../design/widgets.dart' show KStatus, Trend, agoPl;

/// What the Home and Heating tabs show: rooms, heating loops and house readings (read-only).
enum Quality { fresh, stale, unknown, invalid }

enum LoopState { on, off, unknown }

class Reading {
  final double? value;
  final Quality quality;
  final DateTime? at;
  const Reading(this.value, this.quality, this.at);
  bool get usable => value != null && quality != Quality.invalid;
}

class Floor {
  final String id;
  final String name;
  const Floor(this.id, this.name);
}

class RoomSummary {
  final String roomId;
  final String name;
  final String floorId;
  final String icon;
  final Reading temperature;
  final Reading humidity;
  final Trend? trend;
  final double? min24;
  final double? max24;
  final String? heatingLabel; // heating loop label, e.g. "A2"
  final LoopState heating;
  final double heatingHours24; // how long the loop ran in the last 24 h
  /// Optional precomputed status and warning; when null they are derived from the readings.
  final KStatus? coreStatus;
  final bool? coreHeatingWarning;

  const RoomSummary({
    required this.roomId,
    required this.name,
    required this.floorId,
    required this.icon,
    required this.temperature,
    required this.humidity,
    this.trend,
    this.min24,
    this.max24,
    this.heatingLabel,
    this.heating = LoopState.unknown,
    this.heatingHours24 = 0,
    this.coreStatus,
    this.coreHeatingWarning,
  });

  RoomSummary withHeatingHours(double hours) => RoomSummary(
    roomId: roomId,
    name: name,
    floorId: floorId,
    icon: icon,
    temperature: temperature,
    humidity: humidity,
    trend: trend,
    min24: min24,
    max24: max24,
    heatingLabel: heatingLabel,
    heating: heating,
    heatingHours24: hours,
    coreStatus: coreStatus,
    coreHeatingWarning: coreHeatingWarning,
  );

  /// A heating loop running while its control sensor is silent (e.g. Pokój Kuby).
  bool get heatingOnStaleSensor =>
      coreHeatingWarning ?? (heating == LoopState.on && temperature.quality != Quality.fresh);

  KStatus get status =>
      coreStatus ??
      switch (temperature.quality) {
        Quality.fresh => KStatus.ok,
        Quality.stale => KStatus.stale,
        Quality.invalid => KStatus.offline,
        Quality.unknown => KStatus.unknown,
      };
}

class HouseSummary {
  final Reading outdoor;
  final Reading outdoorAvg;
  final Reading hotWaterStorage;
  final Reading boilerFlow;
  final Reading boilerReturn;
  final Reading circuitFlow;
  final Reading circuitFlowDesired;
  const HouseSummary({
    required this.outdoor,
    required this.outdoorAvg,
    required this.hotWaterStorage,
    required this.boilerFlow,
    required this.boilerReturn,
    required this.circuitFlow,
    required this.circuitFlowDesired,
  });
}

class HomeSnapshot {
  final DateTime evaluatedAt;
  final bool demo;
  final List<Floor> floors;
  final List<RoomSummary> rooms;
  final HouseSummary house;
  const HomeSnapshot({
    required this.evaluatedAt,
    required this.demo,
    required this.floors,
    required this.rooms,
    required this.house,
  });

  int get loopsOn => rooms.where((r) => r.heating == LoopState.on).length;

  /// Only real problems: silent/offline sensors and loops heating without a working sensor.
  /// "unknown" (no reading yet, e.g. right after Kassandra started) is not a warning.
  List<RoomSummary> get warnings =>
      rooms.where((r) => r.status == KStatus.stale || r.status == KStatus.offline || r.heatingOnStaleSensor).toList();
}

class Bucket {
  final DateTime start;
  final double min;
  final double avg;
  final double max;
  const Bucket(this.start, this.min, this.avg, this.max);
}

enum Range { day, week, month }

extension RangeX on Range {
  String get label => switch (this) {
    Range.day => '24 h',
    Range.week => tr('7 dni'),
    Range.month => tr('30 dni'),
  };
  Duration get span => switch (this) {
    Range.day => const Duration(hours: 24),
    Range.week => const Duration(days: 7),
    Range.month => const Duration(days: 30),
  };
  Duration get bucket => switch (this) {
    Range.day => const Duration(minutes: 15),
    Range.week => const Duration(hours: 1),
    Range.month => const Duration(days: 1),
  };
}

/// Source of dashboard data: Home Assistant ([HaHomeSource]) or the sample house ([DemoSource]).
abstract class DashboardSource {
  Future<HomeSnapshot> home();
  Future<List<Bucket>> history(String roomId, Range range);
  Future<List<Bucket>> outdoorHistory(Range range);
  Future<List<(DateTime, DateTime)>> heatingRuns(String roomId, Range range);
}

/// Temperature in Polish notation for 10-foot screens, e.g. `21,5 °C`; `—` when missing.
String tempPl(double? v, {int decimals = 1}) {
  if (v == null) return '—';
  return '${v.toStringAsFixed(decimals).replaceAll('.', I18n.decimal)} °C';
}

/// „obieg A2” for a labelled heating loop, „grzejnik” for a plain thermostat.
String loopName(String? heatingLabel) =>
    heatingLabel == null ? tr('grzejnik') : tr('obieg {heatingLabel}', {'heatingLabel': heatingLabel});

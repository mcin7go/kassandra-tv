import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:kassandra_android_tv/shared/shared.dart';

/// Water meter entities of the active household ([Home.config] `water`). Missing ones map to
/// an id that never exists in HA, so the screen shows „—”. Irrigation is out of scope.
abstract final class WaterIds {
  static WaterSetup? get _w => Home.config.water;
  static String _or(String? id, String key) => id ?? 'sensor.kassandra_missing_water_$key';
  static String get meter => _or(_w?.meter, 'meter'); // m³, total_increasing
  static String get today => _or(_w?.today, 'today'); // L
  static String get month => _or(_w?.month, 'month'); // L
  static String get flow => _or(_w?.flow, 'flow'); // L/h
  static String get running => _or(_w?.running, 'running');
  static String get alarms => _or(_w?.alarms, 'alarms');
  static String get battery => _or(_w?.battery, 'battery'); // years
  static String get rssi => _or(_w?.rssi, 'rssi');
  static String get leakLaundry => _or(_w?.leak, 'leak');
}

/// One bar: litres used in [start, start + length).
class WaterBucket {
  final DateTime start;
  final double litres;
  const WaterBucket(this.start, this.litres);
}

/// Meter reading (m³) at a time.
typedef MeterSample = (DateTime at, double m3);

/// Litres used per interval from cumulative meter samples. Reading at a boundary = last
/// sample at or before it (first sample after, if none earlier). Negative steps (meter
/// swap / glitch) count as 0. The last interval ends at [now].
List<WaterBucket> usageBuckets(List<MeterSample> samples, List<DateTime> starts, DateTime now) {
  if (samples.isEmpty || starts.isEmpty) return [for (final s in starts) WaterBucket(s, 0)];
  final sorted = [...samples]..sort((a, b) => a.$1.compareTo(b.$1));
  double at(DateTime t) {
    double? v;
    for (final s in sorted) {
      if (s.$1.isAfter(t)) break;
      v = s.$2;
    }
    return v ?? sorted.first.$2;
  }

  return [
    for (var i = 0; i < starts.length; i++)
      () {
        final end = i + 1 < starts.length ? starts[i + 1] : now;
        final used = (at(end) - at(starts[i])) * 1000;
        return WaterBucket(starts[i], used < 0 ? 0 : used);
      }(),
  ];
}

/// Drops intervals that start before the first meter sample (no data / partial day).
List<DateTime> coveredStarts(List<DateTime> starts, List<MeterSample> samples) {
  if (samples.isEmpty) return const [];
  final first = samples.map((s) => s.$1).reduce((a, b) => a.isBefore(b) ? a : b);
  return [
    for (final s in starts)
      if (!s.isBefore(first)) s,
  ];
}

/// Local midnights of the last [days] days, oldest first (today included).
List<DateTime> dayStarts(DateTime now, int days) => [
  for (var d = days - 1; d >= 0; d--) DateTime(now.year, now.month, now.day - d),
];

/// Full hours from today's midnight up to the current hour.
List<DateTime> hourStarts(DateTime now) => [
  for (var h = 0; h <= now.hour; h++) DateTime(now.year, now.month, now.day, h),
];

/// Loads the meter history from HA recorder (`/api/history/period`).
class WaterHistory {
  final HaConfig config;
  final http.Client Function() clientFactory;
  final DateTime Function() clock;
  List<MeterSample> samples = [];
  String? error;
  bool loading = false;

  WaterHistory(this.config, {http.Client Function()? clientFactory, DateTime Function()? clock})
    : clientFactory = clientFactory ?? http.Client.new,
      clock = clock ?? DateTime.now;

  static const days = 14;

  Uri historyUri() {
    final base = Uri.parse(config.url);
    final now = clock();
    final start = DateTime(now.year, now.month, now.day - days).toUtc();
    final stamp = start.toIso8601String().replaceFirst(RegExp(r'\.\d+'), '');
    final prefix = base.path.endsWith('/') ? base.path.substring(0, base.path.length - 1) : base.path;
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: '$prefix/api/history/period/$stamp',
      // Without end_time HA returns only one day after the start.
      queryParameters: {
        'filter_entity_id': WaterIds.meter,
        'end_time': now.toUtc().toIso8601String().replaceFirst(RegExp(r'\.\d+'), ''),
        'minimal_response': '',
        'no_attributes': '',
      },
    );
  }

  /// Parses HA history JSON (list of series of `{state, last_changed}`).
  static List<MeterSample> parse(Object? raw) {
    final out = <MeterSample>[];
    if (raw is! List) return out;
    for (final series in raw) {
      if (series is! List) continue;
      for (final p in series) {
        if (p is! Map) continue;
        final v = double.tryParse('${p['state']}');
        final t = DateTime.tryParse('${p['last_changed'] ?? p['last_updated'] ?? ''}');
        if (v != null && t != null) out.add((t.toLocal(), v));
      }
    }
    return out;
  }

  Future<void> refresh() async {
    final err = config.error;
    if (err != null) {
      error = err;
      return;
    }
    loading = true;
    error = null;
    final client = clientFactory();
    try {
      final r = await client
          .get(historyUri(), headers: {'Authorization': 'Bearer ${config.token}'})
          .timeout(const Duration(seconds: 25));
      if (r.statusCode == 401 || r.statusCode == 403) throw HaFailure(tr('Brak autoryzacji HA.'));
      if (r.statusCode < 200 || r.statusCode >= 300) throw HaFailure('HA HTTP ${r.statusCode}.');
      samples = parse(jsonDecode(utf8.decode(r.bodyBytes)));
      if (samples.isEmpty) error = tr('Brak historii wodomierza');
    } on HaFailure catch (e) {
      error = e.message;
    } catch (_) {
      error = tr('Historia wodomierza niedostępna');
    } finally {
      loading = false;
      client.close();
    }
  }
}

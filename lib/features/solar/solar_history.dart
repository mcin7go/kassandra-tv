import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:kassandra_android_tv/shared/shared.dart';

import 'solar_ids.dart';

/// Last non-unavailable sample from HA recorder (Modbus drops after dark).
class SolarSample {
  final String state;
  final DateTime? at;
  const SolarSample(this.state, this.at);

  double? get number => double.tryParse(state);
}

/// One power sample for the day chart (watts).
class SolarPoint {
  final DateTime at;
  final double watts;
  const SolarPoint(this.at, this.watts);
}

/// Loads recent last-good values and today's power series for [SolarIds.watched].
///
/// Builds the URI manually: [HaConfig.endpoint] / [joinEndpoint] only sets
/// `path`, so a `?query` in the string is wrong — and ISO timestamps with `:`
/// must not be re-encoded by `Uri.replace(path:)`.
class SolarHistory {
  final HaConfig config;
  final http.Client Function() clientFactory;
  Map<String, SolarSample> last = {};
  Map<String, List<SolarPoint>> series = {};
  String? error;
  bool loading = false;
  DateTime? fetchedAt;

  SolarHistory(this.config, {http.Client Function()? clientFactory}) : clientFactory = clientFactory ?? http.Client.new;

  static Set<String> get chartIds => {SolarIds.powerAc, SolarIds.gridPower, SolarIds.battPower};

  /// Energy counters that reset / rise — prefer the highest recent sample so a
  /// midnight reset or a truncated history window does not show 0,03 kWh.
  static Set<String> get _preferMax => {
    SolarIds.daily,
    SolarIds.monthly,
    SolarIds.yearly,
    SolarIds.total,
    SolarIds.meterUse,
    SolarIds.meterExport,
    SolarIds.battChargeDay,
    SolarIds.battDischargeDay,
  };

  Uri historyUri([DateTime? now]) {
    final base = Uri.parse(config.url);
    final start = (now ?? DateTime.now()).toUtc().subtract(const Duration(hours: 36));
    // HA accepts ISO-8601 in the path; keep `:` unencoded (same as HA frontend).
    final stamp = start.toIso8601String().replaceFirstMapped(RegExp(r'\.\d+'), (m) => '');
    final prefix = base.path.endsWith('/') ? base.path.substring(0, base.path.length - 1) : base.path;
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: '$prefix/api/history/period/$stamp',
      queryParameters: {'filter_entity_id': SolarIds.watched.join(','), 'minimal_response': ''},
    );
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
      final uri = historyUri();
      final response = await client
          .get(uri, headers: {'Authorization': 'Bearer ${config.token}'})
          .timeout(const Duration(seconds: 25));
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw HaFailure(tr('Brak autoryzacji HA.'));
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HaFailure('HA HTTP ${response.statusCode}.');
      }
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      final next = <String, SolarSample>{};
      final nextSeries = <String, List<SolarPoint>>{};
      final today = DateTime.now();
      final dayStart = DateTime(today.year, today.month, today.day);
      if (raw is List) {
        for (final seriesRaw in raw) {
          if (seriesRaw is! List || seriesRaw.isEmpty) continue;
          String? id;
          SolarSample? chosen;
          SolarSample? todayMax;
          final points = <SolarPoint>[];
          for (final point in seriesRaw) {
            if (point is! Map) continue;
            id ??= point['entity_id'] as String?;
            final state = '${point['state'] ?? ''}';
            if (state == 'unavailable' || state == 'unknown' || state.isEmpty) continue;
            final at = DateTime.tryParse('${point['last_changed'] ?? point['last_updated'] ?? ''}');
            final sample = SolarSample(state, at?.toLocal());
            if (id == SolarIds.daily && sample.at != null && !sample.at!.isBefore(dayStart)) {
              final n = sample.number;
              final t = todayMax?.number;
              if (n != null && (t == null || n >= t)) todayMax = sample;
            }
            if (id != null && chartIds.contains(id) && sample.at != null && !sample.at!.isBefore(dayStart)) {
              final n = sample.number;
              if (n != null) points.add(SolarPoint(sample.at!, n));
            }
            if (chosen == null) {
              chosen = sample;
              continue;
            }
            if (id != null && _preferMax.contains(id)) {
              final a = chosen.number;
              final b = sample.number;
              if (a != null && b != null) {
                if (b >= a) chosen = sample;
                continue;
              }
            }
            chosen = sample; // last non-unavailable for power / status
          }
          if (id == SolarIds.daily && todayMax != null) {
            next[id!] = todayMax;
          } else if (id != null && chosen != null) {
            next[id] = chosen;
          }
          if (id != null && points.isNotEmpty) nextSeries[id] = points;
        }
      }
      last = next;
      series = nextSeries;
      fetchedAt = DateTime.now();
      if (next.isEmpty) error = tr('Brak próbek w historii PV');
    } on HaFailure catch (e) {
      error = e.message;
    } catch (_) {
      error = tr('Historia PV niedostępna');
    } finally {
      loading = false;
      client.close();
    }
  }
}

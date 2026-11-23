import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/ha_config.dart';
import '../config/home_config.dart';
import '../core/ha/ha_reader.dart';
import 'models.dart';
import 'rooms_config.dart';

/// Dom / Ogrzewanie from live Home Assistant entities (rooms of [Home.config]).
class HaHomeSource implements DashboardSource {
  final HaReader ha;
  final HaConfig config;
  final DateTime Function() clock;
  final http.Client Function() clientFactory;
  final List<RoomHaMap>? _rooms;

  /// Rooms to show: fixed for tests, else the active household (changes after discovery).
  List<RoomHaMap> get rooms => _rooms ?? kHaRooms;

  HaHomeSource(
    this.ha, {
    HaConfig? config,
    DateTime Function()? clock,
    http.Client Function()? clientFactory,
    this._rooms,
  }) : config = config ?? ha.config,
       clock = clock ?? DateTime.now,
       clientFactory = clientFactory ?? http.Client.new;

  static const _fresh = Duration(hours: 2);
  static const _stale = Duration(days: 2);

  /// Min / max of the last 24 h per room, refreshed in the background every [minMaxEvery]
  /// (one history request per room; the next snapshot shows the result).
  static const minMaxEvery = Duration(minutes: 10);
  final _minMax = <String, (double, double)>{};
  final _minMaxAt = <String, DateTime>{};

  (double, double)? _minMaxFor(RoomHaMap room) {
    final at = _minMaxAt[room.id];
    if (at == null || clock().difference(at) >= minMaxEvery) {
      _minMaxAt[room.id] = clock();
      history(room.id, Range.day).then((b) {
        if (b.isEmpty) return;
        final lo = b.map((x) => x.min).reduce((a, c) => a < c ? a : c);
        final hi = b.map((x) => x.max).reduce((a, c) => a > c ? a : c);
        _minMax[room.id] = (lo, hi);
      });
    }
    return _minMax[room.id];
  }

  HaEntity? _e(String? id) => id == null ? null : ha.entities[id];

  Reading _sensor(String? id) {
    final ent = _e(id);
    if (ent == null) return const Reading(null, Quality.unknown, null);
    if (!ent.available) return Reading(null, Quality.invalid, ent.updated?.toLocal());
    final v = double.tryParse(ent.state);
    if (v == null) return Reading(null, Quality.invalid, ent.updated?.toLocal());
    final at = ent.updated?.toLocal();
    final age = at == null ? null : clock().difference(at);
    final q = age == null
        ? Quality.fresh
        : age <= _fresh
        ? Quality.fresh
        : age <= _stale
        ? Quality.stale
        : Quality.stale;
    return Reading(v, q, at);
  }

  LoopState _heating(RoomHaMap room) {
    final climate = _e(room.climate);
    if (climate == null || !climate.available) return LoopState.unknown;
    final action = '${climate.attributes['hvac_action'] ?? ''}'.toLowerCase();
    if (action == 'heating' || action == 'heat') return LoopState.on;
    if (climate.state == 'off' || action == 'idle' || action == 'off') return LoopState.off;
    if (climate.state == 'heat') {
      // Some integrations omit hvac_action; treat heat mode as on when current < target.
      final cur = (climate.attributes['current_temperature'] as num?)?.toDouble();
      final tgt = (climate.attributes['temperature'] as num?)?.toDouble();
      if (cur != null && tgt != null) return cur + 0.15 < tgt ? LoopState.on : LoopState.off;
      return LoopState.on;
    }
    return LoopState.unknown;
  }

  Trend? _trend(Reading temp) {
    // No short history in the snapshot path; charts use [history].
    if (!temp.usable) return null;
    return Trend.steady;
  }

  Reading _outdoor() {
    for (final id in HouseHaIds.outdoorAll) {
      final r = _sensor(id);
      if (r.usable) return r;
    }
    final weather = _e(HouseHaIds.weather);
    if (weather != null && weather.available) {
      final t = (weather.attributes['temperature'] as num?)?.toDouble();
      if (t != null) return Reading(t, Quality.fresh, weather.updated?.toLocal());
    }
    return const Reading(null, Quality.unknown, null);
  }

  @override
  Future<HomeSnapshot> home() async {
    final now = clock();
    // Wait briefly if HA is still connecting — Dom would otherwise flash empty.
    if (!ha.fresh && ha.entities.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final floors = [for (final f in kHaFloors) Floor(f.id, f.name)];
    final built = <RoomSummary>[];
    for (final r in rooms) {
      final temp = _sensor(r.temperature);
      // Prefer dedicated sensor; fall back to climate current_temperature.
      final climate = _e(r.climate);
      final climateTemp = (climate?.attributes['current_temperature'] as num?)?.toDouble();
      final temperature = temp.usable
          ? temp
          : (climateTemp != null && climate != null && climate.available)
          ? Reading(climateTemp, Quality.fresh, climate.updated?.toLocal())
          : temp;
      built.add(
        RoomSummary(
          roomId: r.id,
          name: r.name,
          floorId: r.floorId,
          icon: r.icon,
          temperature: temperature,
          humidity: _sensor(r.humidity),
          trend: _trend(temperature),
          heatingLabel: r.heatingLabel,
          heating: _heating(r),
          min24: _minMaxFor(r)?.$1,
          max24: _minMaxFor(r)?.$2,
        ),
      );
    }
    return HomeSnapshot(
      evaluatedAt: now,
      demo: false,
      floors: floors,
      rooms: built,
      house: HouseSummary(
        outdoor: _outdoor(),
        outdoorAvg: _sensor(Home.config.house.outdoorAverage),
        hotWaterStorage: _sensor(HouseHaIds.hotWater),
        boilerFlow: _sensor(HouseHaIds.boilerFlow),
        boilerReturn: _sensor(HouseHaIds.boilerReturn),
        circuitFlow: _sensor(HouseHaIds.circuitFlow),
        circuitFlowDesired: _sensor(HouseHaIds.circuitDesired),
      ),
    );
  }

  @override
  Future<List<Bucket>> history(String roomId, Range range) async {
    RoomHaMap? room;
    for (final r in rooms) {
      if (r.id == roomId) {
        room = r;
        break;
      }
    }
    if (room == null) return const [];
    final id = room.temperature ?? room.climate;
    if (id == null) return const [];
    return _historyBuckets(id, range, attribute: room.temperature == null ? 'current_temperature' : null);
  }

  @override
  Future<List<Bucket>> outdoorHistory(Range range) async {
    final id = HouseHaIds.outdoor;
    return id == null ? const [] : _historyBuckets(id, range);
  }

  @override
  Future<List<(DateTime, DateTime)>> heatingRuns(String roomId, Range range) async {
    // No reliable relay timeline from climate alone; Ogrzewanie chart bands stay empty.
    return const [];
  }

  Future<List<Bucket>> _historyBuckets(String entityId, Range range, {String? attribute}) async {
    final err = config.error;
    if (err != null) return const [];
    final client = clientFactory();
    try {
      final now = clock().toUtc();
      final start = now.subtract(range.span);
      final stamp = start.toIso8601String().replaceFirstMapped(RegExp(r'\.\d+'), (m) => '');
      final base = Uri.parse(config.url);
      final prefix = base.path.endsWith('/') ? base.path.substring(0, base.path.length - 1) : base.path;
      final uri = Uri(
        scheme: base.scheme,
        host: base.host,
        port: base.hasPort ? base.port : null,
        path: '$prefix/api/history/period/$stamp',
        queryParameters: {
          'filter_entity_id': entityId,
          // A thermostat-only room charts `current_temperature`: needs the attributes.
          if (attribute == null) 'minimal_response': '',
        },
      );
      final response = await client
          .get(uri, headers: {'Authorization': 'Bearer ${config.token}'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) return const [];
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      if (raw is! List || raw.isEmpty || raw.first is! List) return const [];
      final points = <(DateTime, double)>[];
      for (final point in raw.first as List) {
        if (point is! Map) continue;
        final attrs = point['attributes'];
        final state = attribute == null ? '${point['state'] ?? ''}' : '${attrs is Map ? attrs[attribute] ?? '' : ''}';
        if (state == 'unavailable' || state == 'unknown') continue;
        final v = double.tryParse(state);
        final at = DateTime.tryParse('${point['last_changed'] ?? point['last_updated'] ?? ''}');
        if (v == null || at == null) continue;
        points.add((at.toLocal(), v));
      }
      if (points.isEmpty) return const [];
      final size = range.bucket;
      final buckets = <int, List<double>>{};
      for (final (t, v) in points) {
        final key = t.millisecondsSinceEpoch ~/ size.inMilliseconds;
        buckets.putIfAbsent(key, () => []).add(v);
      }
      final keys = buckets.keys.toList()..sort();
      return [
        for (final k in keys)
          () {
            final vals = buckets[k]!;
            return Bucket(
              DateTime.fromMillisecondsSinceEpoch(k * size.inMilliseconds),
              vals.reduce((a, b) => a < b ? a : b),
              vals.reduce((a, b) => a + b) / vals.length,
              vals.reduce((a, b) => a > b ? a : b),
            );
          }(),
      ];
    } catch (_) {
      return const [];
    } finally {
      client.close();
    }
  }
}

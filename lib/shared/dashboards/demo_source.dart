import 'dart:math';

import 'models.dart';

/// Sample data for a fictional house (the same rooms as the demo mode in `lib/demo`). Used by
/// widget tests and as the fallback when the app has no Home Assistant connection; the screens
/// mark it with a "Dane przykładowe" badge.
class DemoSource implements DashboardSource {
  final DateTime Function() clock;
  DemoSource({DateTime Function()? clock}) : clock = clock ?? DateTime.now;

  static const floors = [Floor('parter', 'Parter'), Floor('pietro', 'Piętro')];

  static const _day = 24 * 60;

  // name, floor, icon, temp, humidity, quality, ageMinutes, trend, loop label, loop, hours, base, amplitude
  static const _rooms = [
    ('Salon', 'parter', 'sofa', 22.7, 46.0, Quality.fresh, 3, Trend.steady, 'A1', LoopState.off, 5.5, 22.2, 0.7),
    ('Przedpokój', 'parter', 'door', 16.3, 52.0, Quality.fresh, 6, Trend.rising, 'A2', LoopState.on, 14.0, 16.8, 0.9),
    ('Łazienka', 'parter', 'bath', 21.7, 58.0, Quality.fresh, 9, Trend.falling, 'A3', LoopState.off, 3.2, 21.0, 0.8),
    ('Garaż', 'parter', 'car', 12.3, 61.0, Quality.fresh, 12, Trend.steady, 'A4', LoopState.off, 0.0, 12.0, 0.6),
    ('Sypialnia', 'pietro', 'bed', 20.3, 44.0, Quality.fresh, 4, Trend.falling, 'B1', LoopState.off, 4.1, 20.4, 0.9),
    ('Pokój Kuby', 'pietro', 'person', 21.8, 40.0, Quality.stale, 3 * _day, null, 'B2', LoopState.on, 24.0, 21.8, 0.0),
    ('Pokój Oli', 'pietro', 'person', 21.4, 45.0, Quality.fresh, 2, Trend.rising, 'B3', LoopState.on, 9.5, 21.6, 0.6),
    ('Kuchnia', 'parter', 'sofa', 22.1, 50.0, Quality.stale, 2 * _day, null, 'A5', LoopState.off, 0.0, 22.1, 0.0),
    ('Gabinet', 'pietro', 'desk', 21.2, 42.0, Quality.fresh, 7, Trend.rising, 'B4', LoopState.off, 6.0, 20.9, 1.2),
  ];

  @override
  Future<HomeSnapshot> home() async {
    final now = clock();
    Reading r(double v, [Quality q = Quality.fresh, int ageMin = 2]) =>
        Reading(v, q, now.subtract(Duration(minutes: ageMin)));
    return HomeSnapshot(
      evaluatedAt: now,
      demo: true,
      floors: floors,
      rooms: [
        for (var i = 0; i < _rooms.length; i++)
          () {
            final x = _rooms[i];
            final fresh = x.$6 == Quality.fresh;
            return RoomSummary(
              roomId: 'demo-$i',
              name: x.$1,
              floorId: x.$2,
              icon: x.$3,
              temperature: r(x.$4, x.$6, x.$7),
              humidity: r(x.$5, x.$6, x.$7),
              trend: x.$8,
              min24: fresh ? x.$12 - x.$13 : null,
              max24: fresh ? x.$12 + x.$13 : null,
              heatingLabel: x.$9,
              heating: x.$10,
              heatingHours24: x.$11,
            );
          }(),
      ],
      house: HouseSummary(
        outdoor: r(5.6),
        outdoorAvg: r(2.9, Quality.fresh, 30),
        hotWaterStorage: r(51.0),
        boilerFlow: r(39.2),
        boilerReturn: r(49.6),
        circuitFlow: r(39.0),
        circuitFlowDesired: r(33.1),
      ),
    );
  }

  int _index(String roomId) => int.parse(roomId.split('-').last);

  List<Bucket> _series(Range range, double base, double amplitude, int seed, {bool flat = false}) {
    final now = clock();
    final rnd = Random(seed);
    final count = range.span.inMinutes ~/ range.bucket.inMinutes;
    final start = now.subtract(range.span);
    return [
      for (var i = 0; i < count; i++)
        () {
          final t = start.add(range.bucket * i);
          final hour = t.hour + t.minute / 60;
          // Day/night cycle: warmest late afternoon, coolest before dawn.
          final daily = flat ? 0.0 : sin((hour - 9) / 24 * 2 * pi) * amplitude;
          final drift = flat ? 0.0 : sin(i / count * 2 * pi) * amplitude * 0.4;
          final avg = base + daily + drift + (flat ? 0 : (rnd.nextDouble() - 0.5) * 0.15);
          final spread = flat ? 0.0 : (range == Range.day ? 0.05 : 0.25 + rnd.nextDouble() * 0.2);
          return Bucket(t, avg - spread, avg, avg + spread);
        }(),
    ];
  }

  @override
  Future<List<Bucket>> history(String roomId, Range range) async {
    final x = _rooms[_index(roomId)];
    if (x.$6 != Quality.fresh) return const []; // dead sensor: nothing in range
    return _series(range, x.$12, x.$13, _index(roomId));
  }

  @override
  Future<List<Bucket>> outdoorHistory(Range range) async => _series(range, 3.5, 3.0, 99);

  @override
  Future<List<(DateTime, DateTime)>> heatingRuns(String roomId, Range range) async {
    final x = _rooms[_index(roomId)];
    final now = clock();
    final start = now.subtract(const Duration(hours: 24));
    if (x.$11 >= 24) return [(start, now)];
    if (x.$11 == 0) return const [];
    final rnd = Random(_index(roomId) + 7);
    final runs = <(DateTime, DateTime)>[];
    var t = start.add(Duration(minutes: rnd.nextInt(60)));
    var left = x.$11 * 60;
    while (left > 0 && t.isBefore(now)) {
      final len = min(left, 30 + rnd.nextInt(60)).toDouble();
      final end = t.add(Duration(minutes: len.round()));
      runs.add((t, end.isAfter(now) ? now : end));
      left -= len;
      t = end.add(Duration(minutes: 40 + rnd.nextInt(120)));
    }
    if (x.$10 == LoopState.on) runs.add((now.subtract(const Duration(minutes: 25)), now));
    return runs;
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

void main() {
  final fixed = DateTime.utc(2026, 11, 21, 17, 0);

  test('DemoSource home has floors, rooms, loops and warnings', () async {
    final snap = await DemoSource(clock: () => fixed).home();
    expect(snap.demo, isTrue);
    expect(snap.floors.length, 2);
    expect(snap.rooms.length, 9);
    expect(snap.loopsOn, greaterThan(0));
    expect(snap.warnings, isNotEmpty);
    final salon = snap.rooms.firstWhere((r) => r.name.startsWith('Salon'));
    expect(salon.temperature.quality, Quality.fresh);
    expect(salon.temperature.value, closeTo(22.7, 0.01));
  });

  test('DemoSource history covers the requested range', () async {
    final src = DemoSource(clock: () => fixed);
    final room = (await src.home()).rooms.firstWhere((r) => r.temperature.quality == Quality.fresh);
    final day = await src.history(room.roomId, Range.day);
    expect(day, isNotEmpty);
    expect(day.first.start.isBefore(fixed.subtract(const Duration(hours: 23))), isTrue);
  });

  test('DashboardController loads a snapshot from the demo source', () async {
    final c = DashboardController(DemoSource(clock: () => fixed), clock: () => fixed);
    expect(c.snapshot, isNull);
    await c.refresh();
    expect(c.snapshot?.rooms.length, 9);
    c.dispose();
  });

  test('Polish formatters', () {
    final now = DateTime.utc(2026, 11, 21, 18);
    expect(agoPl(now.subtract(const Duration(minutes: 5)), now), '5 min temu');
    expect(tempPl(21.46), '21,5 °C');
    expect(tempPl(null), '—');
  });
}

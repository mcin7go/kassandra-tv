import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

void main() {
  test('Dom feature can read DemoSource via shared', () async {
    final fixed = DateTime.utc(2026, 11, 21, 17, 0);
    final src = DemoSource(clock: () => fixed);
    final snap = await src.home();
    expect(snap.demo, isTrue);
    expect(snap.floors.length, 2);
    expect(snap.rooms.length, 9);
    expect(snap.loopsOn, greaterThan(0));
    expect(snap.warnings, isNotEmpty);
    final salon = snap.rooms.firstWhere((r) => r.name.startsWith('Salon'));
    expect(salon.temperature.quality, Quality.fresh);
    expect(salon.temperature.value, closeTo(22.7, 0.01));
  });

  test('agoPl null matches phone/shared wording', () {
    final now = DateTime.utc(2026, 11, 21, 18);
    expect(agoPl(null, now), 'brak danych');
    expect(agoPl(now.subtract(const Duration(minutes: 5)), now), '5 min temu');
  });
}

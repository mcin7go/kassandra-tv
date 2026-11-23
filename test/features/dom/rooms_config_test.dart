import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

void main() {
  test('HA room map covers Kuba and upstairs bathroom with live sensors', () {
    final ids = {for (final r in kHaRooms) r.id};
    expect(ids, containsAll(['kuba', 'lazienka_gora', 'salon', 'biuro']));
    final kuba = kHaRooms.firstWhere((r) => r.id == 'kuba');
    expect(kuba.temperature, 'sensor.0x1000000000002222_temperature');
    expect(kuba.climate, 'climate.kubatermo');
    final bath = kHaRooms.firstWhere((r) => r.id == 'lazienka_gora');
    expect(bath.temperature, 'sensor.0x1000000000003333_temperature');
    expect(bath.climate, 'climate.lazienka_gora_termostat');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/features/dom/controls_config.dart';

void main() {
  test('TV controls include Kredens, table lights and salon scenes', () {
    expect(kTvSwitches.map((e) => e.label), contains('Kredens'));
    expect(kTvSwitches.any((e) => e.label.contains('Stół')), isTrue);
    expect(kTvScenes.length, greaterThanOrEqualTo(6));
    expect(kTvLights.any((e) => e.entityId.startsWith('light.')), isTrue);
  });
}

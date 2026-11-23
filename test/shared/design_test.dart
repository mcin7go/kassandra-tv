import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

void main() {
  test('TV theme uses the preview palette and readable type scale', () {
    final tv = kassandraTvTheme();
    expect(tv.brightness, Brightness.dark);
    expect(tv.extension<KColors>(), same(KColors.tv));
    expect(tv.scaffoldBackgroundColor, const Color(0xFF000000));
    final t = tv.textTheme;
    expect(t.displayLarge!.fontSize, 112); // hero temperature
    expect(t.displayMedium!.fontSize, 44); // KPI
    for (final s in [t.bodySmall, t.labelLarge, t.labelMedium, t.labelSmall]) {
      expect(s!.fontSize, greaterThanOrEqualTo(kTvMinFontSize));
    }
    expect(t.bodyLarge!.fontFamily, 'Inter');
  });
}

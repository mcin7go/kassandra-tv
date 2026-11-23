import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kassandra_android_tv/main.dart';

void main() {
  testWidgets('Dom tab shows rooms and KPI strip on TV canvas', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KassandraTvApp());
    await tester.pumpAndSettle();

    expect(find.text('Dom'), findsWidgets);
    expect(find.text('POKOJE'), findsOneWidget);
    expect(find.textContaining('Salon'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

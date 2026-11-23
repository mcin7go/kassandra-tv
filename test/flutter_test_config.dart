import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'support/test_home.dart';

/// Loads the bundled Inter font for every test so layout (and overflow checks) match the
/// real 10-foot UI instead of the square Ahem test font, and makes the fictional test
/// household the active configuration.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final loader = FontLoader('Inter');
  for (final w in ['Light', 'Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/Inter-$w.ttf');
    if (file.existsSync()) {
      loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await loader.load();
  useTestHome();
  await testMain();
}

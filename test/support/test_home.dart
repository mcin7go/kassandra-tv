import 'dart:convert';
import 'dart:io';

import 'package:kassandra_android_tv/shared/shared.dart';

/// Fictional test household (test/support/test_home.json): rooms, controls, cameras, water,
/// solar and a FordPass car, like a real `assets/config/home.json`.
final HomeConfig testHome = HomeConfig.fromJson(
  jsonDecode(File('test/support/test_home.json').readAsStringSync()) as Map<String, dynamic>,
);

/// Makes [testHome] the active household (call from `main()` / `setUp`).
void useTestHome() => Home.config = testHome;

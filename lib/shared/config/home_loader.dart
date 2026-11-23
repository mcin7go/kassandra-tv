import 'dart:convert';

import 'package:flutter/services.dart';

import '../core/ha/ha_reader.dart';
import '../i18n/i18n.dart';
import 'home_config.dart';

/// Local household file bundled at build time (git-ignored). See `docs/home.example.json`.
const kHomeConfigAsset = 'assets/config/home.json';

/// The bundled household file, or null when there is none (then everything is discovered).
/// A broken file is reported through [onError] and ignored, so the TV still starts.
Future<HomeConfig?> loadHomeFile({AssetBundle? bundle, void Function(Object error)? onError}) async {
  final String raw;
  try {
    raw = await (bundle ?? rootBundle).loadString(kHomeConfigAsset);
  } catch (_) {
    return null; // no file: normal for a fresh install
  }
  try {
    final j = jsonDecode(raw);
    if (j is! Map) throw const FormatException('home.json: expected a JSON object');
    return HomeConfig.fromJson(Map<String, dynamic>.from(j));
  } catch (e) {
    onError?.call(e);
    return null;
  }
}

/// App tabs that depend on what the household has.
enum HomeModule { dom, controls, cameras, weather, heating, water, ford, solar, boiler }

/// Modules with data in HA. Dom is always there.
Set<HomeModule> availableModules(HomeConfig c, Map<String, HaEntity> entities) {
  bool has(String? id) => id != null && entities.containsKey(id);
  bool anyPrefix(String p) => entities.keys.any((k) => k.startsWith(p));
  return {
    HomeModule.dom,
    if (c.sceneList.isNotEmpty || c.switchList.isNotEmpty || c.lightList.isNotEmpty || anyPrefix('scene.'))
      HomeModule.controls,
    if (anyPrefix('camera.')) HomeModule.cameras,
    if (anyPrefix('weather.') || c.house.outdoor.any(has)) HomeModule.weather,
    if (c.roomList.isNotEmpty) HomeModule.heating,
    if (has(c.water?.meter)) HomeModule.water,
    if (c.ford != null && anyPrefix('sensor.fordpass_${c.ford!.vin}_')) HomeModule.ford,
    if (has(c.solar?.ids['powerAc'])) HomeModule.solar,
    if (anyPrefix('sensor.ebusd_')) HomeModule.boiler,
  };
}

/// Modules the household file promises, before HA has answered (no flicker of empty tabs).
Set<HomeModule> fileModules(HomeConfig file) => {
  HomeModule.dom,
  if (file.sceneList.isNotEmpty || file.lightList.isNotEmpty || file.switchList.isNotEmpty) HomeModule.controls,
  if (file.cameras.isNotEmpty) HomeModule.cameras,
  if (file.house.weather != null || file.house.outdoor.isNotEmpty) HomeModule.weather,
  if (file.roomList.isNotEmpty) HomeModule.heating,
  if (file.water != null) HomeModule.water,
  if (file.ford != null) HomeModule.ford,
  if (file.solar != null) HomeModule.solar,
  if (file.house.boilerFlow != null) HomeModule.boiler,
};

/// Tab label shown in the app.
String moduleLabel(HomeModule m) => tr(_moduleLabelPl(m));

String _moduleLabelPl(HomeModule m) => switch (m) {
  HomeModule.dom => 'Dom',
  HomeModule.controls => 'Sterowanie',
  HomeModule.cameras => 'Kamery',
  HomeModule.weather => 'Pogoda',
  HomeModule.heating => 'Ogrzewanie',
  HomeModule.water => 'Woda',
  HomeModule.ford => 'Ford',
  HomeModule.solar => 'PV',
  HomeModule.boiler => 'Vaillant',
};

/// Tabs in order: [wanted] (`tabs` in the household file: module names or labels, any case)
/// limited to [available], else the default order. Dom is always first when not listed.
List<HomeModule> tabOrder(Set<HomeModule> available, List<String>? wanted) {
  if (wanted == null) {
    return [
      for (final m in HomeModule.values)
        if (available.contains(m)) m,
    ];
  }
  final out = <HomeModule>[];
  for (final w in wanted) {
    final n = w.trim().toLowerCase();
    for (final m in HomeModule.values) {
      if ((m.name.toLowerCase() == n || moduleLabel(m).toLowerCase() == n || _moduleLabelPl(m).toLowerCase() == n) &&
          available.contains(m) &&
          !out.contains(m)) {
        out.add(m);
      }
    }
  }
  if (!out.contains(HomeModule.dom)) out.insert(0, HomeModule.dom);
  return out;
}

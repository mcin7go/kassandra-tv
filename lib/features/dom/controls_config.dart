import 'package:kassandra_android_tv/shared/config/home_config.dart';

export 'package:kassandra_android_tv/shared/config/home_config.dart' show ControlItem;

/// Sterowanie rows of the active household ([Home.config]): favourite scenes, switches, lights.
List<ControlItem> get kTvScenes => Home.config.sceneList;
List<ControlItem> get kTvSwitches => Home.config.switchList;
List<ControlItem> get kTvLights => Home.config.lightList;

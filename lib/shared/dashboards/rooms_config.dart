import '../config/home_config.dart';

export '../config/home_config.dart' show FloorRef, RoomHaMap;

/// Rooms of the active household ([Home.config]).
List<RoomHaMap> get kHaRooms => Home.config.roomList;

/// Floors of the active household (one „Dom” floor when HA has none).
List<FloorRef> get kHaFloors => Home.config.floorList;

/// House-level sensors (KPI strip + Ogrzewanie footer) of the active household.
abstract final class HouseHaIds {
  static HouseIds get _h => Home.config.house;
  static List<String> get outdoorAll => _h.outdoor;
  static String? get outdoor => _h.outdoor.firstOrNull;
  static String? get outdoorAlt => _h.outdoor.length > 1 ? _h.outdoor[1] : null;
  static String? get weather => _h.weather;
  static String? get hotWater => _h.hotWater;
  static String? get boilerFlow => _h.boilerFlow;
  static String? get boilerReturn => _h.boilerReturn;
  static String? get circuitFlow => _h.circuitFlow;
  static String? get circuitDesired => _h.circuitDesired;
}

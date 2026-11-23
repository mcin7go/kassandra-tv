import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:http/http.dart' as http;
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Friendlier names for cameras whose HA names come from the device firmware (`cameras.<id>.name`).
Map<String, String> get kCameraNames => {
  for (final e in Home.config.cameras.entries)
    if (e.value.name != null) e.key: e.value.name!,
};

/// Cameras that can turn (ONVIF PTZ through HA `onvif.ptz`, `cameras.<id>.ptz`). For a dual-lens
/// camera the value says which half of the frame moves (iCSee: the lower, wide lens).
Map<String, PtzLens> get kPtzCameras => {
  for (final e in Home.config.cameras.entries)
    if (e.value.ptz != null) e.key: e.value.ptz!,
};

/// Cameras whose pan is mirrored (ONVIF LEFT turns the picture right — mounting / firmware).
Set<String> get kPtzInvertPan => {
  for (final e in Home.config.cameras.entries)
    if (e.value.invertPan) e.key,
};

enum PtzMove { left, right, up, down }

/// A camera entity from HA plus its motion sensors (same device prefix).
class CameraInfo {
  final String id;
  final String name;
  final bool canStream;
  final List<String> motion;
  final PtzLens? ptz;
  const CameraInfo(this.id, this.name, {this.canStream = true, this.motion = const [], this.ptz});
}

/// All `camera.*` entities in HA (unavailable ones skipped), sorted by id.
/// Motion sensors: `binary_sensor.<prefix>_*motion*`, where prefix is the camera's first id word
/// (ONVIF: `camera.nvt_mainstream` → `binary_sensor.nvt_motion_alarm`).
List<CameraInfo> camerasIn(HaReader? ha) {
  if (ha == null) return const [];
  final cams = ha.entities.values.where((e) => e.id.startsWith('camera.') && e.state != 'unavailable').toList()
    ..sort((a, b) => a.id.compareTo(b.id));
  return [
    for (final c in cams)
      CameraInfo(
        c.id,
        kCameraNames[c.id] ?? cleanCameraName(c.name),
        // HA CameraEntityFeature.STREAM = 2.
        canStream: ((c.attributes['supported_features'] as num?)?.toInt() ?? 0) & 2 != 0,
        motion: motionSensorsFor(ha, c.id),
        ptz: kPtzCameras[c.id],
      ),
  ];
}

String cleanCameraName(String name) {
  final s = name.replaceAll(RegExp(r'\s*(main|sub)\s*stream$', caseSensitive: false), '').trim();
  return s.isEmpty ? name : s;
}

List<String> motionSensorsFor(HaReader ha, String cameraId) {
  final prefix = cameraId.substring('camera.'.length).split('_').first;
  return [
    for (final id in ha.entities.keys)
      if (id.startsWith('binary_sensor.${prefix}_') && id.contains('motion')) id,
  ]..sort();
}

/// Width × height from a JPEG header (SOFn marker), without decoding the image.
Size? jpegSize(Uint8List b) {
  if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) return null;
    final marker = b[i + 1];
    if (marker == 0xD8 || (marker >= 0xD0 && marker <= 0xD7) || marker == 0x01) {
      i += 2;
      continue;
    }
    final len = (b[i + 2] << 8) | b[i + 3];
    final sof = marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC;
    if (sof) {
      final h = (b[i + 5] << 8) | b[i + 6];
      final w = (b[i + 7] << 8) | b[i + 8];
      return Size(w.toDouble(), h.toDouble());
    }
    i += 2 + len;
  }
  return null;
}

/// Dual-lens cameras (iCSee) send both views stacked in one frame: two 16:9 halves.
bool isDualLens(Size? s) => s != null && s.height > 0 && s.width / s.height < 1.2;

typedef WsConnect = Future<StreamChannel<dynamic>> Function(Uri uri);

Future<StreamChannel<dynamic>> _connect(Uri uri) async {
  final c = WebSocketChannel.connect(uri);
  await c.ready.timeout(const Duration(seconds: 10));
  return c;
}

/// HA camera endpoints: JPEG snapshot (REST) and HLS live URL (WebSocket `camera/stream`).
class HaCameraApi {
  final HaConfig config;
  final http.Client Function() clientFactory;
  final WsConnect wsConnect;

  HaCameraApi(this.config, {http.Client Function()? clientFactory, WsConnect? wsConnect})
    : clientFactory = clientFactory ?? http.Client.new,
      wsConnect = wsConnect ?? _connect;

  Future<Uint8List> snapshot(String entityId) async {
    final err = config.error;
    if (err != null) throw HaFailure(err);
    final client = clientFactory();
    try {
      final r = await client
          .get(config.endpoint('/api/camera_proxy/$entityId'), headers: {'Authorization': 'Bearer ${config.token}'})
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 401 || r.statusCode == 403) throw HaFailure(tr('Brak autoryzacji HA.'));
      if (r.statusCode < 200 || r.statusCode >= 300) {
        throw HaFailure(tr('Kamera: HA HTTP {statusCode}.', {'statusCode': r.statusCode}));
      }
      return r.bodyBytes;
    } on HaFailure {
      rethrow;
    } on TimeoutException {
      throw HaFailure(tr('Kamera nie odpowiada.'));
    } catch (_) {
      throw HaFailure(tr('Błąd połączenia z HA.'));
    } finally {
      client.close();
    }
  }

  /// One short turn: ONVIF ContinuousMove for [duration] s (this camera has no RelativeMove).
  Future<void> ptz(String entityId, PtzMove move, {double speed = 0.5, double duration = 0.5}) async {
    final err = config.error;
    if (err != null) throw HaFailure(err);
    if (kPtzInvertPan.contains(entityId)) {
      move = switch (move) {
        PtzMove.left => PtzMove.right,
        PtzMove.right => PtzMove.left,
        _ => move,
      };
    }
    final client = clientFactory();
    try {
      final r = await client
          .post(
            config.endpoint('/api/services/onvif/ptz'),
            headers: {'Authorization': 'Bearer ${config.token}', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'entity_id': entityId,
              'move_mode': 'ContinuousMove',
              ...switch (move) {
                PtzMove.left => {'pan': 'LEFT'},
                PtzMove.right => {'pan': 'RIGHT'},
                PtzMove.up => {'tilt': 'UP'},
                PtzMove.down => {'tilt': 'DOWN'},
              },
              'speed': speed,
              'continuous_duration': duration,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (r.statusCode == 401 || r.statusCode == 403) throw HaFailure(tr('Brak autoryzacji HA.'));
      if (r.statusCode < 200 || r.statusCode >= 300) {
        throw HaFailure(tr('Obrót: HA HTTP {statusCode}.', {'statusCode': r.statusCode}));
      }
    } on HaFailure {
      rethrow;
    } catch (_) {
      throw HaFailure(tr('Obrót: brak połączenia z HA.'));
    } finally {
      client.close();
    }
  }

  /// Asks HA to start the stream and returns the HLS playlist URL (token is in the path,
  /// so the player needs no headers). HA keeps the stream alive while it is being fetched.
  Future<Uri> liveUrl(String entityId) async {
    final err = config.error;
    if (err != null) throw HaFailure(err);
    final ws = config.endpoint('/api/websocket');
    final channel = await wsConnect(ws.replace(scheme: ws.scheme == 'https' ? 'wss' : 'ws'));
    final incoming = StreamIterator(channel.stream);
    Future<Map<String, dynamic>> next() async {
      if (!await incoming.moveNext().timeout(const Duration(seconds: 20))) {
        throw HaFailure(tr('HA zamknęło połączenie.'));
      }
      final m = incoming.current;
      return jsonDecode(m is String ? m : utf8.decode(m as List<int>)) as Map<String, dynamic>;
    }

    try {
      var m = await next();
      if (m['type'] == 'auth_required') {
        channel.sink.add(jsonEncode({'type': 'auth', 'access_token': config.token}));
        m = await next();
      }
      if (m['type'] != 'auth_ok') throw HaFailure(tr('Brak autoryzacji HA.'));
      channel.sink.add(jsonEncode({'id': 1, 'type': 'camera/stream', 'entity_id': entityId}));
      do {
        m = await next();
      } while (m['id'] != 1);
      if (m['success'] != true) {
        final e = m['error'];
        throw HaFailure(tr('Kamera: {reason}', {'reason': e is Map ? e['message'] : tr('brak strumienia')}));
      }
      return config.endpoint((m['result'] as Map)['url'] as String);
    } on TimeoutException {
      throw HaFailure(tr('HA nie odpowiada.'));
    } finally {
      await incoming.cancel();
      await channel.sink.close();
    }
  }
}

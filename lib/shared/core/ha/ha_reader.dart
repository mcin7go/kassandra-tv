import 'dart:async';

import '../../i18n/i18n.dart';

import 'package:flutter/foundation.dart';

import '../../config/ha_config.dart';
import 'transport.dart';

class HaEntity {
  final String id, state;
  final Map<String, dynamic> attributes;
  final DateTime? updated;
  HaEntity(Map<String, dynamic> json)
    : id = json['entity_id'] as String,
      state = json['state'] as String,
      attributes = Map<String, dynamic>.from(json['attributes'] as Map? ?? {}),
      updated = DateTime.tryParse(json['last_updated'] as String? ?? '');
  String get name => attributes['friendly_name'] as String? ?? id;
  String get unit => attributes['unit_of_measurement'] as String? ?? '';
  bool get temperature => attributes['device_class'] == 'temperature';
  bool get available => !['unknown', 'unavailable'].contains(state);
}

class HaReader extends ChangeNotifier {
  final HaConfig config;
  final HaTransport transport;
  final Duration retryDelay;
  Map<String, HaEntity> entities = {};
  Map<String, String> entityDevices = {}, deviceNames = {};
  String status = tr('Rozłączony'), registryStatus = tr('Rejestr nieodczytany');
  bool fresh = false;

  /// HA rejected the token (revoked / expired): reconnecting will not help.
  bool authInvalid = false;
  int? lastEventDelayMs;
  int _generation = 0, _id = 0;
  bool _closed = false, _snapshot = false;
  final List<Map<String, dynamic>> _buffer = [];
  final Map<int, Completer<dynamic>> _pending = {};
  HaSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry, _handshake;
  HaReader(this.config, {HaTransport? transport, this.retryDelay = const Duration(seconds: 3)})
    : transport = transport ?? HttpHaTransport(config);
  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> start() async {
    final generation = ++_generation;
    _retry?.cancel();
    _handshake?.cancel();
    await _subscription?.cancel();
    await _socket?.close();
    _failPending();
    fresh = false;
    status = tr('Łączenie…');
    _snapshot = false;
    _buffer.clear();
    _notify();
    try {
      final socket = await transport.connect();
      if (_closed || generation != _generation) {
        await socket.close();
        return;
      }
      _socket = socket;
      _handshake = Timer(const Duration(seconds: 15), () => _lost(generation));
      _subscription = socket.messages.listen(
        (dynamic raw) {
          if (generation != _generation || _closed) return;
          try {
            _message(Map<String, dynamic>.from(raw as Map), generation);
          } catch (_) {
            _lost(generation);
          }
        },
        onError: (Object _) => _lost(generation),
        onDone: () => _lost(generation),
      );
    } catch (_) {
      _lost(generation);
    }
  }

  Future<dynamic> _command(String type, [Map<String, dynamic> extra = const {}]) {
    const allowed = ['subscribe_events', 'config/entity_registry/list', 'config/device_registry/list'];
    if (!allowed.contains(type)) {
      throw const HaFailure('Operacja niedozwolona.');
    }
    final id = ++_id;
    final completer = Completer<dynamic>();
    _pending[id] = completer;
    _socket!.send({'id': id, 'type': type, ...extra});
    return completer.future.timeout(const Duration(seconds: 10)).whenComplete(() => _pending.remove(id));
  }

  void _message(Map<String, dynamic> message, int generation) {
    switch (message['type']) {
      case 'auth_required':
        _socket!.send({'type': 'auth', 'access_token': config.token});
      case 'auth_invalid':
        _handshake?.cancel();
        ++_generation;
        fresh = false;
        status = tr('Błędny lub wygasły token.');
        authInvalid = true;
        _socket?.close();
        _notify();
      case 'auth_ok':
        _handshake?.cancel();
        authInvalid = false;
        unawaited(_initialize(generation));
      case 'result':
        final waiter = _pending[message['id']];
        if (waiter != null && !waiter.isCompleted) {
          if (message['success'] == true) {
            waiter.complete(message['result']);
          } else {
            waiter.completeError(const HaFailure('Odmowa operacji HA.'));
          }
        }
      case 'event':
        final event = message['event'] as Map;
        final data = Map<String, dynamic>.from(event['data'] as Map);
        if (!_snapshot) {
          _buffer.add(data);
          if (_buffer.length > 10000) _lost(generation);
        } else {
          _apply(data);
          _notify();
        }
    }
  }

  Future<void> _initialize(int generation) async {
    try {
      await _command('subscribe_events', {'event_type': 'state_changed'});
      final states = await transport.get('/api/states');
      if (_closed || generation != _generation) return;
      entities = {
        for (final raw in states as List) raw['entity_id'] as String: HaEntity(Map<String, dynamic>.from(raw as Map)),
      };
      for (final event in _buffer) {
        _apply(event);
      }
      _buffer.clear();
      _snapshot = true;
      fresh = true;
      status = tr('Połączono • na żywo');
      _notify();
      try {
        final results = await Future.wait([
          _command('config/entity_registry/list'),
          _command('config/device_registry/list'),
        ]);
        if (_closed || generation != _generation) return;
        entityDevices = {
          for (final e in results[0] as List)
            if (e['device_id'] != null) e['entity_id'] as String: e['device_id'] as String,
        };
        deviceNames = {
          for (final d in results[1] as List) d['id'] as String: (d['name_by_user'] ?? d['name'] ?? d['id']) as String,
        };
        registryStatus = tr('Rejestr urządzeń dostępny');
      } catch (_) {
        if (generation == _generation) {
          registryStatus = tr('Rejestr niedostępny — pokazuję encje');
        }
      }
      _notify();
    } catch (e) {
      if (generation != _generation || _closed) return;
      _lost(generation);
      if (e is HaFailure) {
        status = e.message;
        _notify();
      }
    }
  }

  void _apply(Map<String, dynamic> data) {
    final id = data['entity_id'] as String;
    if (data['new_state'] == null) {
      entities.remove(id);
      return;
    }
    final next = HaEntity(Map<String, dynamic>.from(data['new_state'] as Map));
    final previous = entities[id];
    if (previous?.updated != null && next.updated != null && next.updated!.isBefore(previous!.updated!)) {
      return;
    }
    entities[id] = next;
    if (next.updated != null) {
      lastEventDelayMs = DateTime.now().toUtc().difference(next.updated!).inMilliseconds;
    }
  }

  void _failPending() {
    for (final p in _pending.values) {
      if (!p.isCompleted) p.completeError(HaFailure(tr('Rozłączono.')));
    }
    _pending.clear();
  }

  void _lost(int generation) {
    if (_closed || generation != _generation) return;
    ++_generation;
    _handshake?.cancel();
    fresh = false;
    status = tr('Rozłączony • dane nieaktualne');
    _notify();
    _subscription?.cancel();
    _socket?.close();
    _failPending();
    _retry?.cancel();
    _retry = Timer(retryDelay, () {
      if (!_closed) start();
    });
  }

  @override
  void dispose() {
    _closed = true;
    ++_generation;
    _retry?.cancel();
    _handshake?.cancel();
    _subscription?.cancel();
    _socket?.close();
    _failPending();
    super.dispose();
  }
}

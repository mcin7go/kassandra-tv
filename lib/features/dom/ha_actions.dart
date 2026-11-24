import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:kassandra_android_tv/shared/shared.dart';

/// HA did not answer in time. HA keeps running the service, so the command may still
/// succeed (FordPass waits for the car through Ford's cloud, often 15–60 s).
class HaPending extends HaFailure {
  const HaPending(super.message);
}

/// TV-local HA service calls (shared HaTransport is GET-only on purpose).
class HaActions {
  /// Lights, switches, scenes: HA answers in well under a second.
  static const defaultTimeout = Duration(seconds: 15);

  /// Car commands go HA → Ford cloud → car and back; 16 s was measured for an unlock.
  static const vehicleTimeout = Duration(seconds: 90);

  final HaConfig config;
  final http.Client Function() clientFactory;
  HaActions(this.config, {http.Client Function()? clientFactory}) : clientFactory = clientFactory ?? http.Client.new;

  Future<void> activateScene(String entityId, {Duration timeout = defaultTimeout}) =>
      _post('scene', 'turn_on', entityId, timeout);

  Future<void> toggle(String entityId, {Duration timeout = defaultTimeout}) {
    final domain = entityId.split('.').first;
    return _post(domain, 'toggle', entityId, timeout);
  }

  Future<void> turnOn(String entityId, {Duration timeout = defaultTimeout}) =>
      _post(entityId.split('.').first, 'turn_on', entityId, timeout);

  Future<void> turnOff(String entityId, {Duration timeout = defaultTimeout}) =>
      _post(entityId.split('.').first, 'turn_off', entityId, timeout);

  /// `select.select_option` (FordPass: cabin temperature, seat heating).
  Future<void> selectOption(String entityId, String option, {Duration timeout = defaultTimeout}) =>
      _post('select', 'select_option', entityId, timeout, {'option': option});

  Future<void> lock(String entityId, {Duration timeout = vehicleTimeout}) => _post('lock', 'lock', entityId, timeout);

  Future<void> unlock(String entityId, {Duration timeout = vehicleTimeout}) =>
      _post('lock', 'unlock', entityId, timeout);

  Future<void> press(String entityId, {Duration timeout = defaultTimeout}) =>
      _post('button', 'press', entityId, timeout);

  /// Thermostat setpoint (°C).
  Future<void> setTemperature(String entityId, double temperature, {Duration timeout = defaultTimeout}) =>
      _post('climate', 'set_temperature', entityId, timeout, {'temperature': temperature});

  Future<void> _post(
    String domain,
    String service,
    String entityId,
    Duration timeout, [
    Map<String, Object> data = const {},
  ]) async {
    final err = config.error;
    if (err != null) throw HaFailure(err);
    final client = clientFactory();
    try {
      final response = await client
          .post(
            config.endpoint('/api/services/$domain/$service'),
            headers: {'Authorization': 'Bearer ${config.token}', 'Content-Type': 'application/json'},
            body: jsonEncode({'entity_id': entityId, ...data}),
          )
          .timeout(timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw HaFailure(tr('Brak autoryzacji HA.'));
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HaFailure('HA HTTP ${response.statusCode}.');
      }
    } on HaFailure {
      rethrow;
    } on TimeoutException {
      throw HaPending(
        tr('Wysłano — HA nie potwierdziło w {inSeconds} s. Sprawdź stan za chwilę.', {'inSeconds': timeout.inSeconds}),
      );
    } catch (_) {
      throw HaFailure(tr('Błąd połączenia z HA.'));
    } finally {
      client.close();
    }
  }
}

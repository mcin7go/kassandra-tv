import 'dart:convert';

import '../../i18n/i18n.dart';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../config/ha_config.dart';

class HaFailure implements Exception {
  final String message;
  const HaFailure(this.message);
  @override
  String toString() => message;
}

abstract class HaSocket {
  Stream<dynamic> get messages;
  void send(Map<String, dynamic> message);
  Future<void> close();
}

/// WebSocket over web_socket_channel: works on Android and in the browser.
class ChannelHaSocket implements HaSocket {
  final WebSocketChannel channel;
  ChannelHaSocket(this.channel);
  @override
  Stream<dynamic> get messages => channel.stream.map((v) => jsonDecode(v as String));
  @override
  void send(Map<String, dynamic> message) => channel.sink.add(jsonEncode(message));
  @override
  Future<void> close() async {
    await channel.sink.close();
  }
}

abstract class HaTransport {
  Future<dynamic> get(String path);
  Future<HaSocket> connect();
  Future<dynamic> conversation(Map<String, dynamic> body);
}

/// HTTP via package:http (dart:io on Android, fetch in the browser).
class HttpHaTransport implements HaTransport {
  final HaConfig config;
  final http.Client Function() clientFactory;
  HttpHaTransport(this.config, {http.Client Function()? clientFactory})
    : clientFactory = clientFactory ?? http.Client.new;

  Future<dynamic> _request(String path, [Map<String, dynamic>? body]) async {
    final client = clientFactory();
    try {
      return await (() async {
        final request = http.Request(body == null ? 'GET' : 'POST', config.endpoint(path))
          // Never follow redirects with the bearer token (ignored by browsers).
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer ${config.token}';
        if (body != null) {
          request.headers['Content-Type'] = 'application/json';
          request.body = jsonEncode(body);
        }
        final response = await http.Response.fromStream(await client.send(request));
        if (response.statusCode == 402) {
          throw HaFailure(tr('Agent niedostępny: wyczerpane kredyty dostawcy (402).'));
        }
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw HaFailure(tr('Brak autoryzacji. Sprawdź token i uprawnienia.'));
        }
        if (body != null && [400, 404].contains(response.statusCode)) {
          throw HaFailure(tr('HA odrzucił agenta lub żądanie Assist. Wybierz Gemini albo sprawdź ID agenta.'));
        }
        if (response.statusCode != 200) {
          throw HaFailure(tr('HA zwrócił HTTP {statusCode}.', {'statusCode': response.statusCode}));
        }
        return jsonDecode(utf8.decode(response.bodyBytes));
      })().timeout(const Duration(seconds: 45));
    } on HaFailure {
      rethrow;
    } catch (_) {
      throw HaFailure(tr('Błąd połączenia lub timeout HA.'));
    } finally {
      client.close();
    }
  }

  @override
  Future<dynamic> get(String path) {
    if (!['/api/', '/api/states'].contains(path)) {
      throw const HaFailure('Operacja niedozwolona.');
    }
    return _request(path);
  }

  @override
  Future<dynamic> conversation(Map<String, dynamic> body) => _request('/api/conversation/process', body);

  @override
  Future<HaSocket> connect() async {
    final uri = config.endpoint('/api/websocket');
    final channel = WebSocketChannel.connect(uri.replace(scheme: uri.scheme == 'https' ? 'wss' : 'ws'));
    await channel.ready.timeout(const Duration(seconds: 10));
    return ChannelHaSocket(channel);
  }
}

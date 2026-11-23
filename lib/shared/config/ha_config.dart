import 'url_policy.dart';

class HaConfig {
  final String url;
  final String token;
  const HaConfig(this.url, this.token);
  const HaConfig.environment()
    : url = const String.fromEnvironment('HA_URL'),
      token = const String.fromEnvironment('HA_TOKEN');

  String? get error {
    final urlError = validateBaseUrl(url, 'HA_URL');
    if (urlError != null) return urlError;
    if (token.trim().isEmpty) return 'Uzupełnij HA_TOKEN w lokalnym .env.';
    return null;
  }

  Uri endpoint(String path) => joinEndpoint(url, path);
}

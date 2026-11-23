import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:kassandra_android_tv/shared/shared.dart';

/// Outdoor temperature sensors of the active household, most precise first (e.g. the
/// boiler's own outdoor sensor). Shown instead of the forecast's model temperature.
List<String> get kOutdoorSensors => Home.config.house.outdoor;

/// Averaged outdoor temperature (weather-compensated heating curve), if the boiler has one.
String? get kOutdoorAverage => Home.config.house.outdoorAverage;

/// First available outdoor sensor reading: (°C, entity id), or null.
(double, String)? outdoorTemp(HaReader? ha) {
  if (ha == null) return null;
  for (final id in kOutdoorSensors) {
    final e = ha.entities[id];
    final v = e == null || !e.available ? null : double.tryParse(e.state);
    if (v != null) return (v, id);
  }
  return null;
}

/// The configured weather entity, else the first `weather.*` entity in HA.
HaEntity? weatherEntity(HaReader? ha) {
  if (ha == null) return null;
  final configured = HouseHaIds.weather == null ? null : ha.entities[HouseHaIds.weather];
  if (configured != null) return configured;
  final w = ha.entities.values.where((e) => e.id.startsWith('weather.')).toList()..sort((a, b) => a.id.compareTo(b.id));
  return w.firstOrNull;
}

class Forecast {
  final DateTime at; // local
  final String condition;
  final double? temp, low, precipitation, precipitationChance, wind, gust, humidity;
  const Forecast(
    this.at,
    this.condition, {
    this.temp,
    this.low,
    this.precipitation,
    this.precipitationChance,
    this.wind,
    this.gust,
    this.humidity,
  });

  static Forecast? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = DateTime.tryParse('${j['datetime']}');
    if (t == null) return null;
    double? n(String k) => (j[k] as num?)?.toDouble();
    return Forecast(
      t.toLocal(),
      '${j['condition'] ?? ''}',
      temp: n('temperature'),
      low: n('templow'),
      precipitation: n('precipitation'),
      precipitationChance: n('precipitation_probability'),
      wind: n('wind_speed'),
      gust: n('wind_gust_speed'),
      humidity: n('humidity'),
    );
  }
}

/// Daily + hourly forecast via `weather.get_forecasts` (HA ≥ 2023.9; attributes no longer carry it).
class WeatherApi {
  final HaConfig config;
  final http.Client Function() clientFactory;
  WeatherApi(this.config, {http.Client Function()? clientFactory}) : clientFactory = clientFactory ?? http.Client.new;

  Uri forecastUri() =>
      config.endpoint('/api/services/weather/get_forecasts').replace(queryParameters: {'return_response': ''});

  Future<List<Forecast>> forecast(String entityId, String type) async {
    final err = config.error;
    if (err != null) throw HaFailure(err);
    final client = clientFactory();
    try {
      final r = await client
          .post(
            forecastUri(),
            headers: {'Authorization': 'Bearer ${config.token}', 'Content-Type': 'application/json'},
            body: jsonEncode({'entity_id': entityId, 'type': type}),
          )
          .timeout(Duration(seconds: 20));
      if (r.statusCode == 401 || r.statusCode == 403) throw HaFailure(tr('Brak autoryzacji HA.'));
      if (r.statusCode < 200 || r.statusCode >= 300) {
        throw HaFailure(tr('Prognoza: HA HTTP {statusCode}.', {'statusCode': r.statusCode}));
      }
      return parse(jsonDecode(utf8.decode(r.bodyBytes)), entityId);
    } on HaFailure {
      rethrow;
    } catch (_) {
      throw HaFailure(tr('Prognoza niedostępna.'));
    } finally {
      client.close();
    }
  }

  static List<Forecast> parse(Object? raw, String entityId) {
    if (raw is! Map) return [];
    final resp = raw['service_response'] ?? raw;
    final entity = resp is Map ? resp[entityId] : null;
    final list = entity is Map ? entity['forecast'] : null;
    if (list is! List) return [];
    return [for (final j in list) ?Forecast.fromJson(j)];
  }
}

const _conditionPl = {
  'clear-night': 'Bezchmurnie',
  'cloudy': 'Pochmurno',
  'exceptional': 'Groźne zjawiska',
  'fog': 'Mgła',
  'hail': 'Grad',
  'lightning': 'Burza',
  'lightning-rainy': 'Burza z deszczem',
  'partlycloudy': 'Częściowe zachmurzenie',
  'pouring': 'Ulewa',
  'rainy': 'Deszcz',
  'snowy': 'Śnieg',
  'snowy-rainy': 'Deszcz ze śniegiem',
  'sunny': 'Słonecznie',
  'windy': 'Wietrznie',
  'windy-variant': 'Wietrznie, pochmurno',
};

String conditionPl(String c) => _conditionPl[c] != null ? tr(_conditionPl[c]!) : (c.isEmpty ? '—' : c);

IconData conditionIcon(String c) => switch (c) {
  'sunny' => Icons.wb_sunny_outlined,
  'clear-night' => Icons.nightlight_outlined,
  'partlycloudy' => Icons.wb_cloudy_outlined,
  'cloudy' => Icons.cloud_outlined,
  'fog' => Icons.foggy,
  'rainy' => Icons.umbrella_outlined,
  'pouring' => Icons.umbrella,
  'lightning' || 'lightning-rainy' => Icons.thunderstorm_outlined,
  'snowy' => Icons.ac_unit,
  'snowy-rainy' => Icons.cloudy_snowing,
  'hail' => Icons.grain,
  'windy' || 'windy-variant' => Icons.air,
  _ => Icons.help_outline,
};

Color conditionColor(String c, KColors k) => switch (c) {
  'sunny' => k.warning,
  'rainy' || 'pouring' || 'snowy-rainy' || 'hail' => KTv.cool,
  'lightning' || 'lightning-rainy' || 'exceptional' => k.danger,
  'snowy' => const Color(0xFFBFE3FF),
  _ => k.secondaryLabel,
};

/// Wind direction (degrees, where it blows from) → Polish compass letters.
String windDirPl(num? deg) {
  if (deg == null) return '';
  const d = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
  return d[((deg % 360) / 45).round() % 8];
}

String dec(double v, [int digits = 1]) => v.toStringAsFixed(digits).replaceAll('.', I18n.decimal);

/// Short name of the forecast provider for a card corner („met.no”, else „prognoza”).
String forecastSource(HaEntity? weather) {
  final a = '${weather?.attributes['attribution'] ?? ''}'.toLowerCase();
  if (a.contains('met.no') || a.contains('norwegian')) return 'met.no';
  if (a.contains('openweather')) return 'OpenWeather';
  if (a.contains('accuweather')) return 'AccuWeather';
  if (a.contains('imgw')) return 'IMGW';
  return 'prognoza';
}

/// Where the outdoor reading comes from: the boiler's own sensor or any other.
String outdoorSource(String entityId) => entityId.contains('ebusd') ? tr('czujnik Vaillant') : tr('czujnik zewnętrzny');

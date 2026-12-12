import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'net.dart';

class HourWeather {
  HourWeather(this.time, this.tempF, this.rainChance, this.code);

  /// Local time at the court (fields read as wall-clock time there).
  final DateTime time;
  final double tempF;
  final int? rainChance;
  final int code;

  bool get isWet => (rainChance ?? 0) >= 50 || isRainCode(code);
}

class CourtWeather {
  CourtWeather({
    required this.nowTempF,
    required this.nowCode,
    required this.hours,
  });

  final double nowTempF;
  final int nowCode;

  /// Hours from now on, for the next ~24 hours.
  final List<HourWeather> hours;

  String get nowLabel => '${nowTempF.round()}° · ${describeCode(nowCode)}';

  /// First hour in the next 12 where rain is likely, or null if dry.
  HourWeather? get nextRain {
    for (final h in hours.take(12)) {
      if (h.isWet) return h;
    }
    return null;
  }
}

bool isRainCode(int c) =>
    (c >= 51 && c <= 67) || (c >= 80 && c <= 82) || c >= 95;

String describeCode(int c) {
  if (c == 0) return 'Clear';
  if (c <= 2) return 'Partly cloudy';
  if (c == 3) return 'Cloudy';
  if (c == 45 || c == 48) return 'Fog';
  if (c >= 51 && c <= 57) return 'Drizzle';
  if (c >= 61 && c <= 67) return 'Rain';
  if (c >= 71 && c <= 77) return 'Snow';
  if (c >= 80 && c <= 82) return 'Showers';
  if (c == 85 || c == 86) return 'Snow showers';
  if (c >= 95) return 'Storms';
  return 'Mixed';
}

String hourLabel(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// Real weather from Open-Meteo (free, no key). Data by Open-Meteo.com,
/// CC BY 4.0.
class WeatherService {
  WeatherService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, (DateTime, CourtWeather)> _cache = {};

  Future<CourtWeather> forecast(LatLng at) async {
    final key =
        '${at.latitude.toStringAsFixed(2)},${at.longitude.toStringAsFixed(2)}';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.$1).inMinutes < 30) {
      return hit.$2;
    }
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': at.latitude.toStringAsFixed(4),
      'longitude': at.longitude.toStringAsFixed(4),
      'current': 'temperature_2m,weather_code',
      'hourly': 'temperature_2m,precipitation_probability,weather_code',
      'temperature_unit': 'fahrenheit',
      'timezone': 'auto',
      'forecast_days': '2',
    });
    final res =
        await _client.get(uri, headers: Net.headers()).timeout(Net.timeout);
    if (res.statusCode != 200) {
      throw Exception('Weather unavailable (${res.statusCode})');
    }
    final w = parse(res.body, DateTime.now().toUtc());
    _cache[key] = (DateTime.now(), w);
    return w;
  }

  /// Parses an Open-Meteo answer. [nowUtc] is passed in for tests.
  static CourtWeather parse(String body, DateTime nowUtc) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    final offset = (j['utc_offset_seconds'] as num?)?.toInt() ?? 0;
    // Wall-clock time at the court, stored as a UTC DateTime so the hour
    // fields read as local time there.
    final nowThere = nowUtc.add(Duration(seconds: offset));
    final thisHour = DateTime.utc(
        nowThere.year, nowThere.month, nowThere.day, nowThere.hour);

    final current = j['current'] as Map<String, dynamic>? ?? const {};
    final hourly = j['hourly'] as Map<String, dynamic>? ?? const {};
    final times = (hourly['time'] as List?) ?? const [];
    final temps = (hourly['temperature_2m'] as List?) ?? const [];
    final rain = (hourly['precipitation_probability'] as List?) ?? const [];
    final codes = (hourly['weather_code'] as List?) ?? const [];

    final hours = <HourWeather>[];
    for (var i = 0; i < times.length; i++) {
      final t = DateTime.parse('${times[i]}Z');
      if (t.isBefore(thisHour)) continue;
      if (hours.length >= 24) break;
      hours.add(HourWeather(
        t,
        i < temps.length && temps[i] is num ? (temps[i] as num).toDouble() : 0.0,
        i < rain.length && rain[i] is num ? (rain[i] as num).toInt() : null,
        i < codes.length && codes[i] is num ? (codes[i] as num).toInt() : 0,
      ));
    }
    return CourtWeather(
      nowTempF: (current['temperature_2m'] as num?)?.toDouble() ??
          (hours.isNotEmpty ? hours.first.tempF : 0),
      nowCode: (current['weather_code'] as num?)?.toInt() ??
          (hours.isNotEmpty ? hours.first.code : 0),
      hours: hours,
    );
  }
}

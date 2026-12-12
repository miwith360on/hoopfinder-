import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/court.dart';
import 'net.dart';

/// Finds basketball courts (indoor and outdoor) in OpenStreetMap through
/// the free Overpass API.
///
/// To stay well inside the Overpass usage policy the app only asks for an
/// area when it isn't already cached, snaps areas to a 0.1° grid so small
/// pans reuse the same answer, keeps answers for a day (on disk too), and
/// refuses areas that are too large.
class OsmCourtService {
  OsmCourtService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _endpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];
  static const cacheTtl = Duration(hours: 24);

  /// Larger areas aren't requested; the player is asked to zoom in.
  static const maxSpanDegrees = 0.6;
  static const _grid = 0.1;
  static const _prefsKey = 'hf_osm_cache_v1';
  static const _maxDiskAreas = 12;

  final List<_CachedArea> _areas = [];
  bool _diskLoaded = false;

  static bool isTooLarge(LatLngBounds b) =>
      (b.north - b.south) > maxSpanDegrees ||
      _lngSpan(b) > maxSpanDegrees;

  static double _lngSpan(LatLngBounds b) {
    final span = b.east - b.west;
    return span < 0 ? span + 360 : span;
  }

  /// Courts inside [visible]. Throws [OsmException] on network trouble.
  Future<List<Court>> courtsIn(LatLngBounds visible) async {
    await _loadDisk();
    final now = DateTime.now();
    _areas.removeWhere((a) => now.difference(a.fetched) > cacheTtl);

    for (final a in _areas) {
      if (a.contains(visible)) return a.courtsWithin(visible);
    }

    final area = _snap(visible);
    final courts = await _fetch(area);
    final cached = _CachedArea(area, courts, now);
    _areas.add(cached);
    await _saveDisk();
    return cached.courtsWithin(visible);
  }

  /// Builds the Overpass QL query for one area. Public for tests.
  static String buildQuery(LatLngBounds b) {
    String f(double v) => v.toStringAsFixed(4);
    final bbox = '${f(b.south)},${f(b.west)},${f(b.north)},${f(b.east)}';
    const bball = '["sport"~"(^|;)basketball(;|\$)"]';
    return '[out:json][timeout:25];'
        '('
        'nwr["leisure"="pitch"]$bball($bbox);'
        'nwr["leisure"~"^(sports_centre|sports_hall)\$"]$bball($bbox);'
        'nwr["building"="sports_hall"]$bball($bbox);'
        ');'
        'out center tags;';
  }

  /// Parses an Overpass JSON answer. Public for tests.
  static List<Court> parse(String body) {
    final data = jsonDecode(body);
    if (data is! Map || data['elements'] is! List) return const [];
    final courts = <Court>[];
    final seen = <String>{};
    for (final e in data['elements'] as List) {
      if (e is! Map<String, dynamic>) continue;
      final court = Court.fromOverpassElement(e);
      if (court != null && seen.add(court.id)) courts.add(court);
    }
    return courts;
  }

  Future<List<Court>> _fetch(LatLngBounds area) async {
    final query = buildQuery(area);
    Object? lastError;
    for (final endpoint in _endpoints) {
      try {
        final res = await _client
            .post(
              Uri.parse(endpoint),
              headers: Net.headers(form: true),
              body: {'data': query},
            )
            .timeout(Net.timeout);
        if (res.statusCode == 200) return parse(res.body);
        // 429 = too many requests, 504 = server busy: try the next server.
        lastError = OsmException('Court server answered ${res.statusCode}');
      } catch (e) {
        lastError = e;
      }
    }
    throw OsmException('Couldn\'t load courts from OpenStreetMap ($lastError)');
  }

  static LatLngBounds _snap(LatLngBounds b) {
    double down(double v) => (v / _grid).floor() * _grid;
    double up(double v) => (v / _grid).ceil() * _grid;
    final south = math.max(-90.0, down(b.south));
    final north = math.min(90.0, up(b.north));
    final west = math.max(-180.0, down(b.west));
    final east = math.min(180.0, up(b.east));
    return LatLngBounds(LatLng(south, west), LatLng(north, east));
  }

  Future<void> _loadDisk() async {
    if (_diskLoaded) return;
    _diskLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString(_prefsKey);
      if (s == null) return;
      for (final item in jsonDecode(s) as List) {
        final a = _CachedArea.fromJson(item as Map<String, dynamic>);
        if (a != null) _areas.add(a);
      }
    } catch (_) {
      // A broken cache only costs one extra request.
    }
  }

  Future<void> _saveDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keep = _areas.length > _maxDiskAreas
          ? _areas.sublist(_areas.length - _maxDiskAreas)
          : _areas;
      await prefs.setString(
        _prefsKey,
        jsonEncode(keep.map((a) => a.toJson()).toList()),
      );
    } catch (_) {}
  }
}

class _CachedArea {
  _CachedArea(this.bounds, this.courts, this.fetched);

  final LatLngBounds bounds;
  final List<Court> courts;
  final DateTime fetched;

  bool contains(LatLngBounds v) =>
      v.south >= bounds.south &&
      v.north <= bounds.north &&
      v.west >= bounds.west &&
      v.east <= bounds.east;

  List<Court> courtsWithin(LatLngBounds v) => courts
      .where((c) =>
          c.location.latitude >= v.south &&
          c.location.latitude <= v.north &&
          c.location.longitude >= v.west &&
          c.location.longitude <= v.east)
      .toList();

  Map<String, dynamic> toJson() => {
        'b': [bounds.south, bounds.west, bounds.north, bounds.east],
        't': fetched.millisecondsSinceEpoch,
        'c': courts.map((c) => c.toCacheJson()).toList(),
      };

  static _CachedArea? fromJson(Map<String, dynamic> j) {
    final b = j['b'];
    if (b is! List || b.length != 4) return null;
    return _CachedArea(
      LatLngBounds(
        LatLng((b[0] as num).toDouble(), (b[1] as num).toDouble()),
        LatLng((b[2] as num).toDouble(), (b[3] as num).toDouble()),
      ),
      (j['c'] as List)
          .map((c) => Court.fromCacheJson(c as Map<String, dynamic>))
          .toList(),
      DateTime.fromMillisecondsSinceEpoch((j['t'] as num).toInt()),
    );
  }
}

class OsmException implements Exception {
  OsmException(this.message);
  final String message;
  @override
  String toString() => message;
}

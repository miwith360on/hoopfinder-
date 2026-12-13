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
  static const _prefsKey = 'hf_osm_cache_v2';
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
  ///
  /// Besides the courts it asks for parks and schools (to keep only public
  /// park courts and to name courts after their park), YMCAs and rec
  /// centers. `out bb` gives every way and relation its bounding box.
  static String buildQuery(LatLngBounds b) {
    String f(double v) => v.toStringAsFixed(4);
    final bbox = '${f(b.south)},${f(b.west)},${f(b.north)},${f(b.east)}';
    const bball = '["sport"~"(^|;)basketball(;|\$)"]';
    const gymName =
        '["name"~"YMCA|Y\\.M\\.C\\.A|Rec(reation)? Cent(er|re)",i]';
    return '[out:json][timeout:25];'
        '('
        'nwr["leisure"="pitch"]$bball($bbox);'
        'nwr["leisure"~"^(sports_centre|sports_hall)\$"]$bball($bbox);'
        'nwr["building"="sports_hall"]$bball($bbox);'
        'nwr["leisure"="sports_centre"]$gymName($bbox);'
        'nwr["amenity"="community_centre"]$gymName($bbox);'
        'nwr["leisure"~"^(park|recreation_ground)\$"]($bbox);'
        'nwr["amenity"~"^(school|college|university|kindergarten)\$"]($bbox);'
        ');'
        'out tags bb;';
  }

  static final _basketball = RegExp(r'(^|;)\s*basketball\s*(;|$)');
  static final _gymName = RegExp(
      r'YMCA|Y\.M\.C\.A|Rec(reation)? Cent(er|re)',
      caseSensitive: false);

  /// Courts tagged like this are closed to the public, so they're left out.
  static const _closedAccess = {'private', 'no'};

  /// Pieces of court closer than this are joined into one pin.
  static const joinMeters = 35.0;

  /// Parses an Overpass JSON answer. Public for tests.
  ///
  /// Only public courts are kept: outdoor courts inside a park, and indoor
  /// courts at gyms, rec centers and YMCAs. School, apartment and other
  /// private courts are left out.
  static List<Court> parse(String body) {
    final data = jsonDecode(body);
    if (data is! Map || data['elements'] is! List) return const [];
    final candidates = <Court>[];
    final places = <_Place>[];
    final seen = <String>{};
    for (final e in data['elements'] as List) {
      if (e is! Map<String, dynamic>) continue;
      final rawTags = e['tags'];
      final tags = rawTags is Map ? rawTags : const {};
      final sport = tags['sport']?.toString();
      final name = tags['name']?.toString() ?? '';
      final isGym = (tags['leisure'] == 'sports_centre' ||
              tags['amenity'] == 'community_centre') &&
          _gymName.hasMatch(name);
      if ((sport != null && _basketball.hasMatch(sport)) || isGym) {
        final court = Court.fromOverpassElement(e, forceIndoor: isGym);
        if (court == null || !seen.add(court.id)) continue;
        if (_closedAccess.contains(court.access)) continue;
        candidates.add(court);
      } else {
        final place = _Place.fromElement(e);
        if (place != null) places.add(place);
      }
    }
    final kept = <Court>[];
    for (final c in candidates) {
      final court = _publicCourt(c, places);
      if (court != null) kept.add(court);
    }
    return joinNearby(kept);
  }

  /// The court named after its park, or null when it isn't a public court.
  static Court? _publicCourt(Court c, List<_Place> places) {
    final around = places.where((p) => p.contains(c.location)).toList()
      ..sort((a, b) => a.area.compareTo(b.area));
    // The smallest place around a court is the one it belongs to, so a
    // court on school grounds next to a park still counts as a school's.
    if (around.isNotEmpty && around.first.isSchool) return null;

    if (c.isIndoor) return c;
    if (c.access == 'customers' || c.access == 'members') return null;

    final parks = around.where((p) => !p.isSchool).toList();
    if (parks.isEmpty) return null;
    if (c.hasRealName) return c;
    final named = parks.where((p) => p.name != null).firstOrNull;
    return named == null
        ? c
        : c.copyWith(name: named.name, hasRealName: true);
  }

  /// Joins pieces of the same court (mappers often draw each hoop or half
  /// court on its own) into one pin. Public for tests.
  static List<Court> joinNearby(List<Court> courts) {
    const distance = Distance();
    final groups = <List<Court>>[];
    for (final c in courts) {
      final touching = groups
          .where((g) => g.any((o) =>
              o.isIndoor == c.isIndoor &&
              o.name == c.name &&
              distance.as(LengthUnit.Meter, o.location, c.location) <=
                  joinMeters))
          .toList();
      if (touching.isEmpty) {
        groups.add([c]);
      } else {
        final merged = [for (final g in touching) ...g, c];
        groups.removeWhere(touching.contains);
        groups.add(merged);
      }
    }
    return [for (final g in groups) _joinGroup(g)];
  }

  static Court _joinGroup(List<Court> g) {
    if (g.length == 1) return g.first;
    g.sort((a, b) => a.id.compareTo(b.id));
    final lat = g.map((c) => c.location.latitude).reduce((a, b) => a + b) /
        g.length;
    final lon = g.map((c) => c.location.longitude).reduce((a, b) => a + b) /
        g.length;
    final hoops = g.every((c) => c.hoops != null)
        ? g.fold<int>(0, (sum, c) => sum + c.hoops!)
        : null;
    bool? lights;
    if (g.any((c) => c.hasLights == true)) {
      lights = true;
    } else if (g.every((c) => c.hasLights == false)) {
      lights = false;
    }
    return g.first.copyWith(
      location: LatLng(lat, lon),
      hoops: hoops,
      hasLights: lights,
      surface: g.map((c) => c.surface).whereType<String>().firstOrNull,
      courtCount: g.fold<int>(0, (sum, c) => sum + c.courtCount),
    );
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

/// A park or school, used to tell public courts from school ones and to
/// name courts after their park.
class _Place {
  _Place(this.name, this.isSchool, this.south, this.west, this.north,
      this.east);

  final String? name;
  final bool isSchool;
  final double south;
  final double west;
  final double north;
  final double east;

  /// About 30 m of slack, so a court drawn on the park's edge still counts.
  static const _margin = 0.0003;

  double get area => (north - south) * (east - west);

  bool contains(LatLng p) =>
      p.latitude >= south - _margin &&
      p.latitude <= north + _margin &&
      p.longitude >= west - _margin &&
      p.longitude <= east + _margin;

  static _Place? fromElement(Map<String, dynamic> e) {
    final tags = e['tags'];
    if (tags is! Map) return null;
    final isSchool = tags['amenity'] != null;
    final isPark = tags['leisure'] == 'park' ||
        tags['leisure'] == 'recreation_ground';
    if (!isSchool && !isPark) return null;
    final raw = tags['name']?.toString().trim();
    final name = (raw == null || raw.isEmpty) ? null : raw;
    final b = e['bounds'];
    if (b is Map &&
        b['minlat'] is num &&
        b['minlon'] is num &&
        b['maxlat'] is num &&
        b['maxlon'] is num) {
      return _Place(
        name,
        isSchool,
        (b['minlat'] as num).toDouble(),
        (b['minlon'] as num).toDouble(),
        (b['maxlat'] as num).toDouble(),
        (b['maxlon'] as num).toDouble(),
      );
    }
    if (e['lat'] is num && e['lon'] is num) {
      // A place drawn as a single point: a small box around it.
      final lat = (e['lat'] as num).toDouble();
      final lon = (e['lon'] as num).toDouble();
      return _Place(name, isSchool, lat, lon, lat, lon);
    }
    return null;
  }
}

class OsmException implements Exception {
  OsmException(this.message);
  final String message;
  @override
  String toString() => message;
}

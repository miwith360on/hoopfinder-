import 'dart:convert';

import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'net.dart';

class Place {
  Place({required this.label, required this.center, this.bounds});

  final String label;
  final LatLng center;
  final LatLngBounds? bounds;

  Map<String, dynamic> toJson() => {
        'label': label,
        'lat': center.latitude,
        'lng': center.longitude,
        if (bounds != null)
          'bbox': [
            bounds!.south,
            bounds!.north,
            bounds!.west,
            bounds!.east,
          ],
      };

  factory Place.fromJson(Map<String, dynamic> j) {
    final bbox = j['bbox'];
    return Place(
      label: j['label'] as String,
      center: LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble()),
      bounds: bbox is List && bbox.length == 4
          ? LatLngBounds(
              LatLng((bbox[0] as num).toDouble(), (bbox[2] as num).toDouble()),
              LatLng((bbox[1] as num).toDouble(), (bbox[3] as num).toDouble()),
            )
          : null,
    );
  }
}

/// City / zip search with OpenStreetMap Nominatim.
///
/// Usage policy: at most one request per second, searches only when the
/// player submits (no search-as-you-type), and results are cached.
/// https://operations.osmfoundation.org/policies/nominatim/
class PlaceSearch {
  PlaceSearch({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, List<Place>> _cache = {};
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  static const _prefsKey = 'hf_place_cache_v1';
  static const _lastPlaceKey = 'hf_last_place_v1';

  Future<List<Place>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final key = q.toLowerCase();
    if (_cache.containsKey(key)) return _cache[key]!;

    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    final disk = stored == null
        ? <String, dynamic>{}
        : (jsonDecode(stored) as Map<String, dynamic>);
    if (disk[key] is List) {
      final places = (disk[key] as List)
          .map((p) => Place.fromJson(p as Map<String, dynamic>))
          .toList();
      _cache[key] = places;
      return places;
    }

    // One request per second at most.
    final wait = const Duration(milliseconds: 1100) -
        DateTime.now().difference(_last);
    if (!wait.isNegative) await Future<void>.delayed(wait);
    _last = DateTime.now();

    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': q,
      'format': 'jsonv2',
      'limit': '5',
      'addressdetails': '0',
    });
    final res =
        await _client.get(uri, headers: Net.headers()).timeout(Net.timeout);
    if (res.statusCode != 200) {
      throw PlaceSearchException('Search failed (${res.statusCode})');
    }
    final list = jsonDecode(res.body) as List;
    final places = <Place>[];
    for (final item in list) {
      if (item is! Map) continue;
      final lat = double.tryParse('${item['lat']}');
      final lon = double.tryParse('${item['lon']}');
      if (lat == null || lon == null) continue;
      LatLngBounds? bounds;
      final bb = item['boundingbox'];
      if (bb is List && bb.length == 4) {
        // Nominatim order: [south, north, west, east]
        final s = double.tryParse('${bb[0]}');
        final n = double.tryParse('${bb[1]}');
        final w = double.tryParse('${bb[2]}');
        final e = double.tryParse('${bb[3]}');
        if (s != null && n != null && w != null && e != null) {
          bounds = LatLngBounds(LatLng(s, w), LatLng(n, e));
        }
      }
      places.add(Place(
        label: '${item['display_name'] ?? q}',
        center: LatLng(lat, lon),
        bounds: bounds,
      ));
    }

    _cache[key] = places;
    disk[key] = places.map((p) => p.toJson()).toList();
    // Keep the disk cache small.
    while (disk.length > 50) {
      disk.remove(disk.keys.first);
    }
    await prefs.setString(_prefsKey, jsonEncode(disk));
    return places;
  }

  static Future<void> rememberLastPlace(Place place) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastPlaceKey, jsonEncode(place.toJson()));
  }

  static Future<Place?> lastPlace() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_lastPlaceKey);
    if (s == null) return null;
    try {
      return Place.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}

class PlaceSearchException implements Exception {
  PlaceSearchException(this.message);
  final String message;
  @override
  String toString() => message;
}

import 'package:latlong2/latlong.dart';

/// Where a court came from.
enum CourtSource {
  /// Found automatically in OpenStreetMap.
  osm,

  /// Added by a player in Hoop Finder (stored in Supabase).
  user,
}

class Court {
  Court({
    required this.id,
    required this.source,
    required this.name,
    required this.location,
    required this.isIndoor,
    this.dbId,
    this.description = '',
    this.isBusy,
    this.hasLights,
    this.hasRestrooms = false,
    this.hasWaterFountain = false,
    this.hoops,
    this.surface,
    this.access,
    this.openingHours,
    this.address,
    this.hasRealName = true,
    this.courtCount = 1,
  });

  /// Unique key across both sources: `user:<id>` or `osm:<type>/<id>`.
  final String id;
  final CourtSource source;
  final String name;
  final LatLng location;
  final bool isIndoor;

  /// The raw Supabase row id, for user-added courts (used for check-ins).
  final Object? dbId;
  final String description;

  /// Only user-added courts have the old busy toggle.
  final bool? isBusy;

  /// null means unknown.
  final bool? hasLights;
  final bool hasRestrooms;
  final bool hasWaterFountain;
  final int? hoops;
  final String? surface;
  final String? access;
  final String? openingHours;
  final String? address;

  /// False when OpenStreetMap has no name and we made up a generic one.
  final bool hasRealName;

  /// How many mapped courts or single hoops were joined into this one pin.
  final int courtCount;

  bool get isUserAdded => source == CourtSource.user;

  String get typeLabel => isIndoor ? 'Indoor' : 'Outdoor';

  /// "Outdoor · 4 hoops · Lights" style summary.
  String get summary {
    final parts = <String>[typeLabel];
    if (hoops != null) {
      parts.add('$hoops ${hoops == 1 ? 'hoop' : 'hoops'}');
    } else if (courtCount > 1) {
      parts.add('$courtCount courts');
    }
    if (hasLights == true) parts.add('Lights');
    if (access == 'private') parts.add('Private');
    if (access == 'customers' || access == 'members') parts.add('Members');
    return parts.join(' · ');
  }

  // ---------- Supabase (player-added courts) ----------

  factory Court.fromSupabase(Map<String, dynamic> json) {
    double toDouble(Object? v) =>
        v is num ? v.toDouble() : double.parse(v.toString());
    bool toBool(Object? v) => v is bool ? v : v?.toString() == 'true';
    return Court(
      id: 'user:${json['id']}',
      dbId: json['id'],
      source: CourtSource.user,
      name: (json['name'] ?? 'Court').toString(),
      location: LatLng(toDouble(json['lat']), toDouble(json['lng'])),
      isIndoor: toBool(json['isIndoor']),
      description: (json['description'] ?? '').toString(),
      isBusy: toBool(json['isBusy']),
      hasLights: toBool(json['hasLights']),
      hasRestrooms: toBool(json['hasRestrooms']),
      hasWaterFountain: toBool(json['hasWaterFountain']),
    );
  }

  // ---------- OpenStreetMap (Overpass API) ----------

  /// Builds a court from one Overpass element (node, way or relation
  /// queried with `out center tags`). Returns null when it has no position.
  static Court? fromOverpassElement(Map<String, dynamic> e,
      {bool forceIndoor = false}) {
    final type = e['type'];
    final osmId = e['id'];
    double? lat;
    double? lon;
    if (e['lat'] is num && e['lon'] is num) {
      lat = (e['lat'] as num).toDouble();
      lon = (e['lon'] as num).toDouble();
    } else if (e['center'] is Map) {
      final c = e['center'] as Map;
      if (c['lat'] is num && c['lon'] is num) {
        lat = (c['lat'] as num).toDouble();
        lon = (c['lon'] as num).toDouble();
      }
    } else if (e['bounds'] is Map) {
      // `out bb` gives ways and relations a bounding box: use its middle.
      final b = e['bounds'] as Map;
      if (b['minlat'] is num &&
          b['maxlat'] is num &&
          b['minlon'] is num &&
          b['maxlon'] is num) {
        lat = ((b['minlat'] as num) + (b['maxlat'] as num)) / 2;
        lon = ((b['minlon'] as num) + (b['maxlon'] as num)) / 2;
      }
    }
    if (type == null || osmId == null || lat == null || lon == null) {
      return null;
    }
    final rawTags = e['tags'];
    final tags = <String, String>{};
    if (rawTags is Map) {
      rawTags.forEach((k, v) => tags[k.toString()] = v.toString());
    }

    final leisure = tags['leisure'];
    final building = tags['building'];
    final isIndoor = forceIndoor ||
        leisure == 'sports_centre' ||
        leisure == 'sports_hall' ||
        tags['indoor'] == 'yes' ||
        tags['covered'] == 'yes' ||
        (building != null && building != 'no');

    final name = tags['name'];
    bool? lit;
    if (tags['lit'] == 'yes') lit = true;
    if (tags['lit'] == 'no') lit = false;

    final street = [tags['addr:housenumber'], tags['addr:street']]
        .whereType<String>()
        .join(' ');
    final address = [street, tags['addr:city']]
        .where((s) => s != null && s.isNotEmpty)
        .join(', ');

    return Court(
      id: 'osm:$type/$osmId',
      source: CourtSource.osm,
      name: (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : (isIndoor ? 'Indoor basketball court' : 'Basketball court'),
      hasRealName: name != null && name.trim().isNotEmpty,
      location: LatLng(lat, lon),
      isIndoor: isIndoor,
      hasLights: lit,
      hoops: int.tryParse(tags['hoops'] ?? ''),
      surface: tags['surface'],
      access: tags['access'],
      openingHours: tags['opening_hours'],
      address: address.isEmpty ? null : address,
      description: tags['description'] ?? '',
    );
  }

  // ---------- Local cache (saved courts) ----------

  Map<String, dynamic> toCacheJson() => {
        'id': id,
        'dbId': dbId,
        'source': source.name,
        'name': name,
        'lat': location.latitude,
        'lng': location.longitude,
        'isIndoor': isIndoor,
        'description': description,
        'isBusy': isBusy,
        'hasLights': hasLights,
        'hasRestrooms': hasRestrooms,
        'hasWaterFountain': hasWaterFountain,
        'hoops': hoops,
        'surface': surface,
        'access': access,
        'openingHours': openingHours,
        'address': address,
        'hasRealName': hasRealName,
        'courtCount': courtCount,
      };

  factory Court.fromCacheJson(Map<String, dynamic> j) => Court(
        id: j['id'] as String,
        dbId: j['dbId'],
        source: j['source'] == 'user' ? CourtSource.user : CourtSource.osm,
        name: j['name'] as String,
        location: LatLng(
          (j['lat'] as num).toDouble(),
          (j['lng'] as num).toDouble(),
        ),
        isIndoor: j['isIndoor'] == true,
        description: (j['description'] ?? '') as String,
        isBusy: j['isBusy'] as bool?,
        hasLights: j['hasLights'] as bool?,
        hasRestrooms: j['hasRestrooms'] == true,
        hasWaterFountain: j['hasWaterFountain'] == true,
        hoops: (j['hoops'] as num?)?.toInt(),
        surface: j['surface'] as String?,
        access: j['access'] as String?,
        openingHours: j['openingHours'] as String?,
        address: j['address'] as String?,
        hasRealName: j['hasRealName'] != false,
        courtCount: (j['courtCount'] as num?)?.toInt() ?? 1,
      );

  /// A copy with a few fields changed.
  Court copyWith({
    String? name,
    bool? hasRealName,
    LatLng? location,
    int? hoops,
    bool? hasLights,
    String? surface,
    int? courtCount,
  }) =>
      Court(
        id: id,
        source: source,
        name: name ?? this.name,
        location: location ?? this.location,
        isIndoor: isIndoor,
        dbId: dbId,
        description: description,
        isBusy: isBusy,
        hasLights: hasLights ?? this.hasLights,
        hasRestrooms: hasRestrooms,
        hasWaterFountain: hasWaterFountain,
        hoops: hoops ?? this.hoops,
        surface: surface ?? this.surface,
        access: access,
        openingHours: openingHours,
        address: address,
        hasRealName: hasRealName ?? this.hasRealName,
        courtCount: courtCount ?? this.courtCount,
      );
}

/// Joins player-added courts with OpenStreetMap courts. An OSM court within
/// [duplicateMeters] of a player-added court is treated as the same court,
/// and the player's version wins.
List<Court> mergeCourts(
  List<Court> userCourts,
  List<Court> osmCourts, {
  double duplicateMeters = 40,
}) {
  const distance = Distance();
  final merged = <Court>[...userCourts];
  final seen = <String>{};
  for (final c in osmCourts) {
    if (!seen.add(c.id)) continue;
    final duplicate = userCourts.any(
      (u) =>
          distance.as(LengthUnit.Meter, u.location, c.location) <
          duplicateMeters,
    );
    if (!duplicate) merged.add(c);
  }
  return merged;
}

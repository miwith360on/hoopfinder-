import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:flutter_test/flutter_test.dart';
import 'package:hoopfinder/models/court.dart';
import 'package:hoopfinder/services/osm_courts.dart';
import 'package:hoopfinder/services/weather.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('Overpass parsing', () {
    // Dodge Park with two single hoops 15 m apart, a lit named court in
    // Riverside Park, a court on school grounds inside a park's box, a
    // private apartment court, a members-only court, a court in no park,
    // a YMCA and an unnamed indoor gym.
    const body = '''
{"elements":[
 {"type":"way","id":100,"bounds":{"minlat":42.5900,"minlon":-83.0400,"maxlat":42.6000,"maxlon":-83.0300},
  "tags":{"leisure":"park","name":"Dodge Park"}},
 {"type":"node","id":10,"lat":42.5950,"lon":-83.0350,
  "tags":{"leisure":"pitch","sport":"basketball","hoops":"1"}},
 {"type":"node","id":11,"lat":42.59513,"lon":-83.0350,
  "tags":{"leisure":"pitch","sport":"basketball","hoops":"1","lit":"yes"}},
 {"type":"way","id":101,"bounds":{"minlat":42.3200,"minlon":-83.0600,"maxlat":42.3400,"maxlon":-83.0400},
  "tags":{"leisure":"park","name":"Riverside Park"}},
 {"type":"node","id":1,"lat":42.33,"lon":-83.05,
  "tags":{"leisure":"pitch","sport":"basketball","hoops":"4","lit":"yes","name":"Riverside Courts"}},
 {"type":"node","id":1,"lat":42.33,"lon":-83.05,"tags":{}},
 {"type":"way","id":102,"bounds":{"minlat":42.3300,"minlon":-83.0450,"maxlat":42.3320,"maxlon":-83.0420},
  "tags":{"amenity":"school","name":"Harwood Elementary"}},
 {"type":"node","id":20,"lat":42.3310,"lon":-83.0435,
  "tags":{"leisure":"pitch","sport":"basketball"}},
 {"type":"node","id":21,"lat":42.3250,"lon":-83.0500,
  "tags":{"leisure":"pitch","sport":"basketball","access":"private"}},
 {"type":"node","id":22,"lat":42.3260,"lon":-83.0500,
  "tags":{"leisure":"pitch","sport":"basketball","access":"customers"}},
 {"type":"node","id":23,"lat":42.5000,"lon":-83.1000,
  "tags":{"leisure":"pitch","sport":"basketball"}},
 {"type":"way","id":3,"tags":{"leisure":"pitch","sport":"basketball"}},
 {"type":"way","id":30,"center":{"lat":42.40,"lon":-83.00},
  "tags":{"leisure":"sports_centre","name":"Sterling Heights YMCA"}},
 {"type":"way","id":2,"center":{"lat":42.34,"lon":-83.04},
  "tags":{"leisure":"sports_centre","sport":"basketball;volleyball"}}
]}''';

    late List<Court> courts;
    setUp(() => courts = OsmCourtService.parse(body));

    test('keeps only public park courts, rec centers and YMCAs', () {
      expect(courts.map((c) => c.id).toSet(),
          {'osm:node/10', 'osm:node/1', 'osm:way/30', 'osm:way/2'});
    });

    test('a named court keeps its own name', () {
      final outdoor = courts.firstWhere((c) => c.id == 'osm:node/1');
      expect(outdoor.name, 'Riverside Courts');
      expect(outdoor.isIndoor, isFalse);
      expect(outdoor.hoops, 4);
      expect(outdoor.hasLights, isTrue);
      expect(outdoor.summary, 'Outdoor · 4 hoops · Lights');
    });

    test('single hoops in the same spot become one court named after the park',
        () {
      final dodge = courts.firstWhere((c) => c.id == 'osm:node/10');
      expect(dodge.name, 'Dodge Park');
      expect(dodge.hasRealName, isTrue);
      expect(dodge.courtCount, 2);
      expect(dodge.hoops, 2);
      expect(dodge.hasLights, isTrue);
      expect(dodge.location.latitude, closeTo(42.595065, 1e-6));
    });

    test('YMCAs count as indoor courts', () {
      final y = courts.firstWhere((c) => c.id == 'osm:way/30');
      expect(y.isIndoor, isTrue);
      expect(y.name, 'Sterling Heights YMCA');
    });

    test('an unnamed gym stays an indoor court', () {
      final gym = courts.firstWhere((c) => c.id == 'osm:way/2');
      expect(gym.isIndoor, isTrue);
      expect(gym.hasRealName, isFalse);
      expect(gym.name, 'Indoor basketball court');
      expect(gym.location.latitude, 42.34);
    });

    test('courts far apart are not joined', () {
      final a = courts.firstWhere((c) => c.id == 'osm:node/1');
      final joined = OsmCourtService.joinNearby([
        a,
        a.copyWith(location: const LatLng(42.3310, -83.05)),
      ]);
      expect(joined.length, 2);
    });

    test('query asks for courts, parks, schools and YMCAs with boxes', () {
      final q = OsmCourtService.buildQuery(
          LatLngBounds(const LatLng(42.3, -83.1), const LatLng(42.4, -83.0)));
      expect(q, contains('42.3000,-83.1000,42.4000,-83.0000'));
      expect(q, contains('"leisure"="pitch"'));
      expect(q, contains('sports_centre|sports_hall'));
      expect(q, contains('park|recreation_ground'));
      expect(q, contains('"amenity"~"^(school'));
      expect(q, contains('YMCA'));
      expect(q, contains('out tags bb;'));
    });

    test('big areas are refused', () {
      expect(
        OsmCourtService.isTooLarge(
            LatLngBounds(const LatLng(40, -85), const LatLng(43, -82))),
        isTrue,
      );
      expect(
        OsmCourtService.isTooLarge(
            LatLngBounds(const LatLng(42.3, -83.1), const LatLng(42.4, -83.0))),
        isFalse,
      );
    });
  });

  test('a player-added court replaces the OSM court in the same spot', () {
    final user = Court(
      id: 'user:7',
      source: CourtSource.user,
      name: 'My court',
      location: const LatLng(42.33, -83.05),
      isIndoor: false,
    );
    final osmSame = Court(
      id: 'osm:node/1',
      source: CourtSource.osm,
      name: 'Basketball court',
      location: const LatLng(42.3301, -83.0501),
      isIndoor: false,
    );
    final osmOther = Court(
      id: 'osm:node/2',
      source: CourtSource.osm,
      name: 'Other',
      location: const LatLng(42.40, -83.00),
      isIndoor: false,
    );
    final merged = mergeCourts([user], [osmSame, osmOther]);
    expect(merged.map((c) => c.id), ['user:7', 'osm:node/2']);
  });

  test('weather finds the next rain hour', () {
    const body = '''
{"utc_offset_seconds":-18000,
 "current":{"temperature_2m":38.2,"weather_code":3},
 "hourly":{
  "time":["2026-12-12T12:00","2026-12-12T13:00","2026-12-12T14:00","2026-12-12T15:00","2026-12-12T16:00"],
  "temperature_2m":[37,38,39,38,37],
  "precipitation_probability":[0,5,10,20,60],
  "weather_code":[3,3,3,3,61]}}''';
    // 18:30 UTC is 1:30 PM at UTC-5.
    final w = WeatherService.parse(body, DateTime.utc(2026, 12, 12, 18, 30));
    expect(w.hours.first.time.hour, 13);
    expect(w.nowLabel, '38° · Cloudy');
    expect(hourLabel(w.nextRain!.time), '4 PM');
  });
}

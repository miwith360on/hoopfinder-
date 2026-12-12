import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:flutter_test/flutter_test.dart';
import 'package:hoopfinder/models/court.dart';
import 'package:hoopfinder/services/osm_courts.dart';
import 'package:hoopfinder/services/weather.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('Overpass parsing', () {
    const body = '''
{"elements":[
 {"type":"node","id":1,"lat":42.33,"lon":-83.05,
  "tags":{"leisure":"pitch","sport":"basketball","hoops":"4","lit":"yes","name":"Riverside Courts"}},
 {"type":"way","id":2,"center":{"lat":42.34,"lon":-83.04},
  "tags":{"leisure":"sports_centre","sport":"basketball;volleyball"}},
 {"type":"way","id":3,"tags":{"leisure":"pitch","sport":"basketball"}},
 {"type":"node","id":1,"lat":42.33,"lon":-83.05,"tags":{}}
]}''';

    test('reads outdoor and indoor courts and skips bad elements', () {
      final courts = OsmCourtService.parse(body);
      expect(courts.length, 2);

      final outdoor = courts.firstWhere((c) => c.id == 'osm:node/1');
      expect(outdoor.name, 'Riverside Courts');
      expect(outdoor.isIndoor, isFalse);
      expect(outdoor.hoops, 4);
      expect(outdoor.hasLights, isTrue);
      expect(outdoor.summary, 'Outdoor · 4 hoops · Lights');

      final gym = courts.firstWhere((c) => c.id == 'osm:way/2');
      expect(gym.isIndoor, isTrue);
      expect(gym.hasRealName, isFalse);
      expect(gym.name, 'Indoor basketball court');
      expect(gym.location.latitude, 42.34);
    });

    test('query covers pitches and gyms in the box', () {
      final q = OsmCourtService.buildQuery(
          LatLngBounds(const LatLng(42.3, -83.1), const LatLng(42.4, -83.0)));
      expect(q, contains('42.3000,-83.1000,42.4000,-83.0000'));
      expect(q, contains('"leisure"="pitch"'));
      expect(q, contains('sports_centre|sports_hall'));
      expect(q, contains('out center tags'));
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

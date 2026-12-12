import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/court.dart';
import 'services/osm_courts.dart';
import 'services/place_search.dart';
import 'services/player_data.dart';
import 'services/weather.dart';

enum CourtFilter { all, outdoor, indoor, lights }

enum AreaStatus { idle, loading, loaded, tooLarge, error }

/// App-wide state: courts on the map, the selected court, saved courts.
class AppState extends ChangeNotifier {
  AppState() {
    _userSub = playerData.userCourts().listen(
      (courts) {
        _userCourts = courts;
        userCourtsError = null;
        notifyListeners();
      },
      onError: (Object e) {
        userCourtsError = 'Player-added courts are offline right now.';
        notifyListeners();
      },
    );
    _loadSaved();
  }

  final osm = OsmCourtService();
  final places = PlaceSearch();
  final weather = WeatherService();
  final playerData = PlayerData();

  StreamSubscription<List<Court>>? _userSub;
  List<Court> _userCourts = const [];
  List<Court> _osmCourts = const [];
  String? userCourtsError;

  AreaStatus areaStatus = AreaStatus.idle;
  String? areaError;
  LatLngBounds? _lastBounds;
  int _areaRequest = 0;

  CourtFilter filter = CourtFilter.all;
  Court? selected;
  LatLng? userLocation;
  int tab = 0;

  final Map<String, Court> _saved = {};
  static const _savedKey = 'hf_saved_courts_v1';

  /// Player-added courts plus OpenStreetMap courts, with duplicates merged
  /// and the current filter applied.
  List<Court> get courts {
    final all = mergeCourts(_userCourts, _osmCourts);
    return all
        .where((c) => switch (filter) {
              CourtFilter.all => true,
              CourtFilter.outdoor => !c.isIndoor,
              CourtFilter.indoor => c.isIndoor,
              CourtFilter.lights => c.hasLights == true,
            })
        .toList();
  }

  List<Court> get saved => _saved.values.toList();
  bool isSaved(Court c) => _saved.containsKey(c.id);

  void setTab(int i) {
    tab = i;
    notifyListeners();
  }

  void setFilter(CourtFilter f) {
    filter = f;
    notifyListeners();
  }

  void select(Court? c) {
    selected = c;
    notifyListeners();
  }

  void setUserLocation(LatLng? l) {
    userLocation = l;
    notifyListeners();
  }

  /// Loads OpenStreetMap courts for the visible map area.
  Future<void> loadArea(LatLngBounds bounds, {bool force = false}) async {
    if (!force && _lastBounds != null && _same(_lastBounds!, bounds)) return;
    _lastBounds = bounds;
    if (OsmCourtService.isTooLarge(bounds)) {
      areaStatus = AreaStatus.tooLarge;
      notifyListeners();
      return;
    }
    final request = ++_areaRequest;
    areaStatus = AreaStatus.loading;
    notifyListeners();
    try {
      final found = await osm.courtsIn(bounds);
      if (request != _areaRequest) return; // a newer area was asked for
      _osmCourts = found;
      areaStatus = AreaStatus.loaded;
      areaError = null;
    } catch (e) {
      if (request != _areaRequest) return;
      areaStatus = AreaStatus.error;
      areaError = 'Couldn\'t load courts from OpenStreetMap. Check your '
          'connection and try again.';
    }
    notifyListeners();
  }

  Future<void> retryArea() async {
    final b = _lastBounds;
    if (b != null) await loadArea(b, force: true);
  }

  static bool _same(LatLngBounds a, LatLngBounds b) =>
      (a.north - b.north).abs() < 1e-6 &&
      (a.south - b.south).abs() < 1e-6 &&
      (a.east - b.east).abs() < 1e-6 &&
      (a.west - b.west).abs() < 1e-6;

  /// Distance in miles from the player (or null if location is unknown).
  String? distanceLabel(Court c) {
    final from = userLocation;
    if (from == null) return null;
    final miles =
        const Distance().as(LengthUnit.Mile, from, c.location).toDouble();
    if (miles < 0.1) return 'here';
    return miles < 10
        ? '${miles.toStringAsFixed(1)} mi'
        : '${miles.round()} mi';
  }

  Future<void> toggleSaved(Court c) async {
    if (_saved.containsKey(c.id)) {
      _saved.remove(c.id);
    } else {
      _saved[c.id] = c;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _savedKey,
      jsonEncode(_saved.values.map((c) => c.toCacheJson()).toList()),
    );
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString(_savedKey);
      if (s == null) return;
      for (final j in jsonDecode(s) as List) {
        final c = Court.fromCacheJson(j as Map<String, dynamic>);
        _saved[c.id] = c;
      }
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _userSub?.cancel();
    super.dispose();
  }
}

/// Makes [AppState] available to every screen.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Read without rebuilding on changes (for callbacks).
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

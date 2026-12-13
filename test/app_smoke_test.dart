import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoopfinder/app_state.dart';
import 'package:hoopfinder/main.dart';
import 'package:hoopfinder/models/court.dart';
import 'package:hoopfinder/screens/court_screen.dart';
import 'package:hoopfinder/theme.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(AppState state, Widget child) => AppScope(
      state: state,
      child: MaterialApp(theme: HF.theme(), home: child),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('every tab lays out without errors', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    await tester.pumpWidget(_wrap(state, const HomeShell()));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Search any city or zip code'), findsOneWidget);

    for (final tab in [1, 3, 2]) {
      state.setTab(tab);
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Pick a court on the map first'), findsOneWidget);
    state.setTab(0);
    await tester.pump(const Duration(milliseconds: 300));

    state.select(Court(
      id: 'osm:node/1',
      source: CourtSource.osm,
      name: 'Riverside Courts',
      location: const LatLng(42.33, -83.05),
      isIndoor: false,
      hoops: 4,
    ));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Riverside Courts'), findsWidgets);
    state.setTab(2);
    await tester.pump(const Duration(milliseconds: 300));
    state.setTab(3);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Report a court'), findsOneWidget);
  });

  testWidgets('court page lays out without errors', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    final court = Court(
      id: 'osm:way/2',
      source: CourtSource.osm,
      name: 'Eastside Rec Center',
      location: const LatLng(42.34, -83.04),
      isIndoor: true,
      surface: 'wood',
      hasLights: true,
    );
    await tester.pumpWidget(_wrap(state, CourtScreen(court: court)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Eastside Rec Center'), findsOneWidget);
    expect(find.text('Go now'), findsOneWidget);
  });
}

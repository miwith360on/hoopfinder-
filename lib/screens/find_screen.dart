import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../models/court.dart';
import '../services/location.dart';
import '../services/place_search.dart';
import '../services/weather.dart';
import '../theme.dart';
import '../widgets/court_pin.dart';
import 'add_court_sheet.dart';
import 'court_screen.dart';

/// Screen A from the concept art: full map, court-shaped pins, a search
/// bar on top and a card that slides up for the court you tap.
class FindScreen extends StatefulWidget {
  const FindScreen({super.key});

  @override
  State<FindScreen> createState() => _FindScreenState();
}

class _FindScreenState extends State<FindScreen> {
  final _map = MapController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;

  bool _searching = false;
  String? _searchError;
  List<Place> _results = const [];
  bool _locating = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // ---------- Startup: open on the player's location or last search ----------

  Future<void> _onMapReady() async {
    final last = await PlaceSearch.lastPlace();
    if (!mounted) return;
    if (last != null) {
      _search.text = _shortLabel(last.label);
      _map.move(last.center, 13);
    }
    await _goToMyLocation(quietIfUnavailable: true);
  }

  Future<void> _goToMyLocation({bool quietIfUnavailable = false}) async {
    setState(() => _locating = true);
    final here = await currentLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    final state = AppScope.read(context);
    if (here == null) {
      if (!quietIfUnavailable) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Location is off. Search a city or zip instead.'),
        ));
      }
      return;
    }
    state.setUserLocation(here);
    _map.move(here, 14);
  }

  // ---------- Search by city or zip ----------

  Future<void> _runSearch(String text) async {
    final q = text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = null;
      _results = const [];
    });
    try {
      final found = await AppScope.read(context).places.search(q);
      if (!mounted) return;
      if (found.isEmpty) {
        setState(() => _searchError = 'No place called "$q". Try a city '
            'name with its country, or a zip code.');
      } else if (found.length == 1) {
        _goToPlace(found.first);
      } else {
        setState(() => _results = found);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _searchError = 'Search isn\'t working right now. '
          'Check your connection.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _goToPlace(Place p) {
    _searchFocus.unfocus();
    setState(() {
      _results = const [];
      _search.text = _shortLabel(p.label);
    });
    AppScope.read(context).select(null);
    PlaceSearch.rememberLastPlace(p);
    _map.move(p.center, 13);
  }

  static String _shortLabel(String full) {
    final parts = full.split(',').map((s) => s.trim()).toList();
    return parts.take(3).join(', ');
  }

  // ---------- Map events ----------

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      AppScope.read(context).loadArea(camera.visibleBounds);
    });
  }

  Future<void> _addCourtAt(LatLng point) async {
    final added = await showAddCourtSheet(context, point);
    if (added == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Court added. Thanks for helping out!')),
      );
    }
  }

  void _openCourt(Court c) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CourtScreen(court: c)),
    );
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final courts = state.courts;
    final selected = state.selected;
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: const LatLng(20, 0),
              initialZoom: 2.5,
              minZoom: 2,
              maxZoom: 18,
              onMapReady: _onMapReady,
              onPositionChanged: _onPositionChanged,
              onTap: (_, _) {
                _searchFocus.unfocus();
                state.select(null);
                setState(() => _results = const []);
              },
              onLongPress: (_, point) => _addCourtAt(point),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.hoopfinder',
                tileBuilder: darkModeTileBuilder,
              ),
              MarkerLayer(
                markers: [
                  for (final c in courts)
                    if (c.id != selected?.id) _marker(c, false),
                  // Draw the selected court last so it sits on top.
                  if (selected != null) _marker(selected, true),
                  if (state.userLocation != null)
                    Marker(
                      point: state.userLocation!,
                      width: 18,
                      height: 18,
                      child: Container(
                        decoration: BoxDecoration(
                          color: HF.blue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Search bar, results and filter chips.
          Positioned(
            top: topInset + 10,
            left: 14,
            right: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _searchBar(),
                if (_results.isNotEmpty) _resultsList(),
                if (_searchError != null) _bubble(_searchError!),
                const SizedBox(height: 8),
                _chips(state),
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerLeft, child: _statusPill(state)),
              ],
            ),
          ),

          // Locate me.
          Positioned(
            right: 14,
            bottom: 200,
            child: FloatingActionButton.small(
              heroTag: 'locate',
              backgroundColor: HF.card,
              foregroundColor: HF.ink,
              onPressed: _locating ? null : () => _goToMyLocation(),
              child: _locating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
            ),
          ),

          // Map credit (required by OpenStreetMap).
          Positioned(
            left: 10,
            bottom: 186,
            child: GestureDetector(
              onTap: () => launchUrl(
                Uri.parse('https://www.openstreetmap.org/copyright'),
                mode: LaunchMode.externalApplication,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: const Color(0xAA0E1116),
                child: const Text(
                  '© OpenStreetMap contributors',
                  style: TextStyle(fontSize: 10, color: HF.muted),
                ),
              ),
            ),
          ),

          // Slide-up card.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, anim) => SlideTransition(
                position: Tween(begin: const Offset(0, 0.3), end: Offset.zero)
                    .animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: selected != null
                  ? _CourtCard(
                      key: ValueKey(selected.id),
                      court: selected,
                      onOpen: () => _openCourt(selected),
                    )
                  : _HintCard(key: const ValueKey('hint'), count: courts.length),
            ),
          ),
        ],
      ),
    );
  }

  Marker _marker(Court c, bool isSelected) {
    return Marker(
      point: c.location,
      width: CourtPin.width,
      height: CourtPin.height,
      alignment: Alignment.topCenter,
      child: GestureDetector(
        onTap: () {
          _searchFocus.unfocus();
          AppScope.read(context).select(c);
        },
        child: CourtPin(
          selected: isSelected,
          indoor: c.isIndoor,
          playerAdded: c.isUserAdded,
        ),
      ),
    );
  }

  Widget _searchBar() {
    return Material(
      color: const Color(0xF2171C24),
      borderRadius: BorderRadius.circular(12),
      child: TextField(
        controller: _search,
        focusNode: _searchFocus,
        textInputAction: TextInputAction.search,
        onSubmitted: _runSearch,
        style: const TextStyle(color: HF.ink, fontSize: 15),
        decoration: InputDecoration(
          hintText: 'City or zip code, anywhere',
          hintStyle: const TextStyle(color: HF.muted),
          prefixIcon: const Icon(Icons.search, color: HF.muted),
          suffixIcon: _searching
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.arrow_forward, color: HF.muted),
                  onPressed: () => _runSearch(_search.text),
                ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: HF.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: HF.line),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _resultsList() {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: HF.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HF.line),
      ),
      child: Column(
        children: [
          for (final p in _results)
            ListTile(
              dense: true,
              leading: const Icon(Icons.place_outlined, color: HF.muted),
              title: Text(
                p.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: HF.ink, fontSize: 13.5),
              ),
              onTap: () => _goToPlace(p),
            ),
        ],
      ),
    );
  }

  Widget _bubble(String text) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: HF.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: HF.line),
        ),
        child: Text(text, style: const TextStyle(color: HF.ink, fontSize: 13)),
      );

  Widget _chips(AppState state) {
    Widget chip(String label, CourtFilter f) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text(label),
            selected: state.filter == f,
            onSelected: (_) => state.setFilter(f),
            visualDensity: VisualDensity.compact,
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        chip('All', CourtFilter.all),
        chip('Outdoor', CourtFilter.outdoor),
        chip('Indoor', CourtFilter.indoor),
        chip('Lights', CourtFilter.lights),
      ]),
    );
  }

  Widget _statusPill(AppState state) {
    String? text;
    Widget? action;
    switch (state.areaStatus) {
      case AreaStatus.idle:
        text = null;
      case AreaStatus.loading:
        text = 'Finding courts here…';
      case AreaStatus.loaded:
        text = null;
      case AreaStatus.tooLarge:
        text = 'Zoom in to see courts';
      case AreaStatus.error:
        text = 'Couldn\'t load courts here';
        action = GestureDetector(
          onTap: state.retryArea,
          child: const Padding(
            padding: EdgeInsets.only(left: 8),
            child: Text(
              'Try again',
              style: TextStyle(color: HF.orange, fontWeight: FontWeight.w700),
            ),
          ),
        );
    }
    if (text == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xEE171C24),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: HF.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(text, style: const TextStyle(color: HF.ink, fontSize: 12)),
        if (action != null) action,
      ]),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      decoration: const BoxDecoration(
        color: HF.sheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(top: BorderSide(color: HF.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: HF.ghost,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final String title;
    if (state.areaStatus == AreaStatus.tooLarge ||
        state.areaStatus == AreaStatus.idle) {
      title = 'Search any city or zip code';
    } else if (count == 0 && state.areaStatus == AreaStatus.loaded) {
      title = 'No courts mapped here yet';
    } else {
      title = '$count ${count == 1 ? 'court' : 'courts'} on the map';
    }
    return _SheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: HF.ink,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tap a court pin to see it. Know a court that\'s missing? '
            'Press and hold the map to add it.',
            style: TextStyle(color: HF.muted, fontSize: 12.5),
          ),
          if (state.userCourtsError != null)
            HFMissingData(state.userCourtsError!),
        ],
      ),
    );
  }
}

/// The card that slides up for the tapped court: Now, Weather, Rain.
class _CourtCard extends StatefulWidget {
  const _CourtCard({super.key, required this.court, required this.onOpen});
  final Court court;
  final VoidCallback onOpen;

  @override
  State<_CourtCard> createState() => _CourtCardState();
}

class _CourtCardState extends State<_CourtCard> {
  Future<CourtWeather>? _weather;
  Future<int?>? _players;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_weather == null) {
      final state = AppScope.read(context);
      _weather = state.weather.forecast(widget.court.location);
      _players = state.playerData.playersHereNow(widget.court);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = widget.court;
    final dist = state.distanceLabel(c);
    return GestureDetector(
      onTap: widget.onOpen,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -150) widget.onOpen();
      },
      child: _SheetFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text(
                  c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: HF.ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
              if (dist != null)
                Text(dist, style: const TextStyle(color: HF.muted)),
            ]),
            const SizedBox(height: 3),
            Text(c.summary,
                style: const TextStyle(color: HF.muted, fontSize: 12.5)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: FutureBuilder<int?>(
                  future: _players,
                  builder: (_, s) {
                    if (s.connectionState != ConnectionState.done) {
                      return const HFStat(label: 'Now', value: '…');
                    }
                    final n = s.data;
                    if (n == null) {
                      return const HFStat(
                        label: 'Now',
                        value: 'No check-ins',
                        valueColor: HF.muted,
                      );
                    }
                    return HFStat(
                      label: 'Now',
                      value: n == 0 ? 'Quiet' : '$n here',
                      valueColor: n == 0 ? HF.green : HF.ink,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FutureBuilder<CourtWeather>(
                  future: _weather,
                  builder: (_, s) => HFStat(
                    label: 'Weather',
                    value: s.hasData
                        ? '${s.data!.nowTempF.round()}°F'
                        : (s.hasError ? '—' : '…'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FutureBuilder<CourtWeather>(
                  future: _weather,
                  builder: (_, s) {
                    if (!s.hasData) {
                      return HFStat(
                          label: 'Rain', value: s.hasError ? '—' : '…');
                    }
                    final r = s.data!.nextRain;
                    if (c.isIndoor) {
                      return const HFStat(
                          label: 'Rain', value: 'Indoor', valueColor: HF.green);
                    }
                    return HFStat(
                      label: 'Rain',
                      value: r == null ? 'Dry' : hourLabel(r.time),
                      valueColor: r == null ? HF.green : HF.yellow,
                    );
                  },
                ),
              ),
            ]),
            const SizedBox(height: 8),
            const Text(
              'Tap or swipe up for the full court page',
              textAlign: TextAlign.center,
              style: TextStyle(color: HF.muted, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

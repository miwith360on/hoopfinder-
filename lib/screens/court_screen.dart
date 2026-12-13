import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../models/court.dart';
import '../services/player_data.dart';
import '../services/weather.dart';
import '../theme.dart';
import 'busy_screen.dart';
import 'report_screen.dart';

/// Screen C from the concept art: players here now, hour-by-hour weather,
/// court health tiles, Go now and Save.
class CourtScreen extends StatefulWidget {
  const CourtScreen({super.key, required this.court});
  final Court court;

  @override
  State<CourtScreen> createState() => _CourtScreenState();
}

class _CourtScreenState extends State<CourtScreen> {
  Future<CourtWeather>? _weather;
  Future<int?>? _players;
  Future<List<CourtReport>>? _reports;
  Object? _myCheckIn;
  bool _busy = false;

  Court get court => widget.court;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_weather == null) _load();
  }

  void _load() {
    final s = AppScope.read(context);
    _weather = s.weather.forecast(court.location);
    _players = s.playerData.playersHereNow(court);
    _reports = s.playerData.reports(court);
  }

  Future<void> _directions() async {
    final ll = '${court.location.latitude},${court.location.longitude}';
    await launchUrl(
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$ll'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _toggleCheckIn() async {
    final data = AppScope.read(context).playerData;
    setState(() => _busy = true);
    try {
      if (_myCheckIn == null) {
        _myCheckIn = await data.checkIn(court);
      } else {
        await data.checkOut(_myCheckIn!);
        _myCheckIn = null;
      }
      if (!mounted) return;
      setState(() => _players = data.playersHereNow(court));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Check-in didn\'t go through. Try again in a bit.'),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this court?'),
        content: Text('${court.name} will be removed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: HF.red)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final state = AppScope.read(context);
    await state.playerData.removeCourt(court);
    state.select(null);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final dist = state.distanceLabel(court);
    final saved = state.isSaved(court);
    final details = [
      court.summary,
      if (court.access == null || court.access == 'yes') 'Free',
      if (dist != null) dist,
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        leading: TextButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.chevron_left, color: HF.muted),
          label: const Text('Map', style: TextStyle(color: HF.muted)),
        ),
        leadingWidth: 90,
        actions: [
          if (court.isUserAdded)
            PopupMenuButton<String>(
              color: HF.card,
              onSelected: (v) {
                if (v == 'remove') _remove();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'remove', child: Text('Remove court')),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            court.name,
            style: const TextStyle(
                color: HF.ink, fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(details,
              style: const TextStyle(color: HF.muted, fontSize: 12.5)),
          if (court.address != null)
            Text(court.address!,
                style: const TextStyle(color: HF.muted, fontSize: 12.5)),
          if (court.openingHours != null)
            Text('Hours: ${court.openingHours}',
                style: const TextStyle(color: HF.muted, fontSize: 12.5)),
          const SizedBox(height: 12),
          _playersNow(),
          const HFSection('Today'),
          _weatherRow(),
          const HFSection('Court health'),
          _healthTiles(),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _directions,
                child: const Text('Go now'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => state.toggleSaved(court),
                child: Text(saved ? 'Saved' : 'Save'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextButton.icon(
                onPressed: () {
                  state.select(court);
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const BusyScreen(standalone: true),
                  ));
                },
                icon: const Icon(Icons.bar_chart, size: 18),
                label: const Text('When to play'),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                onPressed: () {
                  state.select(court);
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const ReportScreen(standalone: true),
                  ));
                },
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: const Text('Report'),
              ),
            ),
          ]),
          if (court.source == CourtSource.osm)
            const HFMissingData(
              'Found automatically in OpenStreetMap. Players can fix '
              'details at openstreetmap.org.',
            ),
        ],
      ),
    );
  }

  Widget _playersNow() {
    return FutureBuilder<int?>(
      future: _players,
      builder: (_, s) {
        final known =
            s.connectionState == ConnectionState.done && s.data != null;
        final int n = s.data ?? 0;
        return HFBox(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            SizedBox(
              width: 64,
              height: 64,
              child: Stack(alignment: Alignment.center, children: [
                CircularProgressIndicator(
                  value: known ? n.clamp(0, 10) / 10 : 0.0,
                  strokeWidth: 7,
                  backgroundColor: HF.line,
                  color: HF.green,
                ),
                Text(
                  known ? '$n' : '–',
                  style: const TextStyle(
                      color: HF.ink, fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Players here now',
                      style: TextStyle(color: HF.muted, fontSize: 11.5)),
                  const SizedBox(height: 3),
                  Text(
                    !known
                        ? (court.isUserAdded
                            ? 'No check-in data yet'
                            : 'No check-ins on this court yet')
                        : (n == 0
                            ? 'Quiet, you can get a run'
                            : '$n checked in the last 2 hours'),
                    style: TextStyle(
                      color: known && n == 0 ? HF.green : HF.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  if (court.isUserAdded)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              vertical: 6, horizontal: 12),
                          textStyle: const TextStyle(fontSize: 13),
                        ),
                        onPressed: _busy ? null : _toggleCheckIn,
                        child: Text(_myCheckIn == null ? 'I\'m here' : 'I left'),
                      ),
                    )
                  else
                    const Text(
                      'Check-ins come to map courts in a later update.',
                      style: TextStyle(color: HF.muted, fontSize: 12),
                    ),
                ],
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _weatherRow() {
    return FutureBuilder<CourtWeather>(
      future: _weather,
      builder: (_, s) {
        if (s.hasError) {
          return const HFMissingData('Weather isn\'t available right now.');
        }
        if (!s.hasData) {
          return const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final w = s.data!;
        final hours = w.hours.length > 1 ? w.hours.sublist(1) : w.hours;
        final picks = <HourWeather>[
          for (var i = 0; i < hours.length && i < 9; i += 3) hours[i],
        ];
        return Row(children: [
          Expanded(child: _weatherBox('Now', w.nowTempF, describeCode(w.nowCode), false)),
          for (final h in picks) ...[
            const SizedBox(width: 6),
            Expanded(
              child: _weatherBox(
                hourLabel(h.time),
                h.tempF,
                h.isWet ? 'Rain ${h.rainChance ?? ''}%' : describeCode(h.code),
                h.isWet,
              ),
            ),
          ],
        ]);
      },
    );
  }

  Widget _weatherBox(String label, double temp, String note, bool wet) {
    return HFBox(
      borderColor: wet ? HF.blue : HF.line,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Column(children: [
        Text(label, style: const TextStyle(color: HF.muted, fontSize: 11)),
        const SizedBox(height: 3),
        Text('${temp.round()}°',
            style: const TextStyle(
                color: HF.ink, fontWeight: FontWeight.w700, fontSize: 15)),
        Text(
          note,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: wet ? HF.blue : HF.muted, fontSize: 11),
        ),
      ]),
    );
  }

  Widget _healthTiles() {
    return FutureBuilder<List<CourtReport>>(
      future: _reports,
      builder: (_, s) {
        final reports = s.data ?? const <CourtReport>[];
        bool reported(String key) => reports.any((r) => r.issue == key);
        final latest = reports.isNotEmpty ? reports.first : null;
        final allGood = latest?.issue == 'all_good';

        (String, Color) fromReports(String issueKey, String bad) {
          if (reports.isEmpty) return ('No reports', HF.muted);
          if (allGood) return ('Good', HF.green);
          if (reported(issueKey)) return (bad, HF.yellow);
          return ('Good', HF.green);
        }

        final rims = fromReports('rim_broken', 'Broken');
        final nets = fromReports('no_nets', 'Missing');
        final surface = reported('bad_surface') && !allGood
            ? ('Damaged', HF.yellow)
            : (court.surface != null
                ? (_titleCase(court.surface!), HF.ink)
                : fromReports('bad_surface', 'Damaged'));
        final lights = court.hasLights == null
            ? ('Unknown', HF.muted)
            : (court.hasLights! ? ('Yes', HF.green) : ('None', HF.muted));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: _tile(Icons.sports_basketball, 'Rims', rims)),
              const SizedBox(width: 6),
              Expanded(child: _tile(Icons.grid_on, 'Nets', nets)),
              const SizedBox(width: 6),
              Expanded(child: _tile(Icons.crop_landscape, 'Surface', surface)),
              const SizedBox(width: 6),
              Expanded(child: _tile(Icons.wb_sunny_outlined, 'Lights', lights)),
            ]),
            const SizedBox(height: 8),
            Text(
              latest == null
                  ? 'No player reports yet. Be the first to report how this '
                      'court looks.'
                  : 'Updated ${_ago(latest.at)} by players '
                      '(${reports.length} ${reports.length == 1 ? 'report' : 'reports'})',
              style: const TextStyle(color: HF.muted, fontSize: 12.5),
            ),
            if (reported('construction') && !allGood)
              const HFMissingData('A player reported construction here.'),
            if (reported('court_gone') && !allGood)
              const HFMissingData('A player reported this court is gone.'),
          ],
        );
      },
    );
  }

  Widget _tile(IconData icon, String label, (String, Color) value) {
    return HFBox(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      child: Column(children: [
        Icon(icon, size: 18, color: HF.muted),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: HF.ink, fontSize: 11)),
        Text(
          value.$1,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: value.$2, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ]),
    );
  }

  static String _titleCase(String s) => s.isEmpty
      ? s
      : s[0].toUpperCase() + s.substring(1).replaceAll('_', ' ');

  static String _ago(DateTime? t) {
    if (t == null) return 'recently';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes.clamp(1, 59)} min ago';
    if (d.inHours < 24) return '${d.inHours} hr ago';
    final days = d.inDays;
    return days == 1 ? '1 day ago' : '$days days ago';
  }
}

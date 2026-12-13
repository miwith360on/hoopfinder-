import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/court.dart';
import '../services/weather.dart';
import '../theme.dart';

/// The "When to play" screen from the concept art.
///
/// The busy forecast needs a history of player check-ins, which doesn't
/// exist yet, so the busy charts are laid out but empty and say so. The
/// rain and dry-hours parts use real weather.
class BusyScreen extends StatelessWidget {
  const BusyScreen({super.key, this.standalone = false});

  /// True when pushed from a court page (shows a back button).
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final court = state.selected ??
        (state.saved.isNotEmpty ? state.saved.first : null);
    return Scaffold(
      appBar: standalone ? AppBar() : null,
      body: SafeArea(
        child: court == null
            ? _PickACourt(onFind: () => state.setTab(0))
            : _BusyBody(key: ValueKey(court.id), court: court),
      ),
    );
  }
}

class _PickACourt extends StatelessWidget {
  const _PickACourt({required this.onFind});
  final VoidCallback onFind;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.sports_basketball, size: 48, color: HF.orange),
        const SizedBox(height: 12),
        const Text(
          'Pick a court on the map first',
          style: TextStyle(
              color: HF.ink, fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: onFind, child: const Text('  Find a court  ')),
      ]),
    );
  }
}

class _BusyBody extends StatefulWidget {
  const _BusyBody({super.key, required this.court});
  final Court court;

  @override
  State<_BusyBody> createState() => _BusyBodyState();
}

class _BusyBodyState extends State<_BusyBody> {
  Future<CourtWeather>? _weather;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _weather ??= AppScope.read(context).weather.forecast(widget.court.location);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.court;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        const Text('When to play',
            style: TextStyle(
                color: HF.ink, fontSize: 22, fontWeight: FontWeight.w700)),
        Text('${c.name} · ${c.typeLabel}',
            style: const TextStyle(color: HF.muted, fontSize: 12.5)),
        const SizedBox(height: 12),
        FutureBuilder<CourtWeather>(
          future: _weather,
          builder: (_, s) => HFStat(
            label: c.isIndoor ? 'Weather outside' : 'Dry hours today',
            value: !s.hasData
                ? (s.hasError ? 'Weather unavailable' : '…')
                : _dryWindow(s.data!, c.isIndoor),
            valueColor: HF.green,
          ),
        ),
        const HFSection('Today, hour by hour'),
        _GhostBars(weather: _weather),
        const HFMissingData(
          'The busy forecast learns from player check-ins. It shows up '
          'here once players have checked in at this court for a few weeks. '
          'Blue bars show the chance of rain.',
        ),
        const HFSection('This week'),
        for (final day in _nextDays())
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: HF.line)),
            ),
            child: Row(children: [
              Text(day, style: const TextStyle(color: HF.ink, fontSize: 13)),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Not enough check-ins yet',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: HF.muted, fontSize: 13)),
              ),
            ]),
          ),
        const HFSection('Best months to play here'),
        Row(children: [
          for (final m in 'JFMAMJJASOND'.split(''))
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(children: [
                  Container(
                    height: 22,
                    decoration: BoxDecoration(
                      border: Border.all(color: HF.ghost),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(m,
                      style: const TextStyle(color: HF.muted, fontSize: 10)),
                ]),
              ),
            ),
        ]),
        const HFMissingData(
          'Monthly patterns need a season of check-ins at this court.',
        ),
      ],
    );
  }

  static List<String> _nextDays() {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final now = DateTime.now();
    return [
      for (var i = 0; i < 4; i++)
        i == 0
            ? 'Today, ${names[now.weekday - 1]}'
            : names[now.add(Duration(days: i)).weekday - 1],
    ];
  }

  static String _dryWindow(CourtWeather w, bool indoor) {
    if (indoor) return w.nowLabel;
    final today = w.hours.where((h) => h.time.day == w.hours.first.time.day);
    final dry = today.where((h) => !h.isWet).toList();
    if (dry.isEmpty) return 'Rain most of the day';
    if (dry.length == today.length) return 'Dry the rest of today';
    // Longest dry run today.
    var bestStart = 0, bestLen = 0, start = 0, len = 0;
    final list = today.toList();
    for (var i = 0; i < list.length; i++) {
      if (!list[i].isWet) {
        if (len == 0) start = i;
        len++;
        if (len > bestLen) {
          bestLen = len;
          bestStart = start;
        }
      } else {
        len = 0;
      }
    }
    final from = list[bestStart].time;
    final to = list[bestStart + bestLen - 1].time.add(const Duration(hours: 1));
    return '${hourLabel(from)} to ${hourLabel(to)} · dry';
  }
}

/// Hour-by-hour chart: grey placeholder busy bars, real rain chance in blue.
class _GhostBars extends StatelessWidget {
  const _GhostBars({required this.weather});
  final Future<CourtWeather>? weather;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CourtWeather>(
      future: weather,
      builder: (_, s) {
        final hours = (s.data?.hours ?? const <HourWeather>[]).take(12).toList();
        return SizedBox(
          height: 120,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 12; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Stack(alignment: Alignment.bottomCenter, children: [
                          Container(
                            height: 80,
                            decoration: BoxDecoration(
                              border: Border.all(color: HF.ghost),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          if (i < hours.length && hours[i].rainChance != null)
                            Container(
                              height: 80 * hours[i].rainChance! / 100,
                              decoration: BoxDecoration(
                                color: HF.blue.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 4),
                        Text(
                          i < hours.length && i % 3 == 0
                              ? (i == 0 ? 'now' : _short(hours[i].time))
                              : '',
                          style: TextStyle(
                            fontSize: 10,
                            color: i == 0 ? HF.blue : HF.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  static String _short(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h${t.hour < 12 ? 'a' : 'p'}';
  }
}

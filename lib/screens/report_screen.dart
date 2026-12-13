import 'package:flutter/material.dart';

import '../app_state.dart';
import '../services/player_data.dart';
import '../theme.dart';

/// Screen D from the concept art: report a court's condition and crowd.
/// Reports go to the `court_reports` table (see supabase/court_reports.sql)
/// and show up on the court page's health tiles.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, this.standalone = false});
  final bool standalone;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String? _issue;
  String? _crowd;
  final _note = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final state = AppScope.read(context);
    final court = state.selected;
    if (court == null || _issue == null) return;
    setState(() => _sending = true);
    try {
      await state.playerData.sendReport(
        court: court,
        issue: _issue!,
        crowd: _crowd,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _issue = null;
        _crowd = null;
        _note.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Report sent. Thanks for keeping courts up to date!'),
      ));
      if (widget.standalone) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Reports aren\'t switched on yet, so this one '
            'wasn\'t saved.'),
      ));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final court = state.selected;
    return Scaffold(
      appBar: widget.standalone ? AppBar() : null,
      body: SafeArea(
        child: court == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.flag_outlined,
                        size: 48, color: HF.orange),
                    const SizedBox(height: 12),
                    const Text('Tap a court on the map to report it',
                        style: TextStyle(
                            color: HF.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => state.setTab(0),
                      child: const Text('  Find a court  '),
                    ),
                  ]),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  const Text('Report a court',
                      style: TextStyle(
                          color: HF.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w700)),
                  Text(court.name,
                      style: const TextStyle(color: HF.muted, fontSize: 12.5)),
                  const HFSection('What\'s going on?'),
                  GridView(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      mainAxisExtent: 76,
                    ),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (final i in ReportIssue.all)
                        GestureDetector(
                          onTap: () => setState(() => _issue = i.key),
                          child: HFBox(
                            borderColor:
                                _issue == i.key ? HF.orange : HF.line,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(i.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: HF.ink,
                                        fontWeight: FontWeight.w700)),
                                Text(i.hint,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: HF.muted, fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const HFSection('How many people are playing?'),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final c in crowdChoices)
                      ChoiceChip(
                        label: Text(c),
                        selected: _crowd == c,
                        onSelected: (on) =>
                            setState(() => _crowd = on ? c : null),
                      ),
                  ]),
                  const HFSection('Anything else? (optional)'),
                  TextField(
                    controller: _note,
                    maxLines: 2,
                    maxLength: 200,
                    style: const TextStyle(color: HF.ink),
                    decoration: InputDecoration(
                      hintText: 'Like "east rim is bent"',
                      hintStyle: const TextStyle(color: HF.muted),
                      filled: true,
                      fillColor: HF.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: HF.line),
                      ),
                    ),
                  ),
                  const HFSection('Add a photo'),
                  const HFMissingData(
                    'Photo uploads need a storage bucket, which isn\'t set '
                    'up yet. Coming in a later update.',
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _issue == null || _sending ? null : _send,
                    child: Text(_sending ? 'Sending…' : 'Send report'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Reports from players keep every court up to date.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: HF.muted, fontSize: 12.5),
                  ),
                ],
              ),
      ),
    );
  }
}

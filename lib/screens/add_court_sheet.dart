import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../app_state.dart';
import '../theme.dart';

/// Lets a player add a court the map is missing (press and hold the map).
/// Returns true when the court was saved.
Future<bool?> showAddCourtSheet(BuildContext context, LatLng point) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: HF.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => AppScope(
      state: AppScope.read(context),
      child: _AddCourtForm(point: point),
    ),
  );
}

class _AddCourtForm extends StatefulWidget {
  const _AddCourtForm({required this.point});
  final LatLng point;

  @override
  State<_AddCourtForm> createState() => _AddCourtFormState();
}

class _AddCourtFormState extends State<_AddCourtForm> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  bool _indoor = false;
  bool _lights = false;
  bool _restrooms = false;
  bool _water = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the court a name.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppScope.read(context).playerData.addCourt(
            name: name,
            lat: widget.point.latitude,
            lng: widget.point.longitude,
            isIndoor: _indoor,
            description: _desc.text.trim(),
            hasLights: _lights,
            hasRestrooms: _restrooms,
            hasWaterFountain: _water,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Couldn\'t save the court right now. Try again later.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    InputDecoration field(String label) => InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: HF.muted),
          filled: true,
          fillColor: HF.card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: HF.line),
          ),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Add a court here',
                style: TextStyle(
                    color: HF.ink, fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              style: const TextStyle(color: HF.ink),
              decoration: field('Court name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _desc,
              style: const TextStyle(color: HF.ink),
              decoration: field('Description (optional)'),
            ),
            const SizedBox(height: 10),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Outdoor')),
                ButtonSegment(value: true, label: Text('Indoor')),
              ],
              selected: {_indoor},
              onSelectionChanged: (s) => setState(() => _indoor = s.first),
            ),
            SwitchListTile(
              title: const Text('Lights', style: TextStyle(color: HF.ink)),
              value: _lights,
              onChanged: (v) => setState(() => _lights = v),
            ),
            SwitchListTile(
              title: const Text('Restrooms', style: TextStyle(color: HF.ink)),
              value: _restrooms,
              onChanged: (v) => setState(() => _restrooms = v),
            ),
            SwitchListTile(
              title:
                  const Text('Water fountain', style: TextStyle(color: HF.ink)),
              value: _water,
              onChanged: (v) => setState(() => _water = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: HF.red)),
              ),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Add court'),
            ),
          ],
        ),
      ),
    );
  }
}

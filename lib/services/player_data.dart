import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/court.dart';

/// Player-made data in Supabase: added courts, check-ins and court reports.
///
/// Every call fails soft: if the Supabase project is paused or a table
/// doesn't exist yet, the app keeps working with OpenStreetMap courts.
class PlayerData {
  SupabaseClient? get _db {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Stream<List<Court>> userCourts() {
    final db = _db;
    if (db == null) return const Stream.empty();
    return db.from('courts').stream(primaryKey: ['id']).map(
          (rows) => rows.map(Court.fromSupabase).toList(),
        );
  }

  Future<void> addCourt({
    required String name,
    required double lat,
    required double lng,
    required bool isIndoor,
    required String description,
    required bool hasLights,
    required bool hasRestrooms,
    required bool hasWaterFountain,
  }) async {
    final db = _db;
    if (db == null) throw StateError('Court database is offline');
    await db.from('courts').insert({
      'name': name,
      'lat': lat,
      'lng': lng,
      'isIndoor': isIndoor,
      'description': description,
      'isBusy': false,
      'hasLights': hasLights,
      'hasRestrooms': hasRestrooms,
      'hasWaterFountain': hasWaterFountain,
    });
  }

  Future<void> removeCourt(Court court) async {
    final db = _db;
    if (db == null || court.dbId == null) return;
    await db.from('courts').delete().eq('id', court.dbId!);
  }

  /// Players checked in during the last 2 hours. Null when unknown
  /// (OpenStreetMap courts, or the check-in table can't be read).
  Future<int?> playersHereNow(Court court) async {
    final db = _db;
    if (db == null || court.dbId == null) return null;
    try {
      final since = DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 2))
          .toIso8601String();
      final rows = await db
          .from('court_checkins')
          .select('court_id')
          .eq('court_id', court.dbId!)
          .gte('created_at', since);
      return rows.length;
    } catch (_) {
      return null;
    }
  }

  /// Returns the new check-in's id so the player can check out of it.
  Future<Object?> checkIn(Court court) async {
    final db = _db;
    if (db == null || court.dbId == null) {
      throw StateError('Check-ins work on player-added courts for now');
    }
    final row = await db
        .from('court_checkins')
        .insert({'court_id': court.dbId})
        .select()
        .single();
    return row['id'];
  }

  Future<void> checkOut(Object checkInId) async {
    final db = _db;
    if (db == null) return;
    await db.from('court_checkins').delete().eq('id', checkInId);
  }

  /// Sends a court report. Needs the `court_reports` table from
  /// supabase/court_reports.sql.
  Future<void> sendReport({
    required Court court,
    required String issue,
    String? crowd,
    String? note,
  }) async {
    final db = _db;
    if (db == null) throw StateError('Court database is offline');
    await db.from('court_reports').insert({
      'court_key': court.id,
      'court_name': court.name,
      'lat': court.location.latitude,
      'lng': court.location.longitude,
      'issue': issue,
      'crowd': crowd,
      'note': note,
    });
  }

  /// Latest reports for a court, newest first. Empty if none or if the
  /// reports table isn't set up yet.
  Future<List<CourtReport>> reports(Court court) async {
    final db = _db;
    if (db == null) return const [];
    try {
      final rows = await db
          .from('court_reports')
          .select('issue, crowd, created_at')
          .eq('court_key', court.id)
          .order('created_at', ascending: false)
          .limit(10);
      return rows.map(CourtReport.fromRow).toList();
    } catch (_) {
      return const [];
    }
  }
}

class CourtReport {
  CourtReport(this.issue, this.crowd, this.at);

  final String issue;
  final String? crowd;
  final DateTime? at;

  factory CourtReport.fromRow(Map<String, dynamic> r) => CourtReport(
        '${r['issue']}',
        r['crowd'] as String?,
        DateTime.tryParse('${r['created_at']}')?.toLocal(),
      );
}

/// Report choices from the concept art (screen D).
class ReportIssue {
  const ReportIssue(this.key, this.title, this.hint, {this.isGood = false});

  final String key;
  final String title;
  final String hint;
  final bool isGood;

  static const all = [
    ReportIssue('rim_broken', 'Rim broken', 'Bent or missing'),
    ReportIssue('no_nets', 'No nets', 'Torn or gone'),
    ReportIssue('bad_surface', 'Bad surface', 'Cracks, water'),
    ReportIssue('construction', 'Construction', 'Fenced off'),
    ReportIssue('court_gone', 'Court gone', 'Removed'),
    ReportIssue('all_good', 'All good', 'Ready to play', isGood: true),
  ];

  static ReportIssue? byKey(String key) {
    for (final i in all) {
      if (i.key == key) return i;
    }
    return null;
  }
}

const crowdChoices = ['Empty', 'A few', 'Full games', 'Waiting list'];

import 'dart:convert';
import 'models.dart';

// ---------------------------------------------------------------------------
// The backup file is plain JSON with everything in it: exercises, routines and
// workouts. Nothing here touches the phone, so it can be tested on its own.
// ---------------------------------------------------------------------------

const backupFormat = 1;

/// Everything the app stores.
class AppData {
  final List<Exercise> exercises;
  final List<Routine> routines;
  final List<Session> sessions;
  AppData(this.exercises, this.routines, this.sessions);

  Map<String, dynamic> toJson() => {
        'exercises': exercises.map((e) => e.toJson()).toList(),
        'routines': routines.map((e) => e.toJson()).toList(),
        'sessions': sessions.map((e) => e.toJson()).toList(),
      };

  factory AppData.fromJson(Map<String, dynamic> j) {
    final data = AppData(
      (j['exercises'] as List).map((e) => Exercise.fromJson(e)).toList(),
      (j['routines'] as List).map((e) => Routine.fromJson(e)).toList(),
      (j['sessions'] as List).map((e) => Session.fromJson(e)).toList(),
    );
    // A routine or workout must never point at an exercise that isn't there.
    final known = {for (final e in data.exercises) e.id};
    for (final id in [
      for (final r in data.routines)
        for (final i in r.items) i.exerciseId,
      for (final s in data.sessions)
        for (final i in s.items) i.exerciseId,
    ]) {
      if (known.add(id)) {
        data.exercises
            .add(Exercise(id: id, name: id.replaceAll('_', ' ').trim(), category: 'Other', type: ExType.weighted));
      }
    }
    return data;
  }
}

class Backup {
  final AppData data;
  final DateTime savedAt;
  Backup(this.data, this.savedAt);
}

String writeBackup(AppData data, DateTime now) => jsonEncode({
      'app': 'vires',
      'format': backupFormat,
      'savedAt': now.toIso8601String(),
      'data': data.toJson(),
    });

/// Reads a backup file completely before anything is replaced.
/// Throws a [FormatException] with a message you can show.
Backup readBackup(String text) {
  Object? j;
  try {
    j = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
  } catch (_) {
    throw const FormatException('This is not a Vires backup file.');
  }
  if (j is! Map<String, dynamic> || j['app'] != 'vires' || j['data'] is! Map<String, dynamic>) {
    throw const FormatException('This is not a Vires backup file.');
  }
  final format = j['format'];
  if (format is! int || format > backupFormat) {
    throw const FormatException('This backup comes from a newer version of Vires. Update the app first.');
  }
  try {
    return Backup(AppData.fromJson(j['data']), DateTime.parse(j['savedAt']));
  } catch (_) {
    throw const FormatException('This backup file is damaged, so nothing was changed.');
  }
}

String two(int n) => n.toString().padLeft(2, '0');
String dayStamp(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

/// One line per set, for a spreadsheet.
String writeCsv(AppData data) {
  final byId = {for (final e in data.exercises) e.id: e};
  final rows = <List<Object>>[
    ['Date', 'Session', 'Exercise', 'Category', 'Set', 'Done', 'Weight kg', 'Reps', 'Seconds', 'Km', 'Metres'],
  ];
  final sessions = [...data.sessions]..sort((a, b) => a.date.compareTo(b.date));
  for (final s in sessions) {
    for (final it in s.items) {
      final e = byId[it.exerciseId];
      for (var i = 0; i < it.sets.length; i++) {
        final l = it.sets[i];
        rows.add([
          dayStamp(s.date), s.name, e?.name ?? it.exerciseId, e?.category ?? '', i + 1, l.done ? 'yes' : 'no', //
          fmt(l.weight), l.reps, l.secs, fmt(l.km), fmt(l.meters),
        ]);
      }
    }
  }
  String cell(Object v) {
    final t = '$v';
    return t.contains(RegExp('[",\n\r]')) ? '"${t.replaceAll('"', '""')}"' : t;
  }

  // the first character tells spreadsheet apps that the text is UTF-8
  return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
}

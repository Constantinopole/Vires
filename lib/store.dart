import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'backup.dart';
import 'models.dart';

final store = Store();

// ---------------------------------------------------------------------------
// Exercise library: (name, category, type). Add or edit lines freely.
// ---------------------------------------------------------------------------
const _w = ExType.weighted, _b = ExType.bodyweight, _p = ExType.bodyweightPlus;
const _t = ExType.timed, _c = ExType.cardio, _k = ExType.carry;

const _library = <(String, String, ExType)>[
  // Chest
  ('Bench Press', 'Chest', _w), ('Incline Bench Press', 'Chest', _w), ('Dumbbell Bench Press', 'Chest', _w),
  ('Incline Dumbbell Press', 'Chest', _w), ('Chest Press Machine', 'Chest', _w), ('Chest Fly', 'Chest', _w),
  ('Cable Crossover', 'Chest', _w), ('Push-ups', 'Chest', _b), ('Dips', 'Chest', _p),
  // Back
  ('Pull-ups', 'Back', _p), ('Chin-ups', 'Back', _p), ('Lat Pulldown', 'Back', _w),
  ('Seated Cable Row', 'Back', _w), ('Barbell Row', 'Back', _w), ('One-Arm Dumbbell Row', 'Back', _w),
  ('T-Bar Row', 'Back', _w), ('Deadlift', 'Back', _w), ('Face Pull', 'Back', _w),
  ('Back Extension', 'Back', _b), ('Dead Hang', 'Back', _t),
  // Shoulders
  ('Overhead Press', 'Shoulders', _w), ('Dumbbell Shoulder Press', 'Shoulders', _w), ('Arnold Press', 'Shoulders', _w),
  ('Lateral Raise', 'Shoulders', _w), ('Front Raise', 'Shoulders', _w), ('Rear Delt Fly', 'Shoulders', _w),
  ('Shrugs', 'Shoulders', _w), ('Upright Row', 'Shoulders', _w), ('Shoulder Wall Slides', 'Shoulders', _b),
  // Arms
  ('Barbell Curl', 'Arms', _w), ('Dumbbell Curl', 'Arms', _w), ('Hammer Curl', 'Arms', _w),
  ('Preacher Curl', 'Arms', _w), ('Triceps Pushdown', 'Arms', _w), ('Skull Crusher', 'Arms', _w),
  ('Overhead Triceps Extension', 'Arms', _w), ('Close-Grip Bench Press', 'Arms', _w), ('Bench Dips', 'Arms', _b),
  // Legs
  ('Back Squat', 'Legs', _w), ('Front Squat', 'Legs', _w), ('Goblet Squat', 'Legs', _w), ('Leg Press', 'Legs', _w),
  ('Bulgarian Split Squat', 'Legs', _p), ('Lunges', 'Legs', _p), ('Step-ups', 'Legs', _p),
  ('Romanian Deadlift', 'Legs', _w), ('Hip Thrust', 'Legs', _w), ('Seated Leg Curl', 'Legs', _w),
  ('Lying Leg Curl', 'Legs', _w), ('Leg Extension', 'Legs', _w), ('Standing Calf Raises', 'Legs', _p),
  ('Seated Calf Raise', 'Legs', _w), ("Farmer's Carry", 'Legs', _k),
  // Core
  ('Plank', 'Core', _t), ('Side Plank', 'Core', _t), ('Dead Bug', 'Core', _b), ('Crunches', 'Core', _b),
  ('Hanging Leg Raise', 'Core', _b), ('Cable Crunch', 'Core', _w), ('Russian Twist', 'Core', _p),
  ('Ab Wheel Rollout', 'Core', _b), ('Bird Dog', 'Core', _b),
  // Kettlebell
  ('Kettlebell Swing', 'Kettlebell', _w), ('One-Arm Kettlebell Swing', 'Kettlebell', _w),
  ('Kettlebell Clean', 'Kettlebell', _w), ('Kettlebell Snatch', 'Kettlebell', _w),
  ('Kettlebell High Pull', 'Kettlebell', _w), ('Kettlebell Deadlift', 'Kettlebell', _w),
  ('Kettlebell Single-Leg Deadlift', 'Kettlebell', _w), ('Kettlebell Press', 'Kettlebell', _w),
  ('Kettlebell Push Press', 'Kettlebell', _w), ('Kettlebell Clean and Press', 'Kettlebell', _w),
  ('Kettlebell Clean and Jerk', 'Kettlebell', _w), ('Kettlebell Thruster', 'Kettlebell', _w),
  ('Turkish Get-Up', 'Kettlebell', _w), ('Kettlebell Windmill', 'Kettlebell', _w),
  ('Kettlebell Halo', 'Kettlebell', _w), ('Kettlebell Front Squat', 'Kettlebell', _w),
  ('Kettlebell Row', 'Kettlebell', _w), ('Kettlebell Renegade Row', 'Kettlebell', _w),
  ('Suitcase Carry', 'Kettlebell', _k), ('Kettlebell Rack Carry', 'Kettlebell', _k),
  ('Kettlebell Overhead Carry', 'Kettlebell', _k),
  // Cardio
  ('Stationary Bike', 'Cardio', _c), ('Elliptical', 'Cardio', _c), ('Incline Treadmill Walk', 'Cardio', _c),
  ('Treadmill Run', 'Cardio', _c), ('Rowing Machine', 'Cardio', _c), ('Swimming', 'Cardio', _c),
  ('Cycling Outdoors', 'Cardio', _c), ('Brisk Walking', 'Cardio', _c), ('Jump Rope', 'Cardio', _c),
  // Mobility
  ('Ankle Rocks', 'Mobility', _b), ('Hip Flexor Stretch', 'Mobility', _t), ('Thoracic Rotations', 'Mobility', _b),
  ('Supported Deep Squat Hold', 'Mobility', _t),
];

const _bigStep = {'Back Squat', 'Front Squat', 'Deadlift', 'Leg Press', 'Hip Thrust', 'Romanian Deadlift'};
const _smallStep = {
  'Lateral Raise', 'Front Raise', 'Rear Delt Fly', 'Dumbbell Curl', 'Hammer Curl',
  'Preacher Curl', 'Face Pull', 'Overhead Triceps Extension', 'Triceps Pushdown',
};

List<Exercise> _seedExercises() => [
      for (final (name, cat, type) in _library)
        Exercise(
          id: slug(name),
          name: name,
          category: cat,
          type: type,
          // kettlebells usually go up 4 kg at a time
          step: cat == 'Kettlebell' ? 4 : (_bigStep.contains(name) ? 5 : (_smallStep.contains(name) ? 1.25 : 2.5)),
        ),
    ];

final _libraryIds = {for (final (name, _, _) in _library) slug(name)};

/// True for exercises that come with the app. The rest are yours, and you can rename or delete them.
bool isBuiltIn(Exercise e) => _libraryIds.contains(e.id);

// ---------------------------------------------------------------------------
// Your program (Monday, Tuesday, Thursday, Friday) as ready-made routines.
// RoutineItem(exercise, sets, reps:, weight: kg, secs: seconds)
// ---------------------------------------------------------------------------
RoutineItem _r(String name, int sets,
        {int reps = 0, double weight = 0, int secs = 0, double meters = 0, int? rest}) =>
    RoutineItem(slug(name), sets, reps: reps, weight: weight, secs: secs, meters: meters, rest: rest);

List<Routine> _seedRoutines() => [
      Routine(id: 'mon', name: 'Monday: Upper body', items: [
        _r('Pull-ups', 3, reps: 6),
        _r('Dips', 3, reps: 8),
        _r('Overhead Press', 3, reps: 6, weight: 30),
        _r('Seated Cable Row', 2, reps: 10, weight: 35),
        _r('Push-ups', 2, reps: 15),
        _r('Dead Hang', 2, secs: 30),
      ]),
      Routine(id: 'tue', name: 'Tuesday: Lower body', items: [
        _r('Back Squat', 3, reps: 5, weight: 60),
        _r('Bulgarian Split Squat', 2, reps: 6),
        _r('Seated Leg Curl', 2, reps: 10),
        _r('Standing Calf Raises', 2, reps: 12),
        _r('Dead Bug', 2, reps: 8),
        _r('Stationary Bike', 1, secs: 15 * 60),
      ]),
      Routine(id: 'thu', name: 'Thursday: Athleticism', items: [
        _r('Chin-ups', 3, reps: 6),
        _r('Dips', 2, reps: 10, rest: 90),
        _r('Step-ups', 2, reps: 8),
        _r('One-Arm Dumbbell Row', 2, reps: 10, weight: 12),
        _r("Farmer's Carry", 3, meters: 30, weight: 16),
        _r('Side Plank', 2, secs: 30),
      ]),
      Routine(id: 'fri', name: 'Friday: Cardio and mobility', items: [
        _r('Stationary Bike', 1, secs: 30 * 60),
        _r('Ankle Rocks', 2, reps: 10),
        _r('Hip Flexor Stretch', 2, secs: 30),
        _r('Thoracic Rotations', 2, reps: 8),
        _r('Shoulder Wall Slides', 2, reps: 10),
        _r('Supported Deep Squat Hold', 2, secs: 20),
      ]),
      ..._kettlebellRoutines(),
    ];

/// For one-arm lifts, the reps are for each side.
List<Routine> _kettlebellRoutines() => [
      Routine(id: 'kb_swings', name: 'Kettlebell: Swings and get-ups', items: [
        _r('Kettlebell Halo', 2, reps: 8, weight: 8),
        _r('Kettlebell Swing', 10, reps: 10, weight: 16),
        _r('Turkish Get-Up', 5, reps: 1, weight: 12),
      ]),
      Routine(id: 'kb_full', name: 'Kettlebell: Full body', items: [
        _r('Kettlebell Clean and Press', 4, reps: 5, weight: 16),
        _r('Kettlebell Front Squat', 4, reps: 8, weight: 16),
        _r('Kettlebell Row', 3, reps: 10, weight: 16),
        _r('One-Arm Kettlebell Swing', 4, reps: 10, weight: 16),
        _r('Suitcase Carry', 3, meters: 30, weight: 16),
      ]),
      Routine(id: 'kb_cond', name: 'Kettlebell: Conditioning', items: [
        _r('Kettlebell Snatch', 5, reps: 5, weight: 12),
        _r('Kettlebell Thruster', 4, reps: 8, weight: 12),
        _r('Kettlebell High Pull', 4, reps: 10, weight: 12),
        _r('Kettlebell Renegade Row', 3, reps: 6, weight: 12),
        _r('Kettlebell Rack Carry', 3, meters: 30, weight: 16),
      ]),
    ];

const _seedVersion = 3;

class Store extends ChangeNotifier {
  List<Exercise> exercises = [];
  List<Routine> routines = [];
  List<Session> sessions = [];
  late SharedPreferences _prefs;

  /// True when the saved data could not be read at start. A copy is kept on the phone.
  bool damaged = false;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    damaged = false;
    final raw = _prefs.getString('data');
    if (raw != null) {
      try {
        _use(AppData.fromJson(jsonDecode(raw)));
      } catch (_) {
        await _prefs.setString('data_damaged', raw);
        damaged = true;
      }
    }
    if (raw == null || damaged) {
      _use(AppData(_seedExercises(), _seedRoutines(), []));
      _prefs.setInt('seedVersion', _seedVersion);
      save();
      return;
    }
    final seeded = _prefs.getInt('seedVersion') ?? 1;
    if (seeded < _seedVersion) {
      if (seeded < 2) _migrateV2();
      _migrateV3();
      _prefs.setInt('seedVersion', _seedVersion);
      save();
    }
  }

  AppData get data => AppData(exercises, routines, sessions);

  void _use(AppData d) {
    exercises = d.exercises;
    routines = d.routines;
    sessions = d.sessions;
  }

  // ---- backup ----

  /// Replaces everything with the backup. What was there before is kept for [undoRestore].
  Future<void> restore(Backup b) async {
    await _prefs.setString('data_before_restore', jsonEncode(data.toJson()));
    _use(b.data);
    save();
  }

  bool get canUndoRestore => _prefs.containsKey('data_before_restore');

  Future<void> undoRestore() async {
    final raw = _prefs.getString('data_before_restore');
    if (raw == null) return;
    _use(AppData.fromJson(jsonDecode(raw)));
    save();
    await _prefs.remove('data_before_restore');
    notifyListeners();
  }

  String? setting(String key) => _prefs.getString('set_$key');
  Future<void> setSetting(String key, String? value) async {
    value == null ? await _prefs.remove('set_$key') : await _prefs.setString('set_$key', value);
    notifyListeners();
  }

  /// Goes up with every change, so the automatic backup knows when there is something new.
  int changes = 0;

  /// Version 2: Farmer's Carry becomes weight + distance, and the four program
  /// routines use the top of each range.
  void _migrateV2() {
    final i = exercises.indexWhere((e) => e.id == 'farmer_s_carry');
    if (i >= 0 && exercises[i].type != ExType.carry) {
      final old = exercises[i];
      exercises[i] = Exercise(id: old.id, name: old.name, category: old.category, type: ExType.carry, step: old.step);
    }
    // sets that already have metres typed into the reps field
    for (final s in sessions) {
      for (final it in s.items) {
        if (it.exerciseId != 'farmer_s_carry') continue;
        for (final l in it.sets) {
          if (l.meters == 0 && l.reps > 0) {
            l.meters = l.reps.toDouble();
            l.reps = 0;
          }
        }
      }
    }
    const programIds = {'mon', 'tue', 'thu', 'fri'};
    routines.removeWhere((r) => programIds.contains(r.id));
    routines.insertAll(0, _seedRoutines());
  }

  /// Version 3: adds the kettlebell exercises and routines. Nothing of yours is changed.
  void _migrateV3() {
    final have = {for (final e in exercises) e.id};
    exercises.addAll(_seedExercises().where((e) => !have.contains(e.id)));
    final haveRoutines = {for (final r in routines) r.id};
    routines.addAll(_kettlebellRoutines().where((r) => !haveRoutines.contains(r.id)));
  }

  void save() {
    _prefs.setString('data', jsonEncode(data.toJson()));
    changes++;
    notifyListeners();
  }

  Exercise ex(String id) => exercises.firstWhere((e) => e.id == id);

  List<Session> sessionsOn(DateTime d) => sessions.where((s) => sameDay(s.date, d)).toList();

  void addSession(Session s) {
    sessions.add(s);
    save();
  }

  void deleteSession(Session s) {
    sessions.remove(s);
    save();
  }

  void addRoutine(Routine r) {
    routines.add(r);
    save();
  }

  void deleteRoutine(Routine r) {
    routines.remove(r);
    save();
  }

  void addExercise(Exercise e) {
    exercises.add(e);
    save();
  }

  /// The exercises you can see and pick.
  Iterable<Exercise> get visibleExercises => exercises.where((e) => !e.hidden);

  int workoutsWith(Exercise e) => sessions.where((s) => s.items.any((i) => i.exerciseId == e.id)).length;
  int routinesWith(Exercise e) => routines.where((r) => r.items.any((i) => i.exerciseId == e.id)).length;

  /// Removes one of your own exercises. If a workout or routine uses it, it only leaves the
  /// list, so your history stays complete.
  void deleteExercise(Exercise e) {
    if (workoutsWith(e) > 0 || routinesWith(e) > 0) {
      e.hidden = true;
    } else {
      exercises.remove(e);
    }
    save();
  }

  /// Heaviest weight of the most recent earlier session where this exercise was done.
  double lastWeight(String exId, DateTime before) => _lastDone(exId, before)?.weight ?? 0;

  ({double weight, DateTime when})? _lastDone(String exId, DateTime before) {
    Session? best;
    for (final o in sessions) {
      if (!o.date.isBefore(before)) continue;
      final did = o.items.any((i) => i.exerciseId == exId && i.sets.any((l) => l.done));
      if (!did) continue;
      if (best == null || o.date.isAfter(best.date)) best = o;
    }
    if (best == null) return null;
    var w = 0.0;
    for (final i in best.items) {
      if (i.exerciseId != exId) continue;
      for (final l in i.sets) {
        if (l.done && l.weight > w) w = l.weight;
      }
    }
    // a session can be planned ahead or filled in later, so the later of the two times counts
    final c = best.created;
    return (weight: w, when: c != null && c.isAfter(best.date) ? c : best.date);
  }

  /// The weight a routine starts with: what you lifted last time, unless you have changed
  /// the weight in the routine since then.
  double startWeight(RoutineItem it, DateTime day) {
    final last = _lastDone(it.exerciseId, day);
    final edited = it.weightEdited;
    if (edited != null && (last == null || edited.isAfter(last.when))) return it.weight;
    return last != null && last.weight > 0 ? last.weight : it.weight;
  }

  /// Every session where this exercise has ticked sets, oldest first.
  List<(DateTime, List<SetLog>)> history(String exId) {
    final out = <(DateTime, List<SetLog>)>[];
    for (final s in sessions) {
      final sets = [
        for (final i in s.items)
          if (i.exerciseId == exId)
            for (final l in i.sets)
              if (l.done) l,
      ];
      if (sets.isNotEmpty) out.add((s.date, sets));
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }

  Session sessionFromRoutine(Routine r, DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    return Session(id: newId(), date: d, created: DateTime.now(), name: r.name, items: [
      for (final it in r.items)
        SessionExercise(it.exerciseId, [
          for (var i = 0; i < it.sets; i++)
            SetLog(
              weight: startWeight(it, d),
              reps: it.reps,
              secs: it.secs,
              meters: it.meters,
            ),
        ], rest: it.rest),
    ]);
  }

  /// True if a finished set in this exercise beats everything done before.
  bool isPR(Session s, SessionExercise it) {
    final type = ex(it.exerciseId).type;
    if (type == ExType.bodyweightPlus) return _isPlusPR(s, it);
    double val(SetLog l) => switch (type) {
          ExType.weighted || ExType.bodyweightPlus || ExType.carry => l.weight,
          ExType.bodyweight => l.reps.toDouble(),
          ExType.timed => l.secs.toDouble(),
          ExType.cardio => l.km,
        };
    var best = 0.0;
    for (final o in sessions) {
      if (o == s || o.date.isAfter(s.date)) continue;
      for (final i in o.items) {
        if (i.exerciseId != it.exerciseId) continue;
        for (final l in i.sets) {
          if (l.done && val(l) > best) best = val(l);
        }
      }
    }
    return it.sets.any((l) => l.done && val(l) > best && val(l) > 0);
  }

  /// Pull-ups, dips and similar: more added weight than ever, or more reps than ever with at
  /// least that much weight. So plain bodyweight sets can earn a PR too.
  bool _isPlusPR(Session s, SessionExercise it) {
    final before = [
      for (final o in sessions)
        if (o != s && !o.date.isAfter(s.date))
          for (final i in o.items)
            if (i.exerciseId == it.exerciseId)
              for (final l in i.sets)
                if (l.done && l.reps > 0) l,
    ];
    return it.sets.any((l) => l.done && l.reps > 0 && !before.any((b) => b.weight >= l.weight && b.reps >= l.reps));
  }
}

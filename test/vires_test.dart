import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vires/backup.dart';
import 'package:vires/models.dart';
import 'package:vires/rounds.dart';
import 'package:vires/share.dart';
import 'package:vires/store.dart';

DateTime day(int d, [int h = 0]) => DateTime(2026, 12, d, h);

/// A finished workout with one exercise.
Session workout(String ex, DateTime date, List<SetLog> sets, {DateTime? created}) =>
    Session(id: newId(), date: date, created: created, name: 'Test', items: [SessionExercise(ex, sets)]);

SetLog done(double w, int r) => SetLog(weight: w, reps: r, done: true);

Future<void> fresh([Map<String, Object> saved = const {}]) async {
  SharedPreferences.setMockInitialValues(saved);
  store.sessions = [];
  await store.init();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(fresh);

  group('kettlebells', () {
    test('21 exercises, 4 kg steps, unique ids', () {
      final kb = store.exercises.where((e) => e.category == 'Kettlebell').toList();
      expect(kb.length, 21);
      expect(kb.every((e) => e.step == 4), isTrue);
      expect({for (final e in store.exercises) e.id}.length, store.exercises.length);
    });

    test('every ready routine uses exercises that exist', () {
      expect(store.routines.length, 7);
      for (final r in store.routines) {
        for (final i in r.items) {
          expect(store.exercises.any((e) => e.id == i.exerciseId), isTrue, reason: i.exerciseId);
        }
      }
    });

    test('are added to older data without touching it', () async {
      final old = AppData(
        [Exercise(id: 'dips', name: 'Dips', category: 'Chest', type: ExType.bodyweightPlus)],
        [Routine(id: 'mine', name: 'Mine', items: [RoutineItem('dips', 3, reps: 9)])],
        [workout('dips', day(1), [done(5, 8)])],
      );
      await fresh({'data': jsonEncode(old.toJson()), 'seedVersion': 2});
      expect(store.exercises.where((e) => e.category == 'Kettlebell').length, 21);
      expect(store.routines.first.name, 'Mine');
      expect(store.routines.length, 4);
      expect(store.sessions.single.items.single.sets.single.weight, 5);
    });
  });

  group('records', () {
    bool pr(List<SetLog> now) {
      final s = workout('pull_ups', day(10), now);
      store.sessions.add(s);
      final r = store.isPR(s, s.items.single);
      store.sessions.remove(s);
      return r;
    }

    test('pull-ups without added weight', () {
      store.sessions.add(workout('pull_ups', day(1), [done(0, 8)]));
      expect(pr([done(0, 9)]), isTrue);
      expect(pr([done(0, 8)]), isFalse);
      expect(pr([SetLog(reps: 12)]), isFalse, reason: 'not ticked');
      expect(pr([done(5, 3)]), isTrue);
    });

    test('fewer reps with less weight is no record', () {
      store.sessions.add(workout('pull_ups', day(1), [done(10, 8)]));
      expect(pr([done(5, 8)]), isFalse);
      expect(pr([done(0, 9)]), isTrue);
    });

    test('weighted lifts still count the heaviest weight', () {
      store.sessions.add(workout('bench_press', day(1), [done(60, 5)]));
      final same = workout('bench_press', day(2), [done(60, 8)]), more = workout('bench_press', day(2), [done(62.5, 1)]);
      expect(store.isPR(same, same.items.single), isFalse);
      expect(store.isPR(more, more.items.single), isTrue);
    });
  });

  group('starting weight of a routine', () {
    final item = RoutineItem('back_squat', 3, reps: 5, weight: 60);

    test('is the last weight, until you change the routine', () {
      item.weightEdited = null;
      expect(store.startWeight(item, day(10)), 60);
      store.sessions.add(workout('back_squat', day(5), [done(70, 5)], created: day(5, 10)));
      expect(store.startWeight(item, day(10)), 70);
      item
        ..weight = 65
        ..weightEdited = day(6);
      expect(store.startWeight(item, day(10)), 65);
    });

    test('goes back to the last weight after you train with it', () {
      item
        ..weight = 65
        ..weightEdited = day(6, 9);
      store.sessions.add(workout('back_squat', day(6), [done(67.5, 5)], created: day(6, 10)));
      expect(store.startWeight(item, day(10)), 67.5);
    });

    test('works for a workout planned before the change', () {
      item
        ..weight = 65
        ..weightEdited = day(6, 9);
      store.sessions.add(workout('back_squat', day(8), [done(72.5, 5)], created: day(4)));
      expect(store.startWeight(item, day(10)), 72.5);
    });
  });

  group('import', () {
    test('keeps Cyrillic names apart', () {
      final r = importRoutines('Понедельник\n- Жим: 3 x 5 @ 40 kg\n- Присед: 3 x 5 @ 60 kg\n- Тяга: 3 x 8');
      expect(r.routines, 1);
      expect(r.newExercises, 3);
      expect({for (final i in store.routines.last.items) i.exerciseId}.length, 3);
      expect(importRoutines('Again\n- жим: 3 x 5').newExercises, 0);
    });

    test('still finds built-in exercises however they are written', () {
      final r = importRoutines('Day\n- pull ups: 3 x 6\n- Farmers Carry: 3 x 30 m @ 16 kg\n- KETTLEBELL SWING: 10 x 10 @ 16 kg');
      expect([for (final i in store.routines.last.items) store.ex(i.exerciseId).name].first, 'Pull-ups');
      expect(store.ex(store.routines.last.items.last.exerciseId).id, 'kettlebell_swing');
      expect(r.skipped, isEmpty);
    });

    test('reads back every routine it shares', () {
      final before = store.routines.toList();
      final r = importRoutines(exportAll());
      expect(r.routines, before.length);
      expect(r.newExercises, 0);
      for (var k = 0; k < before.length; k++) {
        final copy = store.routines[before.length + k];
        expect(exportRoutine(copy), exportRoutine(before[k]));
      }
    });
  });

  group('your own exercises', () {
    test('unused ones are deleted, used ones only leave the list', () {
      final a = Exercise(id: 'a', name: 'Sled', category: 'Legs', type: ExType.weighted);
      final b = Exercise(id: 'b', name: 'Rope', category: 'Arms', type: ExType.weighted);
      store
        ..addExercise(a)
        ..addExercise(b)
        ..addSession(workout('b', day(1), [done(10, 5)]));
      store
        ..deleteExercise(a)
        ..deleteExercise(b);
      expect(store.exercises.contains(a), isFalse);
      expect(store.visibleExercises.contains(b), isFalse);
      expect(store.ex('b').name, 'Rope');
      expect(store.history('b').length, 1);
      expect(isBuiltIn(b), isFalse);
      expect(isBuiltIn(store.ex('dips')), isTrue);
    });
  });

  group('backup', () {
    AppData sample() {
      store.sessions = [
        workout('back_squat', day(3), [done(62.5, 5), SetLog(weight: 65, reps: 3)], created: day(3, 18)),
        workout('stationary_bike', day(4), [SetLog(secs: 930, km: 6.4, done: true)]),
      ];
      store.routines.first.items.first.weightEdited = day(2);
      store.addExercise(Exercise(id: 'x', name: 'Žim, "tuk"', category: 'Other', type: ExType.carry, hidden: true));
      return store.data;
    }

    test('restores exactly what was saved', () async {
      final text = writeBackup(sample(), day(5, 12));
      final json = jsonEncode(store.data.toJson());
      await fresh();
      expect(store.sessions, isEmpty);
      final b = readBackup(text);
      expect(b.savedAt, day(5, 12));
      await store.restore(b);
      expect(jsonEncode(store.data.toJson()), json);
      // and it is still there after the app restarts
      await store.init();
      expect(jsonEncode(store.data.toJson()), json);
    });

    test('a restore can be undone', () async {
      store.addSession(workout('dips', day(1), [done(0, 5)]));
      final before = jsonEncode(store.data.toJson());
      await store.restore(Backup(AppData([], [], []), day(1)));
      expect(store.sessions, isEmpty);
      expect(store.canUndoRestore, isTrue);
      await store.undoRestore();
      expect(jsonEncode(store.data.toJson()), before);
      expect(store.canUndoRestore, isFalse);
    });

    test('refuses other, damaged and newer files', () {
      final good = jsonDecode(writeBackup(sample(), day(5))) as Map<String, dynamic>;
      for (final bad in [
        '',
        'hello',
        '[]',
        '{"app":"other"}',
        jsonEncode({...good, 'format': 99}),
        jsonEncode({...good, 'data': {'exercises': []}}),
        writeBackup(store.data, day(5)).substring(0, 400),
      ]) {
        expect(() => readBackup(bad), throwsFormatException, reason: bad.length > 40 ? bad.substring(0, 40) : bad);
      }
    });

    test('a missing exercise gets a stand-in, so the app still opens', () {
      final d = AppData.fromJson(AppData([], [], [workout('ghost_lift', day(1), [done(1, 1)])]).toJson());
      expect(d.exercises.single.name, 'ghost lift');
    });

    test('unreadable data is kept aside, not lost', () async {
      await fresh({'data': '{broken', 'seedVersion': 3});
      expect(store.damaged, isTrue);
      expect(store.exercises, isNotEmpty);
      expect((await SharedPreferences.getInstance()).getString('data_damaged'), '{broken');
    });

    test('spreadsheet has one line per set', () {
      final lines = writeCsv(sample()).trim().split('\r\n');
      expect(lines.length, 4);
      expect(lines[1], '2026-12-03,Test,Back Squat,Legs,1,yes,62.5,5,0,0,0');
      expect(lines[3], '2026-12-04,Test,Stationary Bike,Cardio,1,yes,0,0,930,6.4,0');
    });
  });

  group('rounds timer', () {
    test('every minute', () {
      const p = RoundsPlan(rounds: 10, work: 60, rest: 0);
      expect(p.total, 600);
      expect(p.at(0)!.round, 1);
      expect(p.at(59)!.round, 1);
      expect(p.at(60)!.round, 2);
      expect(p.doneAt(59), 0);
      expect(p.doneAt(60), 1);
      expect(p.at(600), isNull);
      expect(p.doneAt(600), 10);
    });

    test('work and rest, without a rest at the end', () {
      const p = RoundsPlan(rounds: 3, work: 40, rest: 20);
      expect(p.total, 160);
      expect(p.phases.length, 5);
      expect((p.at(45)!.work, p.at(45)!.round), (false, 1));
      expect(p.doneAt(45), 1);
      expect(p.doneAt(160), 3);
    });
  });
}

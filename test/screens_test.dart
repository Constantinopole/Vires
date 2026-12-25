import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vires/autobackup.dart';
import 'package:vires/backup.dart';
import 'package:vires/main.dart';
import 'package:vires/models.dart';
import 'package:vires/store.dart';

/// Every call the app made to Android, and what Android should answer.
final calls = <MethodCall>[];
final answers = <String, Object? Function(MethodCall)>{};
List<MethodCall> called(String name) => calls.where((c) => c.method == name).toList();

/// Opens the app on a phone-sized screen. Text that doesn't fit makes a test fail.
Future<void> openApp(WidgetTester t, {double textScale = 1}) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 2.75;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(GymApp(key: UniqueKey()));
  await t.pumpAndSettle();
}

Future<void> tapText(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text).first);
  await t.pumpAndSettle();
  await t.tap(find.text(text).first);
  await t.pumpAndSettle();
}

Future<void> openSettings(WidgetTester t) async {
  await t.tap(find.byTooltip('Settings'));
  await t.pumpAndSettle();
}

/// Leaves the app (locks the phone) or comes back, in the order Android does it.
Future<void> leave(WidgetTester t) async {
  for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
  await t.pump();
}

Future<void> comeBack(WidgetTester t) async {
  for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
  await t.pump();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    calls.clear();
    answers
      ..clear()
      ..addAll({'allowed': (_) => true, 'ask': (_) => true, 'set': (_) => true, 'get': (_) => 'Shield'});
    for (final name in ['vires/files', 'vires/timer', 'vires/icon']) {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        calls.add(call);
        return answers[call.method]?.call(call);
      });
    }
    SharedPreferences.setMockInitialValues({});
    store.sessions = [];
    await store.init();
  });

  testWidgets('every tab opens, also with large text', (t) async {
    final s = store.sessionFromRoutine(store.routines[4], DateTime.now());
    for (final i in s.items) {
      for (final l in i.sets) {
        l.done = true;
      }
    }
    store.addSession(s);
    for (final scale in [1.0, 1.3]) {
      await openApp(t, textScale: scale);
      for (final tab in ['Progress', 'Routines', 'Exercises', 'Calendar']) {
        await t.tap(find.text(tab).last);
        await t.pumpAndSettle();
      }
      await openSettings(t);
      expect(find.text('Your data'), findsOneWidget);
    }
  });

  testWidgets('a kettlebell workout with the rounds timer', (t) async {
    await openApp(t);
    await startSwings(t);
    expect(find.text('Kettlebell Swing'), findsOneWidget);
    await t.tap(find.text('Rounds').at(1));
    await t.pumpAndSettle();
    expect(find.text('Every minute'), findsOneWidget);
    expect(find.text('Total 10:00'), findsOneWidget);
    await tapText(t, '40 s / 20 s');
    expect(find.text('Total 09:40'), findsOneWidget);
    await t.tap(find.text('Start'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Get ready'), findsOneWidget);
    expect(called('keepScreenOn').last.arguments, {'on': true});

    // locking the phone hands every remaining signal to Android
    await leave(t);
    final times = (called('set').single.arguments as Map)['times'] as List;
    expect(times.length, 20, reason: 'go, 10 rounds, 9 rests');
    expect([for (var i = 1; i < 4; i++) times[i] - times[i - 1]], [40000, 20000, 40000]);
    await comeBack(t);
    expect(calls.last.method, 'clear');

    await t.tap(find.text('Pause'));
    await t.pump();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(called('keepScreenOn').last.arguments, {'on': false});
    expect(store.sessions.single.doneSets, 0);
  });

  testWidgets('the rest timer is handed to Android and taken back', (t) async {
    await openApp(t);
    await startSwings(t);
    await t.tap(find.byType(Checkbox).first);
    await t.pump();
    expect(find.textContaining('Rest 0:4'), findsWidgets);
    await leave(t);
    final a = called('set').single.arguments as Map;
    expect(a['texts'], ['Rest over: Kettlebell Halo']);
    expect((a['times'] as List).single, greaterThan(DateTime.now().millisecondsSinceEpoch));
    await comeBack(t);
    expect(called('clear').length, 1);
    await t.tap(find.byTooltip('Close'));
    await t.pump();
    // nothing left to ring, so nothing is handed over
    await leave(t);
    expect(called('set').length, 1);
    await comeBack(t);
  });

  testWidgets('back up, restore and undo', (t) async {
    store.addSession(store.sessionFromRoutine(store.routines.first, DateTime(2026, 12, 1)));
    String? file;
    answers['save'] = (c) {
      file = (c.arguments as Map)['text'];
      return true;
    };
    await openApp(t);
    await openSettings(t);
    await tapText(t, 'Back up now');
    expect(readBackup(file!).data.sessions.length, 1);
    expect(find.text('Backup saved.'), findsOneWidget);

    store.deleteSession(store.sessions.single);
    answers['open'] = (_) => file;
    await tapText(t, 'Restore a backup');
    expect(find.textContaining('has 1 workout and 7 routines'), findsOneWidget);
    await tapText(t, 'Cancel');
    expect(store.sessions, isEmpty);
    await tapText(t, 'Restore a backup');
    await tapText(t, 'Restore');
    expect(store.sessions.length, 1);
    await tapText(t, 'Undo the last restore');
    await tapText(t, 'Go back');
    expect(store.sessions, isEmpty);

    answers['open'] = (_) => 'a shopping list';
    await tapText(t, 'Restore a backup');
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('This is not a Vires backup file.'), findsOneWidget);
    expect(store.routines.length, 7);
  });

  testWidgets('automatic backup writes after a change and warns when it fails', (t) async {
    autoBackup.start();
    answers['pickFolder'] = (_) => {'folder': 'content://x', 'name': 'Documents/Vires'};
    await openApp(t);
    await openSettings(t);
    await tapText(t, 'Automatic backup');
    expect(find.text('Automatic backup to Documents/Vires'), findsOneWidget);
    expect(called('writeDaily').length, 1);

    await leave(t);
    await comeBack(t);
    expect(called('writeDaily').length, 1, reason: 'nothing changed');
    store.addSession(store.sessionFromRoutine(store.routines.first, DateTime.now()));
    await t.pumpAndSettle();
    await leave(t);
    await comeBack(t);
    await t.pumpAndSettle();
    expect(called('writeDaily').length, 2);
    expect(readBackup((called('writeDaily').last.arguments as Map)['text']).data.sessions.length, 1);

    answers['writeDaily'] = (_) => throw PlatformException(code: 'file_error');
    store.save();
    await t.pumpAndSettle();
    await leave(t);
    await comeBack(t);
    await t.pumpAndSettle();
    expect(find.textContaining('The last backup failed'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.textContaining('The last automatic backup failed'), findsOneWidget);
  });

  testWidgets('rename and delete your own exercise', (t) async {
    store.addExercise(Exercise(id: 'own', name: 'Atlas Stone', category: 'Back', type: ExType.weighted));
    await openApp(t);
    await t.tap(find.text('Exercises').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'atlas');
    await t.pumpAndSettle();
    await tapText(t, 'Atlas Stone');
    await t.enterText(find.widgetWithText(TextField, 'Atlas Stone'), 'Heavy Stone');
    await tapText(t, 'Save');
    expect(store.ex('own').name, 'Heavy Stone');
    await t.enterText(find.byType(TextField).first, 'stone');
    await t.pumpAndSettle();
    await tapText(t, 'Heavy Stone');
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Delete'));
    await t.pumpAndSettle();
    expect(store.exercises.any((e) => e.id == 'own'), isFalse);

    // built-in exercises can't be deleted
    await t.enterText(find.byType(TextField).first, 'halo');
    await t.pumpAndSettle();
    await tapText(t, 'Kettlebell Halo');
    expect(find.text('Delete'), findsNothing);
  });
}

Future<void> startSwings(WidgetTester t) async {
  await t.tap(find.text('Add session'));
  await t.pumpAndSettle();
  await tapText(t, 'Kettlebell: Swings and get-ups');
}

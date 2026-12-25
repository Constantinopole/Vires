import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// ---------------------------------------------------------------------------
// The Dart side of android_overlay/kotlin: files, backup folder and alarms.
// ---------------------------------------------------------------------------

const _files = MethodChannel('vires/files');
const _timer = MethodChannel('vires/timer');

/// Lets you choose where to save a file. False if you cancelled.
Future<bool> saveFile(String name, String mime, String text) async =>
    await _files.invokeMethod<bool>('save', {'name': name, 'mime': mime, 'text': text}) ?? false;

/// Lets you choose a file and reads it. Null if you cancelled.
Future<String?> openFile() => _files.invokeMethod<String>('open');

Future<({String folder, String name})?> pickFolder() async {
  final r = await _files.invokeMapMethod<String, String>('pickFolder');
  return r == null ? null : (folder: r['folder']!, name: r['name']!);
}

Future<void> forgetFolder(String folder) => _files.invokeMethod('forgetFolder', {'folder': folder});

Future<void> writeDaily(String folder, String name, String text, {required int keep}) =>
    _files.invokeMethod('writeDaily', {'folder': folder, 'name': name, 'text': text, 'keep': keep});

Future<bool> alertsAllowed() async => await _try<bool>('allowed') ?? false;

/// Asks once for permission to ring when the phone is locked. Android shows the question.
Future<bool> askForAlerts() async => await _try<bool>('ask') ?? false;

Future<void> openAlertSettings() => _try('openSettings');
Future<void> keepScreenOn(bool on) => _try('keepScreenOn', {'on': on});

// Timers must keep working in the app even if Android refuses one of these.
Future<T?> _try<T>(String method, [Object? args]) async {
  try {
    return await _timer.invokeMethod<T>(method, args);
  } catch (_) {
    return null;
  }
}

typedef Alert = ({DateTime at, String text});

final alerts = Alerts();

/// While Vires is on the screen it rings by itself. When you leave it or lock the phone, the
/// app may sleep, so the coming alerts are handed to Android, and taken back when you return.
class Alerts with WidgetsBindingObserver {
  final Map<Object, List<Alert> Function()> _sources = {};
  bool _away = false;
  bool _phoneRings = false; // Android accepted the alerts
  DateTime? _back;
  bool _watching = false;

  /// [coming] lists what should still ring. Call [remove] when the timer goes away.
  void add(Object owner, List<Alert> Function() coming) {
    _sources[owner] = coming;
    if (!_watching) {
      _watching = true;
      WidgetsBinding.instance.addObserver(this);
    }
  }

  void remove(Object owner) => _sources.remove(owner);

  /// False when Android has rung (or will ring) for this moment, so it doesn't ring twice.
  bool appShouldRing(DateTime due) => !_phoneRings || (!_away && _back != null && due.isAfter(_back!));

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_away) return;
      _away = false;
      _back = DateTime.now();
      _try('clear');
    } else if ((state == AppLifecycleState.hidden || state == AppLifecycleState.paused) && !_away) {
      _away = true;
      _phoneRings = false;
      _handOver();
    }
  }

  Future<void> _handOver() async {
    final now = DateTime.now();
    final list = [
      for (final f in _sources.values)
        for (final a in f())
          if (a.at.isAfter(now)) a,
    ]..sort((a, b) => a.at.compareTo(b.at));
    if (list.isEmpty) return;
    final ok = await _try<bool>('set', {
      'times': [for (final a in list) a.at.millisecondsSinceEpoch],
      'texts': [for (final a in list) a.text],
    });
    if (_away) {
      _phoneRings = ok ?? false;
    } else {
      _try('clear'); // you came back in the meantime
    }
  }
}

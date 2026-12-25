import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'alarm.dart';
import 'autobackup.dart';
import 'backup.dart';
import 'phone.dart';
import 'screens.dart';
import 'store.dart';

/// Set by the build, for example 3.0.12.
const appVersion = String.fromEnvironment('VIRES_VERSION', defaultValue: 'test build');

const _channel = MethodChannel('vires/icon');

// (id used by the Android side, name, picture)
const _icons = [
  ('Shield', 'Shield of faith', 'assets/icon/icon.png'),
  ('David', 'David', 'assets/icon/david.png'),
  ('Michael', 'Archangel Michael', 'assets/icon/michael.png'),
  ('Crusader', 'Crusader', 'assets/icon/crusader.png'),
  ('Lion', 'Lion of Judah', 'assets/icon/lion.png'),
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  String current = 'Shield';
  bool? custom;
  bool? allowed; // may timers ring when the phone is locked?
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(); // back from Android's settings
  }

  Future<void> _load() async {
    final has = await hasCustomSound();
    String? icon;
    try {
      icon = await _channel.invokeMethod<String>('get');
    } catch (_) {}
    final may = await alertsAllowed();
    if (!mounted) return;
    setState(() {
      allowed = may;
      custom = has;
      current = icon ?? 'Shield';
    });
  }

  void _say(String msg) => ScaffoldMessenger.of(context)
    ..clearSnackBars() // show the newest message at once, not after the older ones
    ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 4)));

  Future<void> _choose(String id) async {
    try {
      await _channel.invokeMethod('set', {'name': id});
      setState(() => current = id);
      _say('Icon changed. Your home screen can take a few seconds to update.');
    } on MissingPluginException {
      _say('Changing the icon only works on the phone.');
    } catch (_) {
      _say('Could not change the icon.');
    }
  }

  // ---- your data ----

  /// Runs one file job at a time and says what happened.
  Future<void> _job(Future<String?> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    String? message;
    try {
      message = await work();
    } on FormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'That did not work. Try another place or file.';
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (message != null) _say(message);
  }

  Future<void> _backUp() => _job(() async {
        final now = DateTime.now();
        final ok = await saveFile('vires-backup-${dayStamp(now)}.json', 'application/json', writeBackup(store.data, now));
        return ok ? 'Backup saved.' : null;
      });

  Future<void> _exportCsv() => _job(() async {
        final ok = await saveFile('vires-workouts-${dayStamp(DateTime.now())}.csv', 'text/csv', writeCsv(store.data));
        return ok ? 'Spreadsheet file saved.' : null;
      });

  Future<void> _restore() => _job(() async {
        final text = await openFile();
        if (text == null) return null;
        final b = readBackup(text);
        if (!mounted) return null;
        final yes = await confirm(
          context,
          'This backup is from ${_when(b.savedAt)} and has ${_count(b.data)}.\n\n'
          'It replaces what is in the app now: ${_count(store.data)}.',
          action: 'Restore',
        );
        if (!yes) return null;
        await store.restore(b);
        return 'Backup restored.';
      });

  Future<void> _undo() => _job(() async {
        if (!await confirm(context, 'Go back to what you had before the last restore? Changes made since then are lost.',
            action: 'Go back')) {
          return null;
        }
        await store.undoRestore();
        return 'Your earlier data is back.';
      });

  Future<void> _chooseFolder() => _job(() async {
        if (await autoBackup.choose()) return 'Automatic backup is on.';
        return autoBackup.error != null ? 'Vires could not write to that folder. Choose another one.' : null;
      });

  String _when(DateTime d) => '${d.day}/${d.month}/${d.year} ${two(d.hour)}:${two(d.minute)}';

  String _count(AppData d) {
    final w = d.sessions.length, r = d.routines.length;
    return '$w ${w == 1 ? 'workout' : 'workouts'} and $r ${r == 1 ? 'routine' : 'routines'}';
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: accent)),
      );

  Widget _dataCard() => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final on = autoBackup.folder != null, last = autoBackup.last, failed = autoBackup.error != null;
          return softCard(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.save_alt),
                title: const Text('Back up now'),
                subtitle: const Text('Saves everything to a file. Keep one off this phone, for example in a cloud app.'),
                onTap: busy ? null : _backUp,
              ),
              ListTile(
                leading: const Icon(Icons.settings_backup_restore),
                title: const Text('Restore a backup'),
                subtitle: const Text('Shows what is in the file before anything changes.'),
                onTap: busy ? null : _restore,
              ),
              if (store.canUndoRestore)
                ListTile(
                  leading: const Icon(Icons.undo),
                  title: const Text('Undo the last restore'),
                  onTap: busy ? null : _undo,
                ),
              ListTile(
                leading: Icon(failed ? Icons.warning_amber_rounded : Icons.folder_outlined,
                    color: failed ? const Color(0xFFB45309) : null),
                title: Text(on ? 'Automatic backup to ${autoBackup.folderName}' : 'Automatic backup'),
                subtitle: Text(!on
                    ? 'Off. Tap to choose a folder. Vires then writes one file a day there and keeps the last 14.'
                    : failed
                        ? 'The last backup failed. Tap to choose the folder again.'
                        : last == null
                            ? 'On.'
                            : 'Last backup ${_when(last)}. Tap to change the folder.'),
                trailing: on
                    ? TextButton(onPressed: busy ? null : autoBackup.turnOff, child: const Text('Turn off'))
                    : null,
                onTap: busy ? null : _chooseFolder,
              ),
              ListTile(
                leading: const Icon(Icons.table_chart_outlined),
                title: const Text('Export for a spreadsheet'),
                subtitle: const Text('A CSV file with one line per set.'),
                onTap: busy ? null : _exportCsv,
              ),
            ]),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        _heading('Your data'),
        _dataCard(),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Text('App icon', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: accent)),
        ),
        softCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Tap an icon to use it on your home screen.', style: TextStyle(color: greyText, fontSize: 13)),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.82,
                children: [
                  for (final (id, name, path) in _icons)
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _choose(id),
                      child: Column(children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: current == id ? accent : Colors.transparent, width: 3),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Image.asset(path, cacheWidth: 256, fit: BoxFit.cover),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: current == id ? FontWeight.w700 : FontWeight.w400)),
                      ]),
                    ),
                ],
              ),
            ]),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text('Timer sound', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: accent)),
        ),
        softCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                custom == null
                    ? 'Checking...'
                    : custom!
                        ? 'Using your own Vires sound.'
                        : 'Using the phone alarm sound.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text('Rings when a rest timer or an exercise timer finishes.',
                  style: TextStyle(color: greyText, fontSize: 13)),
              const SizedBox(height: 12),
              Row(children: [
                FilledButton.tonalIcon(
                  onPressed: ringAndVibrate,
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Test'),
                ),
                const SizedBox(width: 8),
                TextButton(onPressed: stopRing, child: const Text('Stop')),
              ]),
              if (allowed == false) ...[
                const Divider(height: 28),
                const Text('Android is blocking timer alerts, so timers may stay silent when the phone is locked.',
                    style: TextStyle(fontSize: 13)),
                TextButton(
                  onPressed: () async {
                    if (!await askForAlerts()) await openAlertSettings();
                    _load();
                  },
                  child: const Text('Allow alerts'),
                ),
              ],
            ]),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('Vires $appVersion', textAlign: TextAlign.center, style: TextStyle(color: greyText, fontSize: 13)),
        ),
      ]),
    );
  }
}

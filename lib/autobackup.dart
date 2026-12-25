import 'package:flutter/widgets.dart';
import 'backup.dart';
import 'phone.dart';
import 'store.dart';

final autoBackup = AutoBackup();

/// Writes one backup file a day to the folder you chose, each time you leave the app after a
/// change. The newest [_keep] files stay.
class AutoBackup with WidgetsBindingObserver {
  static const _keep = 14;
  int _written = 0;
  bool _busy = false;

  String? get folder => store.setting('backup_folder');
  String get folderName => store.setting('backup_name') ?? '';
  String? get error => store.setting('backup_error');
  DateTime? get last => DateTime.tryParse(store.setting('backup_last') ?? '');

  void start() {
    WidgetsBinding.instance.addObserver(this);
    if (store.setting('backup_due') != null) _run(); // the app was closed before it could write
    store.addListener(_markDue);
  }

  void _markDue() {
    if (folder != null && store.changes != _written && store.setting('backup_due') == null) {
      store.setSetting('backup_due', 'yes');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden && store.setting('backup_due') != null) _run();
  }

  /// Turns it on. False if you cancelled, or if the first backup did not work.
  Future<bool> choose() async {
    final f = await pickFolder();
    if (f == null) return false;
    final old = folder;
    if (old != null && old != f.folder) await _forget(old);
    await store.setSetting('backup_folder', f.folder);
    await store.setSetting('backup_name', f.name);
    return _run();
  }

  Future<void> turnOff() async {
    final old = folder;
    for (final k in ['folder', 'name', 'error', 'last', 'due']) {
      await store.setSetting('backup_$k', null);
    }
    if (old != null) await _forget(old);
  }

  Future<void> _forget(String folder) async {
    try {
      await forgetFolder(folder);
    } catch (_) {}
  }

  Future<bool> _run() async {
    final to = folder;
    if (to == null || _busy) return false;
    _busy = true;
    final version = store.changes;
    final now = DateTime.now();
    try {
      await writeDaily(to, 'vires-auto-${dayStamp(now)}.json', writeBackup(store.data, now), keep: _keep);
      _written = version;
      await store.setSetting('backup_last', now.toIso8601String());
      await store.setSetting('backup_error', null);
      if (store.changes == version) await store.setSetting('backup_due', null);
      return true;
    } catch (_) {
      await store.setSetting('backup_error', now.toIso8601String());
      return false;
    } finally {
      _busy = false;
    }
  }
}

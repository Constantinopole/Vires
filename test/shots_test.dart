import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vires/main.dart';
import 'package:vires/store.dart';
import 'screens_test.dart' as s;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('pictures', (t) async {
    await t.runAsync(() async {
      final dir = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
      final roboto = FontLoader('Roboto');
      for (final f in dir.listSync().whereType<File>()) {
        final n = f.path.split('/').last.toLowerCase();
        if (n.startsWith('roboto-') && n.endsWith('.ttf')) roboto.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
        if (n.startsWith('materialicons')) {
          await (FontLoader('MaterialIcons')..addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)))).load();
        }
      }
      await roboto.load();
    });
    for (final name in ['vires/files', 'vires/timer', 'vires/icon']) {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(name), (c) async =>
          c.method == 'allowed' ? false : c.method == 'get' ? 'Shield' : c.method == 'pickFolder' ? {'folder': 'content://x', 'name': 'Documents/Vires'} : true);
    }
    SharedPreferences.setMockInitialValues({});
    await store.init();
    final key = GlobalKey();
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    await t.pumpWidget(RepaintBoundary(key: key, child: const GymApp()));
    await t.pumpAndSettle();
    Future<void> shot(String name) async {
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1.2);
        final b = base64Encode((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        for (var i = 0; i < b.length; i += 4000) {
          print('SHOT|$name|${b.substring(i, i + 4000 > b.length ? b.length : i + 4000)}');
        }
      });
    }
    await s.startSwings(t);
    await t.tap(find.byType(Checkbox).first);
    await t.pump(const Duration(milliseconds: 400));
    await shot('session');
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    await t.tap(find.text('Rounds').at(1));
    await t.pumpAndSettle();
    await shot('rounds_setup');
    await t.tap(find.text('Start'));
    await t.pump(const Duration(milliseconds: 400));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 6200)));
    await t.pump(const Duration(milliseconds: 400));
    await shot('rounds_running');
    await t.tap(find.text('Pause'));
    await t.pump();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await s.tapText(t, 'Automatic backup');
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await shot('settings_top');
    await t.drag(find.byType(ListView).first, const Offset(0, -900));
    await t.pumpAndSettle();
    await shot('settings_bottom');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Exercises').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'kettlebell');
    await t.pumpAndSettle();
    await shot('exercises');
    await t.pump(const Duration(seconds: 15));
  });
}

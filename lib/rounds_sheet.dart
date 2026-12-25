import 'dart:async';
import 'dart:math';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'alarm.dart';
import 'phone.dart';
import 'rounds.dart';
import 'screens.dart';
import 'timer_sheet.dart';

/// Opens the rounds timer (kettlebell swings every minute, 40 s on and 20 s off...).
/// Returns how many rounds you did, or null if cancelled.
Future<int?> showRoundsTimer(BuildContext context, String title, int rounds) {
  return showModalBottomSheet<int>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    isScrollControlled: true,
    builder: (_) => RoundsSheet(title: title, rounds: rounds),
  );
}

class RoundsSheet extends StatefulWidget {
  final String title;
  final int rounds;
  const RoundsSheet({super.key, required this.title, required this.rounds});
  @override
  State<RoundsSheet> createState() => _RoundsSheetState();
}

class _RoundsSheetState extends State<RoundsSheet> {
  static const _ready = 5; // seconds to get in position before round 1
  static const _presets = [('Every minute', 60, 0), ('40 s / 20 s', 40, 20), ('30 s / 30 s', 30, 30), ('20 s / 10 s', 20, 10)];

  late int rounds = min(60, max(1, widget.rounds));
  int work = 60, rest = 0;
  RoundsPlan? plan; // null until you press Start

  Timer? _tick;
  DateTime? _startedAt;
  Duration _before = Duration.zero; // time collected before the last pause
  int _rung = 0; // how many phase ends have been announced

  Duration get _time => _before + (_startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!));
  int get _elapsed => _time.inSeconds - _ready; // below 0 while you get ready
  bool get _over => plan != null && _elapsed >= plan!.total;

  // every moment that rings, in seconds from Start: go, then the end of each phase
  List<(int, String)> get _moments {
    final p = plan!.phases;
    return [
      (_ready, 'Round 1: go'),
      for (var i = 0; i < p.length; i++)
        (
          _ready + p[i].end,
          i == p.length - 1
              ? 'All ${plan!.rounds} rounds done'
              : p[i + 1].work
                  ? 'Round ${p[i + 1].round}: go'
                  : 'Rest',
        ),
    ];
  }

  @override
  void initState() {
    super.initState();
    alerts.add(this, () {
      final from = _startedAt;
      if (plan == null || from == null) return const [];
      return [for (final (s, text) in _moments) (at: from.add(Duration(seconds: s) - _before), text: text)];
    });
  }

  @override
  void dispose() {
    alerts.remove(this);
    _tick?.cancel();
    keepScreenOn(false);
    super.dispose();
  }

  void _start() {
    plan ??= RoundsPlan(rounds: rounds, work: work, rest: rest);
    _startedAt = DateTime.now();
    keepScreenOn(true);
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => _onTick());
    askForAlerts();
    setState(() {});
  }

  void _onTick() {
    if (!mounted) return;
    final moments = _moments;
    final passed = moments.where((m) => _time.inSeconds >= m.$1).length;
    if (passed > _rung) {
      final due = _startedAt!.add(Duration(seconds: moments[passed - 1].$1) - _before);
      _rung = passed;
      final last = passed == moments.length;
      if (alerts.appShouldRing(due)) last ? ringAndVibrate() : ringShort();
      if (last) {
        _before = Duration(seconds: moments.last.$1);
        _startedAt = null;
        _tick?.cancel();
        keepScreenOn(false);
      }
    }
    setState(() {});
  }

  void _pause() {
    _before = _time;
    _startedAt = null;
    _tick?.cancel();
    keepScreenOn(false);
    setState(() {});
  }

  void _close([int? done]) {
    stopRing();
    Navigator.pop(context, done);
  }

  Widget _stepper(String label, String value, VoidCallback? less, VoidCallback? more) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(label)),
          IconButton(tooltip: 'Less: $label', onPressed: less, icon: const Icon(Icons.remove_circle_outline)),
          SizedBox(
            width: 64,
            child: Text(value, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          IconButton(tooltip: 'More: $label', onPressed: more, icon: const Icon(Icons.add_circle_outline)),
        ]),
      );

  List<Widget> _setup() => [
        const Text('It rings at the start of every round.', style: TextStyle(color: greyText)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final (name, w, r) in _presets)
            ChoiceChip(
              label: Text(name),
              selected: work == w && rest == r,
              onSelected: (_) => setState(() {
                work = w;
                rest = r;
              }),
            ),
        ]),
        const SizedBox(height: 8),
        _stepper('Rounds', '$rounds', rounds > 1 ? () => setState(() => rounds--) : null,
            rounds < 60 ? () => setState(() => rounds++) : null),
        _stepper(rest == 0 ? 'New round every' : 'Work', '$work s', work > 5 ? () => setState(() => work -= 5) : null,
            work < 600 ? () => setState(() => work += 5) : null),
        _stepper('Rest', rest == 0 ? 'off' : '$rest s', rest > 0 ? () => setState(() => rest -= 5) : null,
            rest < 600 ? () => setState(() => rest += 5) : null),
        const SizedBox(height: 4),
        Text('Total ${clock(RoundsPlan(rounds: rounds, work: work, rest: rest).total)}',
            style: const TextStyle(color: greyText)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: TextButton(onPressed: _close, child: const Text('Cancel'))),
          Expanded(flex: 2, child: FilledButton(onPressed: _start, child: const Text('Start'))),
        ]),
      ];

  List<Widget> _running() {
    final p = plan!;
    const green = Color(0xFF2B8A4B);
    final e = _elapsed;
    final phase = e < 0 ? null : p.at(e);
    final done = e < 0 ? 0 : p.doneAt(e);
    final (String top, int left, Color color) = _over
        ? ('All ${p.rounds} rounds done', 0, green)
        : phase == null
            ? ('Get ready', -e, greyText)
            : phase.work
                ? ('Round ${phase.round} of ${p.rounds}', phase.end - e, accent)
                : ('Rest, round ${phase.round + 1} is next', phase.end - e, green);
    return [
      Text(top, style: const TextStyle(fontSize: 16, color: greyText)),
      const SizedBox(height: 12),
      Text(
        clock(left),
        style: TextStyle(
          fontSize: 72,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 12),
      LinearProgressIndicator(value: min(1, max(0, e) / p.total), minHeight: 8, borderRadius: BorderRadius.circular(4)),
      const SizedBox(height: 20),
      if (!_over)
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _startedAt == null ? _start : _pause,
            child: Text(_startedAt == null ? 'Resume' : 'Pause'),
          ),
        ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: TextButton(onPressed: _close, child: const Text('Cancel'))),
        Expanded(
          child: FilledButton.tonal(
            onPressed: done > 0 ? () => _close(done) : null,
            child: Text(done == 1 ? 'Save 1 set' : 'Save $done sets'),
          ),
        ),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: plan == null, // a stray Back press must not throw your rounds away
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            ...(plan == null ? _setup() : _running()),
          ]),
        ),
      ),
    );
  }
}

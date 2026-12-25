// The arithmetic of the rounds timer. No screens here, so it can be tested on its own.

class RoundPhase {
  final int round; // 1 = first
  final bool work;
  final int start, end; // seconds from the start of the timer
  const RoundPhase(this.round, this.work, this.start, this.end);
}

class RoundsPlan {
  final int rounds, work, rest; // seconds
  const RoundsPlan({required this.rounds, required this.work, required this.rest});

  int get total => rounds * work + (rounds - 1) * rest; // no rest after the last round

  List<RoundPhase> get phases => [
        for (var i = 0; i < rounds; i++) ...[
          RoundPhase(i + 1, true, i * (work + rest), i * (work + rest) + work),
          if (rest > 0 && i < rounds - 1)
            RoundPhase(i + 1, false, i * (work + rest) + work, (i + 1) * (work + rest)),
        ],
      ];

  /// What is going on after [elapsed] seconds. Null when it is over.
  RoundPhase? at(int elapsed) {
    for (final p in phases) {
      if (elapsed < p.end) return p;
    }
    return null;
  }

  /// Rounds whose work is finished after [elapsed] seconds.
  int doneAt(int elapsed) => phases.where((p) => p.work && p.end <= elapsed).length;
}

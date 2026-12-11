import 'dart:math';
import '../models.dart';
import '../tournament_models.dart';

/// Generates a statistically plausible [MatchState] without user input.
/// Used to simulate unplayed fixtures so tournaments can progress automatically.
class MatchSimulator {
  static final _rand = Random();

  static MatchState simulate(
    TournamentTeam team1,
    TournamentTeam team2, {
    required MatchFormat format,
    required int overs,
    int days = 5,
  }) {
    final setup = MatchSetup(
      team1Name: team1.name,
      team2Name: team2.name,
      team1Players: team1.players.take(11).toList(),
      team2Players: team2.players.take(11).toList(),
      format: format,
      days: days,
    );

    final ms = MatchState(setup);
    ms.team1BatsFirst = _rand.nextBool();

    if (setup.isTest) {
      return _simulateTest(ms);
    }

    final bat1 = ms.team1BatsFirst ? ms.team1Players : ms.team2Players;
    final bowl1 = ms.team1BatsFirst ? ms.team2Players : ms.team1Players;
    final bat2 = ms.team1BatsFirst ? ms.team2Players : ms.team1Players;
    final bowl2 = ms.team1BatsFirst ? ms.team1Players : ms.team2Players;

    final totalBalls = setup.ballsPerInnings;
    final setSize = setup.setSize;
    final maxBowlerSets = (setup.overs / 5).floor().clamp(1, setup.overs);

    // First innings
    final s1 = _genTotal(format: format, maxBalls: totalBalls, maxScore: null);
    _setBatting(bat1, s1.runs, s1.wickets, bowl1);
    _setBowling(bowl1, s1.runs, s1.wickets, s1.balls, setSize, maxBowlerSets);
    ms.innings1 = _buildInn(bat1, bowl1, s1.runs, s1.wickets, s1.balls);

    // Second innings
    final team2Wins = _rand.nextBool();
    final target = s1.runs + 1;
    final s2 = _genTotal(
        format: format,
        maxBalls: totalBalls,
        maxScore: team2Wins ? null : target - 1);
    final runs2 = team2Wins
        ? s2.runs.clamp(target, target + (format == MatchFormat.t10 ? 25 : 40))
        : s2.runs.clamp((target * 0.45).round().clamp(1, target - 1), target - 1);
    _setBatting(bat2, runs2, s2.wickets, bowl2);
    _setBowling(bowl2, runs2, s2.wickets, s2.balls, setSize, maxBowlerSets);
    ms.innings2 = _buildInn(bat2, bowl2, runs2, s2.wickets, s2.balls);

    ms.currentInnings = 2;
    ms.matchOver = true;

    final battingFirst = ms.battingTeamIn(1);
    final chasing = ms.battingTeamIn(2);

    if (runs2 >= target) {
      ms.winnerName = chasing;
      final wk = setup.maxWickets - s2.wickets;
      ms.matchResult = '$chasing won by $wk wicket${wk == 1 ? '' : 's'}';
    } else {
      ms.winnerName = battingFirst;
      final margin = s1.runs - runs2;
      ms.matchResult =
          '$battingFirst won by $margin run${margin == 1 ? '' : 's'}';
    }

    return ms;
  }

  static MatchState _simulateTest(MatchState ms) {
    final bat1 = ms.team1BatsFirst ? ms.team1Players : ms.team2Players;
    final bowl1 = ms.team1BatsFirst ? ms.team2Players : ms.team1Players;
    final bat2 = ms.team1BatsFirst ? ms.team2Players : ms.team1Players;
    final bowl2 = ms.team1BatsFirst ? ms.team1Players : ms.team2Players;

    final r1 = 220 + _rand.nextInt(210);
    final b1 = 360 + _rand.nextInt(260);
    _setBatting(bat1, r1, 10, bowl1);
    _setBowling(bowl1, r1, 10, b1, 6, 999);
    ms.innings1 = _buildInn(bat1, bowl1, r1, 10, b1);

    final r2 = 170 + _rand.nextInt(240);
    final b2 = 300 + _rand.nextInt(260);
    _setBatting(bat2, r2, 10, bowl2);
    _setBowling(bowl2, r2, 10, b2, 6, 999);
    ms.innings2 = _buildInn(bat2, bowl2, r2, 10, b2);

    // Check follow-on
    if (r1 - r2 >= ms.setup.followOnThreshold && _rand.nextBool()) {
      ms.followOnEnforced = true;
    }

    ms.currentInnings = 3;
    ms.startInnings();
    final inn3Bat = ms.innings3!.battingTeamPlayers;
    final inn3Bowl = ms.innings3!.bowlingTeamPlayers;
    final r3 = 160 + _rand.nextInt(200);
    final w3 = _rand.nextInt(3) == 0 ? 10 : 7 + _rand.nextInt(4);
    final b3 = 260 + _rand.nextInt(220);
    _setBatting(inn3Bat, r3, w3, inn3Bowl);
    _setBowling(inn3Bowl, r3, w3, b3, 6, 999);
    ms.innings3 = _buildInn(inn3Bat, inn3Bowl, r3, w3, b3);

    final teamAFirst = ms.innings1.totalRuns;
    final teamBTotalSoFar = ms.innings2.totalRuns + r3;
    if (ms.followOnEnforced && teamBTotalSoFar < teamAFirst) {
      final diff = teamAFirst - teamBTotalSoFar;
      ms.winnerName = ms.battingTeamIn(1);
      ms.matchResult = '${ms.winnerName} won by an innings and $diff runs';
      ms.matchOver = true;
      return ms;
    }
    if (!ms.followOnEnforced && (teamAFirst + r3) < ms.innings2.totalRuns) {
      final diff = ms.innings2.totalRuns - (teamAFirst + r3);
      ms.winnerName = ms.battingTeamIn(2);
      ms.matchResult = '${ms.winnerName} won by an innings and $diff runs';
      ms.matchOver = true;
      return ms;
    }

    ms.currentInnings = 4;
    ms.startInnings();
    final target = ms.target.clamp(1, 500);
    final chaserWins = _rand.nextInt(10) < 6;
    final r4 = chaserWins
        ? target
        : (target - 1 - _rand.nextInt(70)).clamp(50, target - 1);
    final w4 = chaserWins ? 3 + _rand.nextInt(6) : 10;
    final b4 = 180 + _rand.nextInt(240);
    final inn4Bat = ms.innings4!.battingTeamPlayers;
    final inn4Bowl = ms.innings4!.bowlingTeamPlayers;
    _setBatting(inn4Bat, r4, w4, inn4Bowl);
    _setBowling(inn4Bowl, r4, w4, b4, 6, 999);
    ms.innings4 = _buildInn(inn4Bat, inn4Bowl, r4, w4, b4);

    if (r4 >= target) {
      final wk = 10 - w4;
      ms.winnerName = ms.battingTeamIn(4);
      ms.matchResult = '${ms.winnerName} won by $wk wicket${wk == 1 ? '' : 's'}';
    } else {
      final margin = target - 1 - r4;
      ms.winnerName = ms.bowlingTeamIn(4);
      ms.matchResult = '${ms.winnerName} won by $margin run${margin == 1 ? '' : 's'}';
    }
    ms.matchOver = true;
    return ms;
  }

  // ── internals ─────────────────────────────────────────────────────────────

  static ({int runs, int wickets, int balls}) _genTotal({
    required MatchFormat format,
    required int maxBalls,
    required int? maxScore,
  }) {
    int runs;
    int wickets;

    if (maxScore != null) {
      final minFloor = (maxScore * 0.45).round().clamp(10, maxScore - 1);
      runs = (maxScore - 1 - _rand.nextInt(45)).clamp(minFloor, maxScore - 1);
      wickets = 6 + _rand.nextInt(5);
    } else {
      final (base, range) = switch (format) {
        MatchFormat.t10 => (65, 55),
        MatchFormat.hundred => (115, 65),
        MatchFormat.t20 => (125, 78),
        _ => (205, 135),
      };
      runs = base + _rand.nextInt(range);
      wickets = _rand.nextBool()
          ? 3 + _rand.nextInt(5)
          : 7 + _rand.nextInt(4);
    }

    final balls = wickets >= 10
        ? (maxBalls * (0.60 + _rand.nextDouble() * 0.40))
            .round()
            .clamp(6, maxBalls)
        : maxBalls;

    return (runs: runs, wickets: wickets.clamp(0, 10), balls: balls);
  }

  static void _setBatting(
    List<Player> batting,
    int total,
    int wickets,
    List<Player> bowling,
  ) {
    final n = batting.length.clamp(0, 11);
    if (n == 0) return;
    // Only batters who actually went to the crease batted in the innings.
    final active = wickets >= 10 ? n : (wickets + 2).clamp(0, n);
    if (active == 0) return;

    // Position weights: top order scores most
    final weights = List.generate(active, (i) {
      if (i < 3) return 4.0 + _rand.nextDouble() * 4.0;
      if (i < 6) return 1.5 + _rand.nextDouble() * 2.0;
      if (i < 9) return 0.3 + _rand.nextDouble() * 0.8;
      return 0.05 + _rand.nextDouble() * 0.25;
    });

    final wSum = weights.reduce((a, b) => a + b);
    final runs = weights.map((w) => (w / wSum * total).round()).toList();

    // Fix rounding drift on index 0
    final diff = total - runs.reduce((a, b) => a + b);
    runs[0] = (runs[0] + diff).clamp(0, 999);

    for (int i = 0; i < active; i++) {
      final p = batting[i];
      p.hasPlayedInnings = true;
      p.battingPosition = i + 1;
      p.runsScored = runs[i].clamp(0, 250);

      final srPct = i < 3
          ? 100 + _rand.nextInt(70)   // top order: 100–170
          : 75 + _rand.nextInt(55);   // rest: 75–130
      p.ballsFaced = (p.runsScored / (srPct / 100.0))
          .round()
          .clamp(p.runsScored == 0 && i >= wickets ? 0 : 1, 200);
      p.fours = (p.runsScored / 22.0).floor().clamp(0, p.runsScored ~/ 4);
      p.sixes = (p.runsScored / 38.0).floor().clamp(0, p.runsScored ~/ 6);

      if (i < wickets) {
        p.isOut = true;
        p.dismissalInfo = _dismissal(bowling);
      }
    }
  }

  static String _dismissal(List<Player> bowling) {
    final bowlers = bowling
        .where((b) =>
            b.role == PlayerRole.bowler || b.role == PlayerRole.allRounder)
        .toList();
    final name = bowlers.isNotEmpty
        ? bowlers[_rand.nextInt(bowlers.length)].name
        : bowling[_rand.nextInt(bowling.length)].name;
    const modes = ['b', 'c sub b', 'lbw b', 'c&b'];
    return '${modes[_rand.nextInt(modes.length)]} $name';
  }

  static void _setBowling(
    List<Player> bowling,
    int totalRuns,
    int wickets,
    int balls,
    int setSize,
    int maxBowlerSets,
  ) {
    final candidates = bowling
        .where((b) =>
            b.role == PlayerRole.bowler ||
            (b.role == PlayerRole.allRounder && b.bowlerType != null))
        .toList();
    if (candidates.isEmpty) candidates.addAll(bowling.take(5));

    final totalSets = balls ~/ setSize;
    final minBowlers = ((totalSets + maxBowlerSets - 1) ~/ maxBowlerSets).clamp(1, 11);
    final count = minBowlers.clamp(1, candidates.length);
    candidates.shuffle(_rand);
    final bowlers = candidates.take(count).toList();

    final baseSets = count > 0 ? totalSets ~/ count : 0;
    final extra = totalSets - baseSets * count;

    final wkDist = _distribute(wickets, count);
    final runsDist = _distribute(totalRuns, count);

    for (int i = 0; i < bowlers.length; i++) {
      final p = bowlers[i];
      final sets = (baseSets + (i < extra ? 1 : 0)).clamp(0, maxBowlerSets);
      p.bowlingPosition = i + 1;
      p.ballsBowled = sets * setSize;
      p.wicketsTaken = wkDist[i];
      p.runsConceded = runsDist[i];
      p.maidens = (sets >= 2 && p.runsConceded < sets * 4)
          ? _rand.nextInt((sets ~/ 2).clamp(1, 3))
          : 0;
    }
  }

  static List<int> _distribute(int total, int n) {
    if (n == 0) return [];
    final result = List.filled(n, 0);
    var remaining = total;
    for (int i = 0; i < n - 1; i++) {
      final share =
          ((remaining / (n - i)) * (0.5 + _rand.nextDouble())).round()
              .clamp(0, remaining);
      result[i] = share;
      remaining -= share;
    }
    result[n - 1] = remaining.clamp(0, total);
    return result;
  }

  static Innings _buildInn(
      List<Player> bat, List<Player> bowl, int runs, int wk, int balls) {
    final inn = Innings(bat, bowl);
    inn.totalRuns = runs;
    inn.wickets = wk;
    inn.balls = balls;
    inn.isComplete = true;
    inn.strikerIndex = 0;
    inn.nonStrikerIndex = 1;
    inn.nextBatsmanIndex = (wk + 2).clamp(2, 10);
    inn.currentBowlerIndex = 0;
    return inn;
  }
}

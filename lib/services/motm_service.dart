import '../models.dart';
import '../tournament_models.dart';

/// The result of a Man of the Match calculation — who won and their key stats.
class MotmResult {
  final String playerName;
  final String teamName;
  final String statsLine;
  final PlayerRole role;
  final bool isWicketKeeper;

  const MotmResult({
    required this.playerName,
    required this.teamName,
    required this.statsLine,
    required this.role,
    required this.isWicketKeeper,
  });

  String get roleLabel {
    if (isWicketKeeper && role == PlayerRole.batter) return 'Batter (WK)';
    return switch (role) {
      PlayerRole.batter => 'Batter',
      PlayerRole.bowler => 'Bowler',
      PlayerRole.allRounder =>
        isWicketKeeper ? 'All-Rounder (WK)' : 'All-Rounder',
    };
  }
}

/// Calculates Man of the Match (and Man of the Tournament) using a weighted
/// point system: runs, strike rate, wickets, economy rate, catches, etc.
class MotmService {
  // ── Per-match scoring ─────────────────────────────────────────────────────

  static double _battingScore(Player p) {
    if (!p.hasPlayedInnings && p.ballsFaced == 0) return 0;
    double s = p.runsScored * 2.0 + p.fours * 0.25 + p.sixes * 1.0;
    if (p.runsScored >= 100) { s += 35; }
    else if (p.runsScored >= 50) { s += 15; }
    if (!p.isOut) { s += 5; }
    if (p.ballsFaced > 0 && p.runsScored >= 15) {
      final sr = p.strikeRate;
      if (sr >= 200) { s += 20; }
      else if (sr >= 150) { s += 10; }
      else if (sr >= 120) { s += 3; }
    }
    return s;
  }

  static double _bowlingScore(Player p) {
    if (p.ballsBowled == 0) return 0;
    double s = p.wicketsTaken * 20.0 + p.maidens * 5;
    if (p.wicketsTaken >= 5) { s += 30; }
    else if (p.wicketsTaken >= 3) { s += 10; }
    if (p.ballsBowled >= 12) {
      final eco = p.economy;
      if (eco <= 5.0) { s += 15; }
      else if (eco <= 7.0) { s += 5; }
    }
    return s;
  }

  static double _score(Player p) => switch (p.role) {
        PlayerRole.allRounder => _battingScore(p) + _bowlingScore(p),
        PlayerRole.bowler when !p.isWicketKeeper => _bowlingScore(p),
        _ => _battingScore(p),
      };

  static String _singleStatsLine(Player p, int setSize) {
    final parts = <String>[];
    if (p.hasPlayedInnings || p.ballsFaced > 0) {
      var line = '${p.runsScored}${p.isOut ? '' : '*'} (${p.ballsFaced}b)';
      final ex = [
        if (p.fours > 0) '${p.fours}×4',
        if (p.sixes > 0) '${p.sixes}×6',
      ];
      if (ex.isNotEmpty) line += ' · ${ex.join(', ')}';
      parts.add(line);
    }
    if (p.ballsBowled > 0) {
      final ov = p.setsString(setSize);
      parts.add('${p.wicketsTaken}/${p.runsConceded} ($ov ov)');
    }
    return parts.join(' · ');
  }

  /// Man of the Match for a single completed [MatchState].
  static MotmResult? calculateMotm(MatchState ms) {
    if (ms.setup.isTest) {
      return calculateMott([
        TournamentMatch(
            team1Name: ms.setup.team1Name,
            team2Name: ms.setup.team2Name,
            phase: 'Test')
          ..result = ms,
      ]);
    }
    final all = [
      ...ms.team1Players.map((p) => (p, ms.setup.team1Name)),
      ...ms.team2Players.map((p) => (p, ms.setup.team2Name)),
    ].where((x) => x.$1.hasPlayedInnings || x.$1.ballsBowled > 0).toList();

    if (all.isEmpty) return null;
    all.sort((a, b) => _score(b.$1).compareTo(_score(a.$1)));
    final (p, team) = all.first;
    return MotmResult(
      playerName: p.name,
      teamName: team,
      statsLine: _singleStatsLine(p, ms.setup.setSize),
      role: p.role,
      isWicketKeeper: p.isWicketKeeper,
    );
  }

  // ── Tournament-aggregate scoring ──────────────────────────────────────────

  /// Weighted aggregate score matching Man of the Tournament ranking.
  static double aggregateImpactScore({
    required PlayerRole role,
    required bool isWicketKeeper,
    required int totalRuns,
    required int totalBalls,
    required int fours,
    required int sixes,
    required int hundreds,
    required int fifties,
    required int notOuts,
    required int wickets,
    required int fiveWickets,
    required int maidens,
    required int ballsBowled,
    required int runsConceded,
    required double weightedOvers,
  }) {
    double bat() {
      double s = totalRuns * 2.0 + fours * 0.25 + sixes * 1.0;
      s += hundreds * 35 + fifties * 15 + notOuts * 5;
      if (totalBalls > 0 && totalRuns >= 30) {
        final sr = totalRuns / totalBalls * 100;
        if (sr >= 200) {
          s += 20;
        } else if (sr >= 150) {
          s += 10;
        } else if (sr >= 120) {
          s += 3;
        }
      }
      return s;
    }

    double bowl() {
      double s = wickets * 20.0 + fiveWickets * 30 + maidens * 5;
      if (ballsBowled >= 12) {
        final eco = weightedOvers > 0 ? runsConceded / weightedOvers : 0.0;
        if (eco <= 5.0) {
          s += 20;
        } else if (eco <= 7.0) {
          s += 8;
        }
      }
      return s;
    }

    return switch (role) {
      PlayerRole.allRounder => bat() + bowl(),
      PlayerRole.bowler when !isWicketKeeper => bowl(),
      _ => bat(),
    };
  }

  static double _aggScore(_AggPlayer a) => aggregateImpactScore(
        role: a.role,
        isWicketKeeper: a.isWicketKeeper,
        totalRuns: a.totalRuns,
        totalBalls: a.totalBalls,
        fours: a.fours,
        sixes: a.sixes,
        hundreds: a.hundreds,
        fifties: a.fifties,
        notOuts: a.notOuts,
        wickets: a.wickets,
        fiveWickets: a.fiveWickets,
        maidens: a.maidens,
        ballsBowled: a.ballsBowled,
        runsConceded: a.runsConceded,
        weightedOvers: a.weightedOvers,
      );

  static String _aggStatsLine(_AggPlayer a) {
    final parts = <String>[];
    if (a.totalRuns > 0 || a.totalBalls > 0) {
      final buf = StringBuffer('${a.totalRuns} runs');
      if (a.highScore > 0) buf.write(' · HS ${a.highScore}');
      if (a.hundreds > 0) buf.write(' · ${a.hundreds}×100');
      if (a.fifties > 0) buf.write(' · ${a.fifties}×50');
      parts.add(buf.toString());
    }
    if (a.ballsBowled > 0) {
      final eco = a.weightedOvers > 0 ? a.runsConceded / a.weightedOvers : 0.0;
      parts.add('${a.wickets} wkts · Eco ${eco.toStringAsFixed(1)}');
    }
    return parts.join(' · ');
  }

  /// Man of the Tournament from all played [TournamentMatch] objects.
  static MotmResult? calculateMott(List<TournamentMatch> matches) {
    final map = <String, _AggPlayer>{};
    for (final m in matches) {
      final ms = m.result;
      if (ms == null) continue;
      final setSize = ms.setup.setSize;
      void aggBatting(List<Player> players, String team) {
        for (final p in players) {
          if (!p.hasPlayedInnings && p.ballsFaced == 0) continue;
          final a = map.putIfAbsent(
            '$team\x00${p.name}',
            () => _AggPlayer(p.name, team, p.role, p.isWicketKeeper),
          );
          a.totalRuns += p.runsScored;
          a.totalBalls += p.ballsFaced;
          a.fours += p.fours;
          a.sixes += p.sixes;
          if (p.runsScored >= 100) { a.hundreds++; }
          else if (p.runsScored >= 50) { a.fifties++; }
          if (!p.isOut) { a.notOuts++; }
          if (p.runsScored > a.highScore) { a.highScore = p.runsScored; }
        }
      }
      void aggBowling(List<Player> players, String team) {
        for (final p in players) {
          if (p.ballsBowled == 0) continue;
          final a = map.putIfAbsent(
            '$team\x00${p.name}',
            () => _AggPlayer(p.name, team, p.role, p.isWicketKeeper),
          );
          a.wickets += p.wicketsTaken;
          a.runsConceded += p.runsConceded;
          a.ballsBowled += p.ballsBowled;
          a.weightedOvers += p.ballsBowled / setSize;
          a.maidens += p.maidens;
          if (p.wicketsTaken >= 5) a.fiveWickets++;
        }
      }

      if (ms.setup.isTest) {
        aggBatting(ms.innings1.battingTeamPlayers, ms.battingTeamIn(1));
        aggBowling(ms.innings1.bowlingTeamPlayers, ms.bowlingTeamIn(1));
        if (ms.currentInnings >= 2) {
          aggBatting(ms.innings2.battingTeamPlayers, ms.battingTeamIn(2));
          aggBowling(ms.innings2.bowlingTeamPlayers, ms.bowlingTeamIn(2));
        }
        if (ms.innings3 != null) {
          aggBatting(ms.innings3!.battingTeamPlayers, ms.battingTeamIn(3));
          aggBowling(ms.innings3!.bowlingTeamPlayers, ms.bowlingTeamIn(3));
        }
        if (ms.innings4 != null) {
          aggBatting(ms.innings4!.battingTeamPlayers, ms.battingTeamIn(4));
          aggBowling(ms.innings4!.bowlingTeamPlayers, ms.bowlingTeamIn(4));
        }
      } else {
        aggBatting(ms.team1Players, ms.setup.team1Name);
        aggBowling(ms.team1Players, ms.setup.team1Name);
        aggBatting(ms.team2Players, ms.setup.team2Name);
        aggBowling(ms.team2Players, ms.setup.team2Name);
      }
    }

    if (map.isEmpty) return null;
    final ranked = map.values.toList()
      ..sort((a, b) => _aggScore(b).compareTo(_aggScore(a)));
    final best = ranked.first;
    return MotmResult(
      playerName: best.name,
      teamName: best.team,
      statsLine: _aggStatsLine(best),
      role: best.role,
      isWicketKeeper: best.isWicketKeeper,
    );
  }
}

class _AggPlayer {
  final String name;
  final String team;
  final PlayerRole role;
  final bool isWicketKeeper;
  int totalRuns = 0, totalBalls = 0, fours = 0, sixes = 0;
  int hundreds = 0, fifties = 0, notOuts = 0, highScore = 0;
  int wickets = 0, runsConceded = 0, ballsBowled = 0, maidens = 0, fiveWickets = 0;
  double weightedOvers = 0;
  _AggPlayer(this.name, this.team, this.role, this.isWicketKeeper);
}

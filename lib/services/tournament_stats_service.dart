import '../models.dart';
import '../tournament_models.dart';
import 'motm_service.dart';

/// Categories available in the tournament stats leaderboard.
enum StatCategory {
  mostRuns('Most Runs', 'Batting'),
  highestScore('Highest Score', 'Batting'),
  bestStrikeRate('Best SR', 'Batting'),
  mostFours('Most 4s', 'Batting'),
  mostSixes('Most 6s', 'Batting'),
  mostHundreds('Most 100s', 'Batting'),
  mostFifties('Most 50s', 'Batting'),
  mostWickets('Most Wickets', 'Bowling'),
  bestEconomy('Best Econ', 'Bowling'),
  bestBowling('Best Bowling', 'Bowling'),
  mostThreeFourHauls('3W / 4W Hauls', 'Bowling'),
  mostFiveWickets('Most 5W Hauls', 'Bowling'),
  mostMaidens('Most Maidens', 'Bowling'),
  mvp('Tournament MVP', 'Overall');

  final String label;
  final String group;
  const StatCategory(this.label, this.group);
}

/// One player's match-by-match contribution entry for drill-down views.
class PlayerMatchLog {
  final String phase;
  final String opponent;
  final String formatLabel;
  final String matchResult;
  final List<String> battingLines;
  final List<String> bowlingLines;
  final int runs;
  final int balls;
  final int wickets;
  final int runsConceded;

  const PlayerMatchLog({
    required this.phase,
    required this.opponent,
    required this.formatLabel,
    required this.matchResult,
    required this.battingLines,
    required this.bowlingLines,
    required this.runs,
    required this.balls,
    required this.wickets,
    required this.runsConceded,
  });

  bool get hasActivity => battingLines.isNotEmpty || bowlingLines.isNotEmpty;
}

/// Unified player statistics aggregate across a tournament or series.
class PlayerStatAggregate {
  final String name;
  final String team;
  PlayerRole role;
  bool isWicketKeeper;

  int matches = 0;

  // Batting
  int innings = 0;
  int totalRuns = 0;
  int totalBalls = 0;
  int fours = 0;
  int sixes = 0;
  int hundreds = 0;
  int fifties = 0;
  int ducks = 0;
  int highScore = 0;
  bool highScoreNotOut = false;
  int dismissals = 0;

  // Bowling
  int wickets = 0;
  int runsConceded = 0;
  int ballsBowled = 0;
  double weightedOvers = 0;
  int maidens = 0;
  int threeWickets = 0;
  int fourWickets = 0;
  int fiveWickets = 0;
  int bestWkts = 0;
  int bestRuns = 9999;

  int? _uniformSetSize;
  bool _mixedSetSizes = false;

  final List<PlayerMatchLog> matchLogs = [];

  PlayerStatAggregate(
    this.name,
    this.team, {
    this.role = PlayerRole.batter,
    this.isWicketKeeper = false,
  });

  void _recordSetSize(int setSize) {
    if (_uniformSetSize == null) {
      _uniformSetSize = setSize;
    } else if (_uniformSetSize != setSize) {
      _mixedSetSizes = true;
    }
  }

  int get notOuts => innings - dismissals;

  double? get battingAvg => dismissals == 0 ? null : totalRuns / dismissals;

  String get battingAvgDisplay =>
      battingAvg == null ? '-' : battingAvg!.toStringAsFixed(1);

  double get strikeRate => totalBalls == 0 ? 0 : (totalRuns / totalBalls) * 100;

  String get highScoreDisplay =>
      innings == 0 ? '-' : '$highScore${highScoreNotOut ? '*' : ''}';

  double? get bowlingAvg => wickets == 0 ? null : runsConceded / wickets;

  String get bowlingAvgDisplay =>
      bowlingAvg == null ? '-' : bowlingAvg!.toStringAsFixed(1);

  double get economy => weightedOvers == 0 ? 0 : runsConceded / weightedOvers;

  String get oversDisplay {
    if (ballsBowled == 0) return '0.0';
    if (_mixedSetSizes || _uniformSetSize == null) {
      return weightedOvers.toStringAsFixed(1);
    }
    final sz = _uniformSetSize!;
    return '${ballsBowled ~/ sz}.${ballsBowled % sz}';
  }

  String get bestBowlingDisplay =>
      wickets == 0 || bestRuns == 9999 ? '-' : '$bestWkts/$bestRuns';

  int get threeFourWickets => threeWickets + fourWickets;
  int get totalHauls => threeWickets + fourWickets + fiveWickets;

  double get impactPoints => MotmService.aggregateImpactScore(
        role: role,
        isWicketKeeper: isWicketKeeper,
        totalRuns: totalRuns,
        totalBalls: totalBalls,
        fours: fours,
        sixes: sixes,
        hundreds: hundreds,
        fifties: fifties,
        notOuts: notOuts,
        wickets: wickets,
        fiveWickets: fiveWickets,
        maidens: maidens,
        ballsBowled: ballsBowled,
        runsConceded: runsConceded,
        weightedOvers: weightedOvers,
      );
}

class _MatchPlayerScratch {
  final String key;
  final String name;
  final String team;
  final String opponent;
  final List<String> battingLines = [];
  final List<String> bowlingLines = [];
  int runs = 0;
  int balls = 0;
  int wickets = 0;
  int runsConceded = 0;

  _MatchPlayerScratch({
    required this.key,
    required this.name,
    required this.team,
    required this.opponent,
  });
}

/// Shared tournament aggregation and leaderboard ranking logic used by both
/// [TournamentHomeScreen] and [WatchLiveScreen].
class TournamentStatsService {
  static const int minBallsForSR = 10;
  static const double minOversForEcon = 2.0;

  /// Returns all completed fixtures across any tournament type in schedule order.
  static List<TournamentMatch> allPlayedMatches(AnyTournament tournament) {
    final out = <TournamentMatch>[];
    switch (tournament) {
      case SeriesHolder h:
        out.addAll(h.state.matches.where((m) => m.isPlayed));
      case TriSeriesHolder h:
        out.addAll(h.state.leagueMatches.where((m) => m.isPlayed));
        if (h.state.finalMatch?.isPlayed == true) out.add(h.state.finalMatch!);
      case BigTournamentHolder h:
        out.addAll(h.state.phase1Schedule.where((m) => m.isPlayed));
        out.addAll(h.state.phase2Schedule.where((m) => m.isPlayed));
        if (h.state.sf1?.isPlayed == true) out.add(h.state.sf1!);
        if (h.state.sf2?.isPlayed == true) out.add(h.state.sf2!);
        if (h.state.finalMatch?.isPlayed == true) out.add(h.state.finalMatch!);
      case MultiFormatSeriesHolder h:
        for (final seg in h.state.segments) {
          out.addAll(seg.matches.where((m) => m.isPlayed));
        }
      case InternationalCupHolder h:
        out.addAll(h.state.allPlayedMatches);
    }
    return out;
  }

  /// Aggregates player batting, bowling, fielding-haul, MVP, and per-match
  /// breakdown logs across [matches]. Handles 4-innings Tests and 5-ball Hundred sets.
  static List<PlayerStatAggregate> aggregate(List<TournamentMatch> matches) {
    final map = <String, PlayerStatAggregate>{};

    for (final match in matches) {
      final ms = match.result;
      if (ms == null) continue;

      final setSize = ms.setup.setSize;
      final seenInMatch = <String>{};
      final scratchMap = <String, _MatchPlayerScratch>{};

      _MatchPlayerScratch scratchFor(
          Player p, String teamName, String opponent) {
        final key = '$teamName\x00${p.name}';
        final agg = map.putIfAbsent(
          key,
          () => PlayerStatAggregate(
            p.name,
            teamName,
            role: p.role,
            isWicketKeeper: p.isWicketKeeper,
          ),
        );
        agg.role = p.role;
        agg.isWicketKeeper = agg.isWicketKeeper || p.isWicketKeeper;
        if (seenInMatch.add(key)) agg.matches++;

        return scratchMap.putIfAbsent(
          key,
          () => _MatchPlayerScratch(
            key: key,
            name: p.name,
            team: teamName,
            opponent: opponent,
          ),
        );
      }

      void processBatting(
          List<Player> players, String teamName, String opponent) {
        for (final p in players) {
          final sc = scratchFor(p, teamName, opponent);
          final agg = map[sc.key]!;
          if (p.hasPlayedInnings || p.ballsFaced > 0 || p.runsScored > 0) {
            agg.innings++;
            agg.totalRuns += p.runsScored;
            agg.totalBalls += p.ballsFaced;
            agg.fours += p.fours;
            agg.sixes += p.sixes;

            if (p.runsScored >= 100) {
              agg.hundreds++;
            } else if (p.runsScored >= 50) {
              agg.fifties++;
            } else if (p.runsScored == 0 && p.isOut) {
              agg.ducks++;
            }

            final notOut = !p.isOut;
            if (p.runsScored > agg.highScore ||
                (p.runsScored == agg.highScore &&
                    notOut &&
                    !agg.highScoreNotOut)) {
              agg.highScore = p.runsScored;
              agg.highScoreNotOut = notOut;
            }
            if (p.isOut) agg.dismissals++;

            sc.runs += p.runsScored;
            sc.balls += p.ballsFaced;
            sc.battingLines.add(
              '${p.runsScored}${notOut ? '*' : ''} (${p.ballsFaced})',
            );
          }
        }
      }

      void processBowling(
          List<Player> players, String teamName, String opponent) {
        for (final p in players) {
          final sc = scratchFor(p, teamName, opponent);
          final agg = map[sc.key]!;
          if (p.ballsBowled > 0) {
            agg.wickets += p.wicketsTaken;
            agg.runsConceded += p.runsConceded;
            agg.ballsBowled += p.ballsBowled;
            agg.weightedOvers += p.ballsBowled / setSize;
            agg.maidens += p.maidens;
            agg._recordSetSize(setSize);

            if (p.wicketsTaken >= 5) {
              agg.fiveWickets++;
            } else if (p.wicketsTaken == 4) {
              agg.fourWickets++;
            } else if (p.wicketsTaken == 3) {
              agg.threeWickets++;
            }

            if (p.wicketsTaken > agg.bestWkts ||
                (p.wicketsTaken == agg.bestWkts &&
                    p.wicketsTaken > 0 &&
                    p.runsConceded < agg.bestRuns)) {
              agg.bestWkts = p.wicketsTaken;
              agg.bestRuns = p.runsConceded;
            }

            sc.wickets += p.wicketsTaken;
            sc.runsConceded += p.runsConceded;
            sc.bowlingLines.add(
              '${p.wicketsTaken}/${p.runsConceded} (${p.setsString(setSize)})',
            );
          }
        }
      }

      if (ms.setup.isTest) {
        processBatting(
            ms.innings1.battingTeamPlayers, ms.battingTeamIn(1), ms.bowlingTeamIn(1));
        processBowling(
            ms.innings1.bowlingTeamPlayers, ms.bowlingTeamIn(1), ms.battingTeamIn(1));
        if (ms.currentInnings >= 2) {
          processBatting(
              ms.innings2.battingTeamPlayers, ms.battingTeamIn(2), ms.bowlingTeamIn(2));
          processBowling(
              ms.innings2.bowlingTeamPlayers, ms.bowlingTeamIn(2), ms.battingTeamIn(2));
        }
        if (ms.innings3 != null) {
          processBatting(
              ms.innings3!.battingTeamPlayers, ms.battingTeamIn(3), ms.bowlingTeamIn(3));
          processBowling(
              ms.innings3!.bowlingTeamPlayers, ms.bowlingTeamIn(3), ms.battingTeamIn(3));
        }
        if (ms.innings4 != null) {
          processBatting(
              ms.innings4!.battingTeamPlayers, ms.battingTeamIn(4), ms.bowlingTeamIn(4));
          processBowling(
              ms.innings4!.bowlingTeamPlayers, ms.bowlingTeamIn(4), ms.battingTeamIn(4));
        }
      } else {
        processBatting(ms.team1Players, ms.setup.team1Name, ms.setup.team2Name);
        processBowling(ms.team1Players, ms.setup.team1Name, ms.setup.team2Name);
        processBatting(ms.team2Players, ms.setup.team2Name, ms.setup.team1Name);
        processBowling(ms.team2Players, ms.setup.team2Name, ms.setup.team1Name);
      }

      for (final sc in scratchMap.values) {
        if (sc.battingLines.isEmpty && sc.bowlingLines.isEmpty) continue;
        map[sc.key]!.matchLogs.add(
              PlayerMatchLog(
                phase: match.phase,
                opponent: sc.opponent,
                formatLabel: ms.setup.formatLabel,
                matchResult: ms.matchResult,
                battingLines: sc.battingLines,
                bowlingLines: sc.bowlingLines,
                runs: sc.runs,
                balls: sc.balls,
                wickets: sc.wickets,
                runsConceded: sc.runsConceded,
              ),
            );
      }
    }

    return map.values.toList();
  }

  /// Filters and sorts [all] players according to the given [category].
  static List<PlayerStatAggregate> leaderboard(
    List<PlayerStatAggregate> all,
    StatCategory category,
  ) {
    final sorted = List<PlayerStatAggregate>.from(all);
    switch (category) {
      case StatCategory.mostRuns:
        sorted.removeWhere((p) => p.innings == 0 && p.totalRuns == 0);
        sorted.sort((a, b) {
          final r = b.totalRuns.compareTo(a.totalRuns);
          if (r != 0) return r;
          final avgComp = (b.battingAvg ?? b.totalRuns.toDouble())
              .compareTo(a.battingAvg ?? a.totalRuns.toDouble());
          if (avgComp != 0) return avgComp;
          return b.strikeRate.compareTo(a.strikeRate);
        });

      case StatCategory.highestScore:
        sorted.removeWhere((p) => p.innings == 0);
        sorted.sort((a, b) {
          final hs = b.highScore.compareTo(a.highScore);
          if (hs != 0) return hs;
          if (a.highScoreNotOut != b.highScoreNotOut) {
            return b.highScoreNotOut ? 1 : -1;
          }
          return b.totalRuns.compareTo(a.totalRuns);
        });

      case StatCategory.bestStrikeRate:
        sorted.removeWhere((p) => p.totalBalls < minBallsForSR);
        sorted.sort((a, b) {
          final sr = b.strikeRate.compareTo(a.strikeRate);
          if (sr != 0) return sr;
          return b.totalRuns.compareTo(a.totalRuns);
        });

      case StatCategory.mostFours:
        sorted.removeWhere((p) => p.fours == 0);
        sorted.sort((a, b) => b.fours != a.fours
            ? b.fours.compareTo(a.fours)
            : b.totalRuns.compareTo(a.totalRuns));

      case StatCategory.mostSixes:
        sorted.removeWhere((p) => p.sixes == 0);
        sorted.sort((a, b) => b.sixes != a.sixes
            ? b.sixes.compareTo(a.sixes)
            : b.totalRuns.compareTo(a.totalRuns));

      case StatCategory.mostHundreds:
        sorted.removeWhere((p) => p.hundreds == 0);
        sorted.sort((a, b) => b.hundreds != a.hundreds
            ? b.hundreds.compareTo(a.hundreds)
            : b.totalRuns.compareTo(a.totalRuns));

      case StatCategory.mostFifties:
        sorted.removeWhere((p) => p.fifties == 0);
        sorted.sort((a, b) => b.fifties != a.fifties
            ? b.fifties.compareTo(a.fifties)
            : b.totalRuns.compareTo(a.totalRuns));

      case StatCategory.mostWickets:
        sorted.removeWhere((p) => p.wickets == 0);
        sorted.sort((a, b) {
          final w = b.wickets.compareTo(a.wickets);
          if (w != 0) return w;
          return a.economy.compareTo(b.economy);
        });

      case StatCategory.bestEconomy:
        sorted.removeWhere((p) => p.weightedOvers < minOversForEcon);
        sorted.sort((a, b) {
          final e = a.economy.compareTo(b.economy);
          if (e != 0) return e;
          return b.wickets.compareTo(a.wickets);
        });

      case StatCategory.bestBowling:
        sorted.removeWhere((p) => p.wickets == 0);
        sorted.sort((a, b) {
          final bw = b.bestWkts.compareTo(a.bestWkts);
          if (bw != 0) return bw;
          final br = a.bestRuns.compareTo(b.bestRuns);
          if (br != 0) return br;
          return b.wickets.compareTo(a.wickets);
        });

      case StatCategory.mostThreeFourHauls:
        sorted.removeWhere((p) => p.threeFourWickets == 0);
        sorted.sort((a, b) {
          final h = b.threeFourWickets.compareTo(a.threeFourWickets);
          if (h != 0) return h;
          final f = b.fourWickets.compareTo(a.fourWickets);
          if (f != 0) return f;
          return b.wickets.compareTo(a.wickets);
        });

      case StatCategory.mostFiveWickets:
        sorted.removeWhere((p) => p.fiveWickets == 0);
        sorted.sort((a, b) => b.fiveWickets != a.fiveWickets
            ? b.fiveWickets.compareTo(a.fiveWickets)
            : b.wickets.compareTo(a.wickets));

      case StatCategory.mostMaidens:
        sorted.removeWhere((p) => p.maidens == 0);
        sorted.sort((a, b) => b.maidens != a.maidens
            ? b.maidens.compareTo(a.maidens)
            : a.economy.compareTo(b.economy));

      case StatCategory.mvp:
        sorted.removeWhere((p) => p.innings == 0 && p.ballsBowled == 0);
        sorted.sort((a, b) {
          final imp = b.impactPoints.compareTo(a.impactPoints);
          if (imp != 0) return imp;
          final r = b.totalRuns.compareTo(a.totalRuns);
          if (r != 0) return r;
          return b.wickets.compareTo(a.wickets);
        });
    }
    return sorted;
  }
}

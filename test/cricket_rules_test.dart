import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoreboard/database/app_database.dart';
import 'package:scoreboard/models.dart';
import 'package:scoreboard/services/match_simulator.dart';
import 'package:scoreboard/services/motm_service.dart';
import 'package:scoreboard/tournament_models.dart';

List<PlayerInfo> _squad(String prefix, {int count = 11}) => List.generate(
      count,
      (i) => PlayerInfo(
        name: '$prefix Player ${i + 1}',
        role: i < 5
            ? PlayerRole.batter
            : i < 7
                ? PlayerRole.allRounder
                : PlayerRole.bowler,
        bowlerType: i >= 5
            ? (i.isEven ? BowlerType.fast : BowlerType.spin)
            : null,
        isCaptain: i == 0,
        isWicketKeeper: i == 1,
      ),
    );

MatchSetup _makeSetup({
  MatchFormat format = MatchFormat.t20,
  int days = 5,
  bool isSuperOver = false,
  int? customOvers,
}) =>
    MatchSetup(
      team1Name: 'Alpha',
      team2Name: 'Beta',
      team1Players: _squad('Alpha'),
      team2Players: _squad('Beta'),
      format: format,
      days: days,
      isSuperOver: isSuperOver,
      customOvers: customOvers,
    );

void main() {
  group('Innings.ballTokenRuns', () {
    test('parses scoring, extras, and wicket tokens accurately', () {
      expect(Innings.ballTokenRuns('0'), 0);
      expect(Innings.ballTokenRuns('4'), 4);
      expect(Innings.ballTokenRuns('6'), 6);
      expect(Innings.ballTokenRuns('W'), 0);
      expect(Innings.ballTokenRuns('1+W'), 1);
      expect(Innings.ballTokenRuns('2+W'), 2);
      expect(Innings.ballTokenRuns('B2'), 2);
      expect(Innings.ballTokenRuns('LB3'), 3);
      expect(Innings.ballTokenRuns('WD'), 1);
      expect(Innings.ballTokenRuns('WD+2'), 3);
      expect(Innings.ballTokenRuns('WD+W'), 1);
      expect(Innings.ballTokenRuns('NB'), 1);
      expect(Innings.ballTokenRuns('NB+4'), 5);
      expect(Innings.ballTokenRuns('NB+B2'), 3);
      expect(Innings.ballTokenRuns('NB+LB1'), 2);
      expect(Innings.ballTokenRuns('NB+1+W'), 2);
    });
  });

  group('Format & MatchSetup rules', () {
    test('The Hundred uses 5-ball sets and 100 total balls', () {
      final setup = _makeSetup(format: MatchFormat.hundred);
      expect(setup.setSize, 5);
      expect(setup.effectiveOvers, 20);
      expect(setup.ballsPerInnings, 100);
      expect(setup.maxWickets, 10);

      final ms = MatchState(setup)..startInnings();
      ms.currentInningsObj.balls = 5;
      expect(ms.currentInningsObj.isSetCompleteFor(setup.setSize), isTrue);
      expect(ms.currentInningsObj.oversDisplayFor(setup.setSize), '1.0');
    });

    test('T10 uses 6-ball overs and 60 total balls', () {
      final setup = _makeSetup(format: MatchFormat.t10);
      expect(setup.setSize, 6);
      expect(setup.effectiveOvers, 10);
      expect(setup.ballsPerInnings, 60);
    });

    test('Super Over enforces 2 wickets and custom overs override', () {
      final setup = _makeSetup(
        format: MatchFormat.t20,
        isSuperOver: true,
        customOvers: 1,
      );
      expect(setup.maxWickets, 2);
      expect(setup.effectiveOvers, 1);
      expect(setup.ballsPerInnings, 6);
    });

    test('Test follow-on thresholds vary by match duration', () {
      expect(_makeSetup(format: MatchFormat.test, days: 5).followOnThreshold, 200);
      expect(_makeSetup(format: MatchFormat.test, days: 4).followOnThreshold, 150);
      expect(_makeSetup(format: MatchFormat.test, days: 3).followOnThreshold, 150);
    });
  });

  group('Test match follow-on & separate innings stats', () {
    test('follow-on reverses 3rd & 4th innings teams and calculates target', () {
      final ms = MatchState(_makeSetup(format: MatchFormat.test, days: 5));
      ms.team1BatsFirst = true;

      ms.currentInnings = 1;
      ms.startInnings();
      ms.innings1.totalRuns = 450;
      ms.innings1.wickets = 10;

      ms.currentInnings = 2;
      ms.startInnings();
      ms.innings2.totalRuns = 200; // 250 behind >= 200 threshold
      ms.innings2.wickets = 10;

      expect(ms.canEnforceFollowOn, isTrue);

      ms.followOnEnforced = true;
      expect(ms.battingTeamIn(3), 'Beta');
      expect(ms.bowlingTeamIn(3), 'Alpha');
      expect(ms.battingTeamIn(4), 'Alpha');
      expect(ms.bowlingTeamIn(4), 'Beta');

      ms.currentInnings = 3;
      ms.startInnings();
      ms.innings3!.totalRuns = 310;
      ms.innings3!.battingTeamPlayers[0].runsScored = 120;

      // Innings 3 uses cloned Player list so 1st innings batting stats are intact
      expect(ms.innings2.battingTeamPlayers[0].runsScored, 0);
      expect(ms.innings3!.battingTeamPlayers[0].runsScored, 120);

      ms.currentInnings = 4;
      ms.startInnings();
      // Beta totaled 200 + 310 = 510; Alpha scored 450 in 1st => target = 61
      expect(ms.target, 61);
    });
  });

  group('Tournament standings & NRR', () {
    test('Hundred NRR divides balls by setSize = 5 and honors all-out quota', () {
      final group = TournamentGroup(
        name: 'Group A',
        teamNames: ['Alpha', 'Beta'],
        advanceCount: 1,
      )..generateMatches();

      final ms = MatchState(_makeSetup(format: MatchFormat.hundred));
      ms.team1BatsFirst = true;
      ms.currentInnings = 1;
      ms.startInnings();
      ms.innings1.totalRuns = 100;
      ms.innings1.balls = 50; // 10.0 sets -> 10.000 runs/set
      ms.innings1.wickets = 4;

      ms.currentInnings = 2;
      ms.startInnings();
      ms.innings2.totalRuns = 50;
      ms.innings2.balls = 40; // all out -> counted as full 100 balls = 20.0 sets -> 2.500
      ms.innings2.wickets = 10;

      ms.matchOver = true;
      ms.winnerName = 'Alpha';
      ms.matchResult = 'Alpha won by 50 runs';
      group.matches.first.result = ms;

      final standings = group.computedStandings(ms.setup.ballsPerInnings);
      expect(standings[0].teamName, 'Alpha');
      expect(standings[0].won, 1);
      expect(standings[0].points, 2);
      expect(standings[0].nrr, closeTo(7.5, 0.001));
    });

    test('Drawn match marks isDraw true and isTie false', () {
      final match = TournamentMatch(
        team1Name: 'Alpha',
        team2Name: 'Beta',
        phase: 'Test 1',
      );
      final ms = MatchState(_makeSetup(format: MatchFormat.test));
      ms.matchOver = true;
      ms.matchResult = 'Match Drawn';
      match.result = ms;

      expect(match.isDraw, isTrue);
      expect(match.isTie, isFalse);
    });
  });

  group('Database round-trip & Simulator', () {
    test('AppDatabase preserves extended match, innings & Test fields', () async {
      SharedPreferences.setMockInitialValues({});
      final ms = MatchState(_makeSetup(format: MatchFormat.test, days: 4));
      ms.team1BatsFirst = true;
      ms.currentInnings = 1;
      ms.startInnings();
      ms.innings1.totalRuns = 380;
      ms.innings1.declared = true;
      ms.innings1.bowlingTeamPlayers[0].lastOverStartRuns = 14;
      ms.innings1.partnershipStartRuns = 250;
      ms.innings1.partnershipStartBalls = 310;
      ms.innings1.partnershipStartStats = {0: (runs: 95, balls: 130)};

      ms.currentInnings = 2;
      ms.startInnings();
      ms.innings2.totalRuns = 180;
      ms.innings2.wickets = 10;
      ms.followOnEnforced = true;

      ms.currentInnings = 3;
      ms.startInnings();
      ms.innings3!.battingTeamPlayers[0].runsScored = 77;

      await AppDatabase.saveMatch(ms);
      final loaded = await AppDatabase.loadMatch();
      expect(loaded, isNotNull);
      expect(loaded!.followOnEnforced, isTrue);
      expect(loaded.innings1.declared, isTrue);
      expect(loaded.innings1.bowlingTeamPlayers[0].lastOverStartRuns, 14);
      expect(loaded.innings1.partnershipStartRuns, 250);
      expect(loaded.innings1.partnershipStartBalls, 310);
      expect(loaded.innings1.partnershipStartStats[0], (runs: 95, balls: 130));
      expect(loaded.innings3, isNotNull);
      expect(loaded.innings3!.battingTeamPlayers[0].runsScored, 77);
      expect(loaded.innings2.battingTeamPlayers[0].runsScored, 0);
    });

    test('MatchSimulator and MotmService support every format cleanly', () {
      final t1 = TournamentTeam(name: 'Alpha', players: _squad('Alpha'));
      final t2 = TournamentTeam(name: 'Beta', players: _squad('Beta'));

      for (final fmt in MatchFormat.values) {
        final ms = MatchSimulator.simulate(t1, t2, format: fmt, overs: 20);
        expect(ms.matchOver, isTrue);
        expect(ms.matchResult, isNotEmpty);
        final motm = MotmService.calculateMotm(ms);
        expect(motm, isNotNull);
        expect(motm!.playerName, isNotEmpty);
      }
    });
  });
}

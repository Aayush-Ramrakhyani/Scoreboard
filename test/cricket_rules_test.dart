import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoreboard/database/app_database.dart';
import 'package:scoreboard/models.dart';
import 'package:scoreboard/services/email_otp_service.dart';
import 'package:scoreboard/services/match_simulator.dart';
import 'package:scoreboard/services/motm_service.dart';
import 'package:scoreboard/services/tournament_stats_service.dart';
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

  group('TournamentStatsService', () {
    test('aggregates Test 4 innings, Hundred 5-ball sets, HS*, and filters zeros',
        () {
      // Test match: Alpha Player 1 scores 45 (out) & 82* (not out) across Test innings
      final testSetup = _makeSetup(format: MatchFormat.test);
      final testMs = MatchState(testSetup)..team1BatsFirst = true;
      testMs.currentInnings = 1;
      testMs.startInnings();
      testMs.innings1.battingTeamPlayers[0]
        ..hasPlayedInnings = true
        ..runsScored = 45
        ..ballsFaced = 50
        ..fours = 5
        ..isOut = true;
      testMs.innings1.bowlingTeamPlayers[6]
        ..ballsBowled = 24
        ..runsConceded = 20
        ..wicketsTaken = 4
        ..maidens = 1;
      testMs.currentInnings = 2;
      testMs.startInnings();
      testMs.currentInnings = 3;
      testMs.startInnings();
      testMs.innings3!.battingTeamPlayers[0]
        ..hasPlayedInnings = true
        ..runsScored = 82
        ..ballsFaced = 90
        ..sixes = 2
        ..isOut = false;
      testMs.innings3!.battingTeamPlayers[1]
        ..hasPlayedInnings = true
        ..runsScored = 82
        ..ballsFaced = 80
        ..isOut = true;
      testMs.matchOver = true;
      testMs.matchResult = 'Alpha won by 5 wickets';
      final testMatch = TournamentMatch(
          team1Name: 'Alpha', team2Name: 'Beta', phase: 'Test 1')
        ..result = testMs;

      // Hundred match: Beta Player 7 bowls 10 balls (2.0 sets), takes 3W for 10 runs
      final hunSetup = _makeSetup(format: MatchFormat.hundred);
      final hunMs = MatchState(hunSetup)..team1BatsFirst = true;
      hunMs.currentInnings = 1;
      hunMs.startInnings();
      hunMs.innings1.bowlingTeamPlayers[7]
        ..ballsBowled = 10
        ..runsConceded = 10
        ..wicketsTaken = 3;
      hunMs.innings1.battingTeamPlayers[2]
        ..hasPlayedInnings = true
        ..runsScored = 65
        ..ballsFaced = 25
        ..isOut = false;
      hunMs.matchOver = true;
      hunMs.matchResult = 'Alpha won by 10 runs';
      final hunMatch = TournamentMatch(
          team1Name: 'Alpha', team2Name: 'Beta', phase: 'Hundred 1')
        ..result = hunMs;

      final agg = TournamentStatsService.aggregate([testMatch, hunMatch]);

      final alphaBat1 = agg.firstWhere((p) => p.name == 'Alpha Player 1');
      expect(alphaBat1.matches, 2); // appeared in both matches
      expect(alphaBat1.innings, 2); // Test 1st + 2nd innings (DNB in Hundred)
      expect(alphaBat1.totalRuns, 127);
      expect(alphaBat1.dismissals, 1);
      expect(alphaBat1.battingAvg, closeTo(127.0, 0.001));
      expect(alphaBat1.highScoreDisplay, '82*');
      expect(alphaBat1.matchLogs.first.battingLines, ['45 (50)', '82* (90)']);

      // Undefeated batter shows '-' average instead of totalRuns
      final alphaBat3 = agg.firstWhere((p) => p.name == 'Alpha Player 3');
      expect(alphaBat3.dismissals, 0);
      expect(alphaBat3.battingAvg, isNull);
      expect(alphaBat3.battingAvgDisplay, '-');

      // Hundred bowler uses 5-ball sets for oversDisplay & economy
      final hunBowler = agg.firstWhere((p) => p.name == 'Beta Player 8');
      expect(hunBowler.threeWickets, 1);
      expect(hunBowler.oversDisplay, '2.0');
      expect(hunBowler.economy, closeTo(5.0, 0.001));
      expect(hunBowler.bestBowlingDisplay, '3/10');

      // Highest score ranks 82* ahead of 82 (out)
      final hsBoard =
          TournamentStatsService.leaderboard(agg, StatCategory.highestScore);
      expect(hsBoard[0].name, 'Alpha Player 1');
      expect(hsBoard[1].name, 'Alpha Player 2');

      // Zero-exclusion filters & MVP alignment with MotmService
      final sixBoard =
          TournamentStatsService.leaderboard(agg, StatCategory.mostSixes);
      expect(sixBoard.every((p) => p.sixes > 0), isTrue);

      final hauls34 = TournamentStatsService.leaderboard(
          agg, StatCategory.mostThreeFourHauls);
      expect(hauls34.length, 2); // Beta Player 7 (4W) and Beta Player 8 (3W)
      expect(hauls34[0].fourWickets, 1);

      final mott = MotmService.calculateMott([testMatch, hunMatch]);
      final mvpBoard =
          TournamentStatsService.leaderboard(agg, StatCategory.mvp);
      expect(mvpBoard.first.name, mott!.playerName);
    });
  });

  group('EmailOtpService', () {
    test('validates email and 6-digit OTP before calling server', () async {
      final client = MockClient((_) async => http.Response('{}', 200));
      final svc = EmailOtpService(client: client, baseUrl: 'https://example.test');

      expect(
        () => svc.sendOtp(email: 'bad-email', mode: EmailOtpMode.login),
        throwsA(isA<EmailOtpException>()),
      );
      expect(
        () => svc.verifyOtp(
          email: 'user@example.com',
          otp: '12345',
          mode: EmailOtpMode.login,
        ),
        throwsA(isA<EmailOtpException>()),
      );
    });

    test('sendOtp and verifyOtp exchange normalized JSON & handle errors', () async {
      final requests = <({String path, Map<String, dynamic> body})>[];
      final client = MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        requests.add((path: req.url.path, body: body));
        if (req.url.path == '/sendEmailOtp') {
          if (body['mode'] == 'register' && body['email'] == 'dup@test.com') {
            return http.Response(
              jsonEncode({
                'code': 'email-already-in-use',
                'error': 'Email already registered — sign in instead',
              }),
              409,
              headers: const {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response(
            jsonEncode({'sent': true, 'cooldownSeconds': 60}),
            200,
          );
        }
        if (req.url.path == '/verifyEmailOtp') {
          if (body['otp'] != '482913') {
            return http.Response(
              jsonEncode({
                'code': 'invalid-otp',
                'error': 'Incorrect code (4 attempts left)',
              }),
              401,
            );
          }
          return http.Response(
            jsonEncode({
              'customToken': 'custom-jwt-token',
              'email': body['email'],
              'isNewUser': body['mode'] == 'register',
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final svc = EmailOtpService(client: client, baseUrl: 'https://api.test');

      // Duplicate register blocked before verification
      await expectLater(
        () => svc.sendOtp(email: 'DUP@Test.com', mode: EmailOtpMode.register),
        throwsA(predicate<EmailOtpException>(
            (e) => e.code == 'email-already-in-use')),
      );

      // Register sends normalized email + mode
      final sendRes = await svc.sendOtp(
        email: ' Player@Example.com ',
        mode: EmailOtpMode.register,
      );
      expect(sendRes.cooldownSeconds, 60);
      expect(requests.last.body, {
        'email': 'player@example.com',
        'mode': 'register',
      });

      // Wrong OTP surfaces server attempt warning
      await expectLater(
        () => svc.verifyOtp(
          email: 'player@example.com',
          otp: '000000',
          mode: EmailOtpMode.register,
        ),
        throwsA(predicate<EmailOtpException>(
            (e) => e.code == 'invalid-otp' && e.message.contains('4 attempts'))),
      );

      // Correct OTP returns customToken for Firebase signInWithCustomToken
      final verifyRes = await svc.verifyOtp(
        email: 'player@example.com',
        otp: '482913',
        mode: EmailOtpMode.register,
        displayName: 'Virat',
      );
      expect(verifyRes.customToken, 'custom-jwt-token');
      expect(verifyRes.isNewUser, isTrue);
      expect(verifyRes.email, 'player@example.com');
    });
  });
}

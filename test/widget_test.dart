import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoreboard/main.dart';
import 'package:scoreboard/models.dart';
import 'package:scoreboard/screens/login_screen.dart';
import 'package:scoreboard/screens/match_screen.dart';
import 'package:scoreboard/screens/toss_screen.dart';
import 'package:scoreboard/services/email_otp_service.dart';
import 'package:scoreboard/theme/app_theme.dart';
import 'package:scoreboard/tournament_models.dart';
import 'package:scoreboard/widgets/cricket_3d.dart';
import 'package:scoreboard/widgets/tournament_stats_view.dart';

List<PlayerInfo> _squad(String prefix) => List.generate(
      11,
      (i) => PlayerInfo(
        name: '$prefix ${i + 1}',
        role: i < 5
            ? PlayerRole.batter
            : i < 7
                ? PlayerRole.allRounder
                : PlayerRole.bowler,
        bowlerType: i >= 5 ? BowlerType.fast : null,
        isCaptain: i == 0,
        isWicketKeeper: i == 1,
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App launches through 3D SplashScreen to LoginScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CricketApp());
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.byType(CricketBall3D), findsOneWidget);
    expect(find.text('CRICKET'), findsOneWidget);
    expect(find.text('SCOREBOARD'), findsOneWidget);

    // Advance past _iconCtrl (900ms) and _runSequence pause (1200ms)
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();

    expect(find.text('Cricket Scoreboard'), findsOneWidget);
    expect(find.text('Continue Offline (Local Matches)'), findsOneWidget);
  });

  testWidgets('3D TossScreen displays team faces and landed side wins',
      (WidgetTester tester) async {
    final setup = MatchSetup(
      team1Name: 'India',
      team2Name: 'Australia',
      team1Players: _squad('IND'),
      team2Players: _squad('AUS'),
      format: MatchFormat.t20,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(extensions: const [CricketPalette.dark]),
        home: TossScreen(setup: setup),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SIDE 1'), findsOneWidget);
    expect(find.text('Gold: India'), findsOneWidget);
    expect(find.text('Silver: Australia'), findsOneWidget);
    expect(find.text('TAP TO FLIP'), findsOneWidget);

    // Tap the 3D coin to flip
    await tester.tap(find.text('TAP TO FLIP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    final side1Landed = find.text('SIDE 1').evaluate().isNotEmpty;
    final side2Landed = find.text('SIDE 2').evaluate().isNotEmpty;
    expect(side1Landed ^ side2Landed, isTrue);

    final landedTeam = side1Landed ? 'India' : 'Australia';
    expect(
      find.text('$landedTeam landed facing up & wins the toss!'),
      findsOneWidget,
    );
    expect(find.text('WINNER'), findsOneWidget);
    expect(find.text('${landedTeam.toUpperCase()} CHOSE TO...'), findsOneWidget);
  });

  testWidgets('3D celebration widgets paint without error',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Trophy3D(
                gold: Color(0xFFFBBF24),
                accent: Color(0xFF00C2FF),
                size: 84,
              ),
              CustomPaint(
                size: Size(260, 160),
                painter: WicketStumps3DPainter(
                  progress: 0.55,
                  accent: Color(0xFFF43F5E),
                  gold: Color(0xFFFBBF24),
                ),
              ),
              CustomPaint(
                size: Size(260, 120),
                painter: Confetti3DPainter(
                  progress: 0.45,
                  colors: [Color(0xFFFBBF24), Color(0xFF00C2FF)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Trophy3D), findsOneWidget);
  });

  testWidgets('MatchScreen plays 3D 50-run and 100-run celebrations',
      (WidgetTester tester) async {
    Future<void> verifyMilestone({
      required int startRuns,
      required String scoreButton,
      required String expectedHeadline,
      required String expectedBadge,
      required String expectedScoreChip,
    }) async {
      final setup = MatchSetup(
        team1Name: 'Alpha',
        team2Name: 'Beta',
        team1Players: _squad('Alpha'),
        team2Players: _squad('Beta'),
        format: MatchFormat.t20,
      );
      final ms = MatchState(setup)..startInnings();
      ms.currentInningsObj.striker.name = 'Virat';
      ms.currentInningsObj.striker.runsScored = startRuns;
      ms.currentInningsObj.striker.ballsFaced = 25;
      ms.currentInningsObj.totalRuns = startRuns;

      await tester.pumpWidget(
        MaterialApp(
          theme:
              ThemeData.dark().copyWith(extensions: const [CricketPalette.dark]),
          home: MatchScreen(
            key: ValueKey(startRuns),
            state: ms,
            isResuming: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(scoreButton).last);
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        ms.currentInningsObj.striker.runsScored,
        startRuns + int.parse(scoreButton),
      );
      expect(find.byType(MilestoneCelebration3D), findsOneWidget);
      expect(find.text(expectedHeadline), findsOneWidget);
      expect(find.text(expectedBadge), findsOneWidget);
      expect(find.text(expectedScoreChip), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    await verifyMilestone(
      startRuns: 48,
      scoreButton: '4',
      expectedHeadline: 'HALF-CENTURY!',
      expectedBadge: '50',
      expectedScoreChip: 'Virat · 52*',
    );
    await verifyMilestone(
      startRuns: 96,
      scoreButton: '6',
      expectedHeadline: 'CENTURY!',
      expectedBadge: '100',
      expectedScoreChip: 'Virat · 102*',
    );
  });

  testWidgets('MatchScreen plays 3D bowler haul for T20 3W, ODI 4W, Test 5W',
      (WidgetTester tester) async {
    Future<void> takeWicketAndVerify({
      required MatchFormat format,
      required String bowlerName,
      required int startWickets,
      required int runsConceded,
      required bool expectHaul,
      String? expectedTag,
      String? expectedBadge,
      String? expectedFigures,
    }) async {
      final setup = MatchSetup(
        team1Name: 'Alpha',
        team2Name: 'Beta',
        team1Players: _squad('Alpha'),
        team2Players: _squad('Beta'),
        format: format,
      );
      final ms = MatchState(setup)..startInnings();
      final inn = ms.currentInningsObj;
      inn.wickets = startWickets;
      inn.currentBowler.name = bowlerName;
      inn.currentBowler.wicketsTaken = startWickets;
      inn.currentBowler.runsConceded = runsConceded;

      await tester.pumpWidget(
        MaterialApp(
          theme:
              ThemeData.dark().copyWith(extensions: const [CricketPalette.dark]),
          home: MatchScreen(
            key: ValueKey('${format.name}-$startWickets'),
            state: ms,
            isResuming: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Wicket'));
      await tester.pumpAndSettle();
      final dropdown = find.byType(DropdownButton<int>);
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('3. Alpha 3').last);
      await tester.pumpAndSettle();
      final confirmBtn = find.text('Confirm Wicket');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(inn.currentBowler.wicketsTaken, startWickets + 1);
      if (expectHaul) {
        expect(find.byType(BowlingHaulCelebration3D), findsOneWidget);
        expect(find.text(expectedTag!), findsOneWidget);
        expect(find.text(expectedBadge!), findsOneWidget);
        expect(find.text(expectedFigures!), findsOneWidget);
      } else {
        expect(find.byType(BowlingHaulCelebration3D), findsNothing);
        expect(find.text('OUT!'), findsOneWidget);
      }

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    // Below ODI threshold (3W in ODI should not trigger haul celebration)
    await takeWicketAndVerify(
      format: MatchFormat.odi,
      bowlerName: 'Starc',
      startWickets: 2,
      runsConceded: 20,
      expectHaul: false,
    );

    // T20 3-wicket haul
    await takeWicketAndVerify(
      format: MatchFormat.t20,
      bowlerName: 'Bumrah',
      startWickets: 2,
      runsConceded: 18,
      expectHaul: true,
      expectedTag: 'T20 · 3-WICKET HAUL!',
      expectedBadge: '3W',
      expectedFigures: 'Bumrah · 3/18 (0.1 ov)',
    );

    // ODI 4-wicket haul
    await takeWicketAndVerify(
      format: MatchFormat.odi,
      bowlerName: 'Starc',
      startWickets: 3,
      runsConceded: 24,
      expectHaul: true,
      expectedTag: 'ODI · 4-WICKET HAUL!',
      expectedBadge: '4W',
      expectedFigures: 'Starc · 4/24 (0.1 ov)',
    );

    // Test 5-wicket haul
    await takeWicketAndVerify(
      format: MatchFormat.test,
      bowlerName: 'Ashwin',
      startWickets: 4,
      runsConceded: 35,
      expectHaul: true,
      expectedTag: 'TEST · FIVE-WICKET HAUL!',
      expectedBadge: '5W',
      expectedFigures: 'Ashwin · 5/35 (0.1 ov)',
    );
  });

  testWidgets('TournamentStatsView renders podium, team filters, and player logs cleanly on 360px phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final setup = MatchSetup(
      team1Name: 'Alpha',
      team2Name: 'Beta',
      team1Players: _squad('Alpha'),
      team2Players: _squad('Beta'),
      format: MatchFormat.t20,
    );
    final ms = MatchState(setup)..team1BatsFirst = true;
    ms.currentInnings = 1;
    ms.startInnings();
    ms.innings1.battingTeamPlayers[0]
      ..hasPlayedInnings = true
      ..runsScored = 74
      ..ballsFaced = 42
      ..fours = 7
      ..sixes = 3
      ..isOut = false;
    ms.innings1.battingTeamPlayers[1]
      ..hasPlayedInnings = true
      ..runsScored = 31
      ..ballsFaced = 24
      ..isOut = true;
    ms.innings1.bowlingTeamPlayers[7]
      ..ballsBowled = 24
      ..runsConceded = 22
      ..wicketsTaken = 3
      ..maidens = 1;
    ms.currentInnings = 2;
    ms.startInnings();
    ms.innings2.battingTeamPlayers[0]
      ..hasPlayedInnings = true
      ..runsScored = 49
      ..ballsFaced = 35
      ..isOut = true;
    ms.matchOver = true;
    ms.matchResult = 'Alpha won by 20 runs';

    final match = TournamentMatch(
      team1Name: 'Alpha',
      team2Name: 'Beta',
      phase: 'Match 1',
    )..result = ms;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: const [CricketPalette.light]),
        home: Scaffold(
          body: TournamentStatsView(playedMatches: [match]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Podium #1 displays Alpha 1 with 74 RUNS
    expect(find.text('Alpha 1'), findsOneWidget);
    expect(find.text('74'), findsOneWidget);

    // Filter by Beta team
    await tester.tap(find.text('Beta').first);
    await tester.pumpAndSettle();
    expect(find.text('Beta 1'), findsOneWidget);
    expect(find.text('Alpha 1'), findsNothing);

    // Clear filter and switch to Bowling -> 3W / 4W Hauls
    await tester.tap(find.text('All Teams'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bowling'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Best Econ'), const Offset(-260, 0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('3W / 4W Hauls'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3W / 4W Hauls'));
    await tester.pumpAndSettle();
    expect(find.text('HAULS'), findsOneWidget);
    expect(find.textContaining('3W 1'), findsOneWidget);
    expect(find.text('Beta 8'), findsOneWidget);

    // Tap player card to open drill-down sheet with match logs
    await tester.tap(find.text('Beta 8'));
    await tester.pumpAndSettle();
    expect(find.text('BOWLING'), findsOneWidget);
    expect(find.text('MATCH LOGS'), findsOneWidget);
    expect(find.text('vs Alpha'), findsOneWidget);
  });

  testWidgets('LoginScreen removes password and verifies email via 6-digit OTP',
      (WidgetTester tester) async {
    String? signedInToken;
    bool navigatedHome = false;
    var lastMode = '';

    final client = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      if (req.url.path == '/sendEmailOtp') {
        lastMode = body['mode'] as String;
        return http.Response(
          jsonEncode({'sent': true, 'cooldownSeconds': 60}),
          200,
        );
      }
      if (req.url.path == '/verifyEmailOtp') {
        if (body['otp'] != '654321') {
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
            'customToken': 'tok-verified-123',
            'email': body['email'],
            'isNewUser': body['mode'] == 'register',
          }),
          200,
        );
      }
      return http.Response('Error', 500);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(extensions: const [CricketPalette.dark]),
        home: LoginScreen(
          otpService: EmailOtpService(client: client, baseUrl: 'https://otp.test'),
          onTokenSignIn: (token) async => signedInToken = token,
          onAuthenticated: () => navigatedHome = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No Password field should exist anymore
    expect(find.text('Password'), findsNothing);
    expect(find.text('Send Login OTP'), findsOneWidget);

    // Switch to Register mode -> shows optional Name + Send Verification Code
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    expect(find.text('Name (optional)'), findsOneWidget);
    expect(find.text('Send Verification Code'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Name (optional)'),
      'Rohit',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'rohit@example.com',
    );
    await tester.tap(find.text('Send Verification Code'));
    await tester.pumpAndSettle();

    expect(lastMode, 'register');
    expect(find.text('rohit@example.com'), findsOneWidget);
    expect(find.text('Verify & Create Account'), findsOneWidget);
    expect(find.text('Resend code in 60s'), findsOneWidget);

    // Wrong 6-digit OTP auto-submits and surfaces error message
    await tester.enterText(find.byType(TextField), '111111');
    await tester.pumpAndSettle();
    expect(find.text('Incorrect code (4 attempts left)'), findsOneWidget);
    expect(navigatedHome, isFalse);

    // Valid 6-digit OTP signs in with custom token and completes registration
    await tester.enterText(find.byType(TextField), '654321');
    await tester.pumpAndSettle();
    expect(signedInToken, 'tok-verified-123');
    expect(navigatedHome, isTrue);
  });
}

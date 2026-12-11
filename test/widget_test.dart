import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoreboard/main.dart';
import 'package:scoreboard/models.dart';
import 'package:scoreboard/screens/match_screen.dart';
import 'package:scoreboard/screens/toss_screen.dart';
import 'package:scoreboard/theme/app_theme.dart';
import 'package:scoreboard/widgets/cricket_3d.dart';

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
}

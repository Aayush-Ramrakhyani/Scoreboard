import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scoreboard/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App launches through SplashScreen to LoginScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CricketApp());
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.text('CRICKET'), findsOneWidget);
    expect(find.text('SCOREBOARD'), findsOneWidget);

    // Advance past _iconCtrl (900ms) and _runSequence pause (1200ms)
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();

    expect(find.text('Cricket Scoreboard'), findsOneWidget);
    expect(find.text('Continue Offline (Local Matches)'), findsOneWidget);
  });
}

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../theme/app_theme.dart';
import '../widgets/tap_scale.dart';
import 'match_screen.dart';

/// Captures the toss result (winner + bat/field choice) with a true-3D
/// extruded two-sided coin carrying both team names: whichever team lands
/// face-up wins the toss.
class TossScreen extends StatefulWidget {
  final MatchSetup setup;
  final void Function(MatchState)? onMatchComplete;
  const TossScreen({super.key, required this.setup, this.onMatchComplete});

  @override
  State<TossScreen> createState() => _TossScreenState();
}

class _TossScreenState extends State<TossScreen>
    with SingleTickerProviderStateMixin {
  String? _tossWinner;
  String? _choice;
  bool _flipping = false;
  double _startAngle = 0.0;
  double _endAngle = 0.0;

  late final AnimationController _coinCtrl;
  late final Animation<double> _coinProgress;
  late final Animation<double> _coinBounce;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _coinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
    _coinProgress = CurvedAnimation(
      parent: _coinCtrl,
      curve: Curves.easeOutCubic,
    );
    _coinBounce = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: -72.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 44,
      ),
      TweenSequenceItem(
        tween: Tween(begin: -72.0, end: 0.0)
            .chain(CurveTween(curve: Curves.bounceOut)),
        weight: 56,
      ),
    ]).animate(_coinCtrl);
  }

  @override
  void dispose() {
    _coinCtrl.dispose();
    super.dispose();
  }

  double get _currentAngle {
    if (_coinCtrl.isAnimating || _flipping) {
      return _startAngle + (_endAngle - _startAngle) * _coinProgress.value;
    }
    return _endAngle;
  }

  Future<void> _flipCoin() async {
    if (_flipping) return;
    HapticFeedback.mediumImpact();

    final team2Wins = _rng.nextBool();
    final t1 = widget.setup.team1Name;
    final t2 = widget.setup.team2Name;

    // Start from whichever face is currently visible (0 mod 2pi or pi mod 2pi)
    final currentTurns = (_endAngle / pi).round();
    final start = currentTurns * pi;
    // Spin 6 or 7 half-turns so the final resting face matches team2Wins.
    final fullSpins = 3 + _rng.nextInt(2); // 3 or 4 full 2pi spins
    final targetFace = team2Wins ? pi : 0.0;
    final currentParity = currentTurns.isOdd ? pi : 0.0;
    final extraHalf = (targetFace - currentParity).abs() < 0.01 ? 0.0 : pi;
    final end = start + fullSpins * 2 * pi + extraHalf;

    setState(() {
      _flipping = true;
      _tossWinner = null;
      _choice = null;
      _startAngle = start;
      _endAngle = end;
    });

    await _coinCtrl.forward(from: 0.0);
    if (!mounted) return;

    // Normalize resting angle neatly to 0 (Team 1) or pi (Team 2)
    final landedBack = cos(_endAngle) < 0;
    final winner = landedBack ? t2 : t1;
    HapticFeedback.heavyImpact();
    setState(() {
      _flipping = false;
      _endAngle = landedBack ? pi : 0.0;
      _startAngle = _endAngle;
      _tossWinner = winner;
    });
  }

  void _selectManualWinner(String name) {
    if (_flipping) return;
    final isTeam2 = name == widget.setup.team2Name;
    setState(() {
      _tossWinner = name;
      _endAngle = isTeam2 ? pi : 0.0;
      _startAngle = _endAngle;
    });
  }

  void _proceed() {
    if (_tossWinner == null || _choice == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Please flip the coin (or select winner) and choice')),
      );
      return;
    }
    final state = MatchState(widget.setup);
    final team1WonToss = _tossWinner == widget.setup.team1Name;
    final choseBat = _choice == 'bat';
    state.team1BatsFirst =
        (team1WonToss && choseBat) || (!team1WonToss && !choseBat);
    state.startInnings();

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => MatchScreen(
          state: state,
          onMatchComplete: widget.onMatchComplete,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;
    final t1 = widget.setup.team1Name;
    final t2 = widget.setup.team2Name;

    return Scaffold(
      appBar: AppBar(title: const Text('Toss')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── 3D Two-Sided Coin Arena ───────────────────────────────────
                SizedBox(
                  height: 228,
                  child: Center(
                    child: TapScale(
                      haptic: true,
                      onTap: _flipCoin,
                      child: AnimatedBuilder(
                        animation: _coinCtrl,
                        builder: (_, __) {
                          final angle = _currentAngle;
                          final showBack = cos(angle) < 0;
                          final wobbleY = _flipping
                              ? sin(_coinCtrl.value * pi * 2.0) * 0.22
                              : 0.0;
                          final lift =
                              (_coinBounce.value.abs() / 72.0).clamp(0.0, 1.0);
                          final shadowW = 114.0 - lift * 46.0;
                          final shadowAlpha = 0.34 - lift * 0.22;
                          final teamOnFace = showBack ? t2 : t1;
                          final sideTag = showBack ? 'SIDE 2' : 'SIDE 1';
                          final faceShine = sin(angle);

                          // Extruded edge thickness offset perpendicular to viewer
                          final rimShiftY = -faceShine * 7.5;

                          return SizedBox(
                            width: 190,
                            height: 228,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                // Pitch ground shadow below coin
                                Positioned(
                                  bottom: 12,
                                  child: Container(
                                    width: shadowW,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(100),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: shadowAlpha),
                                          blurRadius: 20 - lift * 8,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Bouncing & spinning 3D coin stack
                                Transform.translate(
                                  offset: Offset(0, _coinBounce.value),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      // Metallic rim extrusion slices
                                      for (int s = 5; s >= 1; s--)
                                        Transform.translate(
                                          offset: Offset(
                                              0, rimShiftY * (s / 5.0)),
                                          child: Transform(
                                            alignment: Alignment.center,
                                            transform: Matrix4.identity()
                                              ..setEntry(3, 2, 0.0018)
                                              ..rotateY(wobbleY)
                                              ..rotateX(angle),
                                            child: Container(
                                              width: 152,
                                              height: 152,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: showBack
                                                    ? (s.isEven
                                                        ? const Color(0xFF475569)
                                                        : const Color(0xFF334155))
                                                    : (s.isEven
                                                        ? const Color(0xFFB45309)
                                                        : const Color(0xFF78350F)),
                                              ),
                                            ),
                                          ),
                                        ),
                                      // Active coin face
                                      Transform(
                                        alignment: Alignment.center,
                                        transform: Matrix4.identity()
                                          ..setEntry(3, 2, 0.0018)
                                          ..rotateY(wobbleY)
                                          ..rotateX(angle),
                                        child: _buildCoinFace(
                                          cp: cp,
                                          isTeam2: showBack,
                                          teamName: teamOnFace,
                                          sideTag: sideTag,
                                          glint: faceShine,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),

                // Two-side coin legend & toss result callout
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: _flipping
                      ? Padding(
                          key: const ValueKey('flipping'),
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            'Coin is in the air...',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cp.gold,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        )
                      : _tossWinner != null
                          ? Container(
                              key: ValueKey('won-$_tossWinner'),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: cp.goldSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: cp.gold.withValues(alpha: 0.45)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified,
                                      color: cp.gold, size: 16),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      '$_tossWinner landed facing up & wins the toss!',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: cp.gold,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Wrap(
                              key: const ValueKey('legend'),
                              alignment: WrapAlignment.center,
                              spacing: 10,
                              runSpacing: 6,
                              children: [
                                _coinLegendPill(
                                  label: 'Gold: $t1',
                                  dot: cp.gold,
                                  cs: cs,
                                ),
                                _coinLegendPill(
                                  label: 'Silver: $t2',
                                  dot: const Color(0xFFCBD5E1),
                                  cs: cs,
                                ),
                              ],
                            ),
                ),

                const SizedBox(height: 10),
                Text(
                  'Coin Toss',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap the 3D coin to flip — whichever team lands wins',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.55),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'OR SELECT WINNER MANUALLY',
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.55),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                _teamButton(cs, cp, t1),
                const SizedBox(height: 10),
                _teamButton(cs, cp, t2),
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: _tossWinner == null
                      ? const SizedBox(height: 24)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 22),
                            Text(
                              '${_tossWinner!.toUpperCase()} CHOSE TO...',
                              style: TextStyle(
                                color: cs.onSurface.withValues(alpha: 0.55),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _choiceButton(
                                      cs, cp, 'bat', Icons.sports_cricket),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child:
                                      _choiceButton(cs, cp, 'bowl', Icons.album),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                          ],
                        ),
                ),
                TapScale(
                  haptic: true,
                  onTap:
                      (_tossWinner != null && _choice != null) ? _proceed : null,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _proceed,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        textStyle: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      child: const Text('Start Match'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCoinFace({
    required CricketPalette cp,
    required bool isTeam2,
    required String teamName,
    required String sideTag,
    required double glint,
  }) {
    final colors = isTeam2
        ? const [
            Color(0xFFF8FAFC),
            Color(0xFFCBD5E1),
            Color(0xFF64748B),
          ]
        : [
            const Color(0xFFFEF08A),
            cp.gold,
            const Color(0xFFB45309),
          ];
    final rimColor = isTeam2
        ? const Color(0xFFE2E8F0)
        : Colors.amberAccent.withValues(alpha: 0.88);
    final inkColor = isTeam2 ? const Color(0xFF0F172A) : const Color(0xFF1F1202);
    final alignOffset = Alignment(-0.35 + glint * 0.35, -0.38 - glint * 0.25);

    return Container(
      width: 152,
      height: 152,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: alignOffset,
          radius: 0.95,
          colors: colors,
          stops: const [0.0, 0.58, 1.0],
        ),
        border: Border.all(color: rimColor, width: 3.5),
        boxShadow: [
          BoxShadow(
            color: (isTeam2 ? const Color(0xFF94A3B8) : cp.gold)
                .withValues(alpha: 0.34),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()..rotateX(isTeam2 ? pi : 0),
        child: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: inkColor.withValues(alpha: 0.28),
              width: 1.4,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: inkColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  sideTag,
                  style: TextStyle(
                    color: inkColor.withValues(alpha: 0.8),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 112),
                      child: Text(
                        teamName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: inkColor,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _flipping
                    ? '•••'
                    : (_tossWinner == teamName ? 'WINNER' : 'TAP TO FLIP'),
                style: TextStyle(
                  color: inkColor.withValues(alpha: 0.65),
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coinLegendPill({
    required String label,
    required Color dot,
    required ColorScheme cs,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.78),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  Widget _teamButton(ColorScheme cs, CricketPalette cp, String name) {
    final selected = _tossWinner == name;
    return TapScale(
      haptic: true,
      onTap: () => _selectManualWinner(name),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        decoration: BoxDecoration(
          color: selected ? cp.accentSoft : cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? cp.accent : cs.outlineVariant,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (selected) ...[
              Icon(Icons.check_circle, color: cp.accent, size: 18),
              const SizedBox(width: 8),
            ],
            Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected
                    ? cs.onSurface
                    : cs.onSurface.withValues(alpha: 0.65),
                fontSize: 16,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choiceButton(
      ColorScheme cs, CricketPalette cp, String choice, IconData icon) {
    final selected = _choice == choice;
    return TapScale(
      haptic: true,
      onTap: () => setState(() => _choice = choice),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? cp.accentSoft : cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? cp.accent : cs.outlineVariant,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: selected
                  ? cp.accent
                  : cs.onSurface.withValues(alpha: 0.55),
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              choice[0].toUpperCase() + choice.substring(1),
              style: TextStyle(
                color: selected
                    ? cs.onSurface
                    : cs.onSurface.withValues(alpha: 0.65),
                fontSize: 15,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../theme/app_theme.dart';
import '../widgets/tap_scale.dart';
import 'match_screen.dart';

/// Captures the toss result (winner + bat/field choice) with an interactive
/// 3D coin flip animation and derives which team bats first.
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
  late final AnimationController _coinCtrl;
  late final Animation<double> _coinAngle;
  late final Animation<double> _coinBounce;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _coinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _coinAngle = Tween<double>(begin: 0, end: 6 * pi).animate(
      CurvedAnimation(parent: _coinCtrl, curve: Curves.easeOutCubic),
    );
    _coinBounce = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: -48.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween(begin: -48.0, end: 0.0)
            .chain(CurveTween(curve: Curves.bounceOut)),
        weight: 58,
      ),
    ]).animate(_coinCtrl);
  }

  @override
  void dispose() {
    _coinCtrl.dispose();
    super.dispose();
  }

  Future<void> _flipCoin() async {
    if (_flipping) return;
    HapticFeedback.mediumImpact();
    setState(() => _flipping = true);
    await _coinCtrl.forward(from: 0.0);
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() {
      _flipping = false;
      _tossWinner =
          _rng.nextBool() ? widget.setup.team1Name : widget.setup.team2Name;
    });
  }

  void _proceed() {
    if (_tossWinner == null || _choice == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Please select toss winner and their choice')),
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
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Interactive 3D Coin ──────────────────────────────────────
                Center(
                  child: TapScale(
                    haptic: true,
                    onTap: _flipCoin,
                    child: AnimatedBuilder(
                      animation: _coinCtrl,
                      builder: (_, __) {
                        final angle = _coinAngle.value;
                        final showBack = (angle / pi).floor().isOdd;
                        final label = _flipping
                            ? (showBack ? t2 : t1)
                            : (_tossWinner ?? 'FLIP');
                        final initial = label.isNotEmpty
                            ? label.substring(0, min(3, label.length)).toUpperCase()
                            : '?';
                        return Transform.translate(
                          offset: Offset(0, _coinBounce.value),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0018)
                              ..rotateX(angle),
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  center: const Alignment(-0.3, -0.35),
                                  colors: [
                                    cp.gold.withValues(alpha: 0.95),
                                    cp.gold.withValues(alpha: 0.65),
                                    const Color(0xFF92400E),
                                  ],
                                ),
                                border: Border.all(
                                  color: Colors.amberAccent.withValues(alpha: 0.8),
                                  width: 3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: cp.gold.withValues(alpha: 0.32),
                                    blurRadius: 24,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()
                                    ..rotateX(showBack ? pi : 0),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        initial,
                                        style: const TextStyle(
                                          color: Colors.black,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1,
                                        ),
                                      ),
                                      Text(
                                        _flipping ? '•••' : 'TAP TO FLIP',
                                        style: TextStyle(
                                          color: Colors.black.withValues(alpha: 0.65),
                                          fontSize: 8,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Coin Toss',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap the coin to flip or select the winner manually',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.55),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'WHO WON THE TOSS?',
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
                            const SizedBox(height: 24),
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
                            const SizedBox(height: 24),
                          ],
                        ),
                ),
                TapScale(
                  haptic: true,
                  onTap: (_tossWinner != null && _choice != null) ? _proceed : null,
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

  Widget _teamButton(ColorScheme cs, CricketPalette cp, String name) {
    final selected = _tossWinner == name;
    return TapScale(
      haptic: true,
      onTap: () => setState(() => _tossWinner = name),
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

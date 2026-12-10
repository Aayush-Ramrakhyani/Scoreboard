import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';
import 'mode_select_screen.dart';

/// Animated launch screen shown while Firebase initialises. Plays a staggered
/// icon-drop + text-reveal sequence, then routes to [LoginScreen] or
/// [ModeSelectScreen] depending on whether the user is already signed in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  // Controllers
  late final AnimationController _iconCtrl;
  late final AnimationController _textCtrl;
  late final AnimationController _pulseCtrl;
  late final AnimationController _exitCtrl;

  // Icon
  late final Animation<double> _iconY;
  late final Animation<double> _iconScale;
  late final Animation<double> _iconOpacity;
  late final Animation<double> _glowOpacity;

  // Text
  late final Animation<double> _titleX;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _subtitleX;
  late final Animation<double> _subtitleOpacity;
  late final Animation<double> _dividerW;
  late final Animation<double> _taglineOpacity;

  // Pulse ring
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;

  // Exit
  late final Animation<double> _exitOpacity;
  late final Animation<double> _exitScale;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();

    _iconCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));
    _textCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100));
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1300))
      ..repeat(reverse: true);
    _exitCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));

    // ── Icon: drops from above with bounce
    _iconY = Tween(begin: -300.0, end: 0.0)
        .chain(CurveTween(curve: Curves.bounceOut))
        .animate(_iconCtrl);
    _iconScale = TweenSequence<double>([
      TweenSequenceItem(
          tween: Tween(begin: 0.3, end: 1.12)
              .chain(CurveTween(curve: Curves.easeOut)),
          weight: 65),
      TweenSequenceItem(
          tween: Tween(begin: 1.12, end: 1.0), weight: 35),
    ]).animate(_iconCtrl);
    _iconOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _iconCtrl, curve: const Interval(0.0, 0.18)));
    _glowOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _iconCtrl, curve: const Interval(0.55, 1.0)));

    // ── Text: staggered slide-in from opposite sides
    _titleX = Tween(begin: -70.0, end: 0.0)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(CurvedAnimation(
            parent: _textCtrl, curve: const Interval(0.0, 0.52)));
    _titleOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.0, 0.38)));

    _subtitleX = Tween(begin: 70.0, end: 0.0)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(CurvedAnimation(
            parent: _textCtrl, curve: const Interval(0.22, 0.68)));
    _subtitleOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.22, 0.55)));

    _dividerW = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.38, 0.72)));

    _taglineOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.62, 1.0)));

    // ── Pulsing ring
    _pulseScale = Tween(begin: 1.0, end: 1.45)
        .chain(CurveTween(curve: Curves.easeInOut))
        .animate(_pulseCtrl);
    _pulseOpacity = Tween(begin: 0.55, end: 0.0)
        .chain(CurveTween(curve: Curves.easeInOut))
        .animate(_pulseCtrl);

    // ── Exit: scale-down + fade (feels like going "into" the screen)
    _exitOpacity = Tween(begin: 1.0, end: 0.0).animate(
        CurvedAnimation(parent: _exitCtrl, curve: Curves.easeInCubic));
    _exitScale = Tween(begin: 1.0, end: 0.9).animate(
        CurvedAnimation(parent: _exitCtrl, curve: Curves.easeInCubic));

    _runSequence();
  }

  Future<void> _runSequence() async {
    await Future.delayed(const Duration(milliseconds: 180));
    if (!mounted || _navigated) return;
    await _iconCtrl.forward();
    if (!mounted || _navigated) return;
    _textCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted || _navigated) return;
    await _exitCtrl.forward();
    _goNext();
  }

  void _goNext() {
    if (!mounted || _navigated) return;
    _navigated = true;
    User? currentUser;
    try {
      currentUser = FirebaseAuth.instance.currentUser;
    } catch (_) {
      currentUser = null;
    }
    final isLoggedIn = currentUser != null;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) =>
            isLoggedIn ? const ModeSelectScreen() : const LoginScreen(),
        transitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _iconCtrl.dispose();
    _textCtrl.dispose();
    _pulseCtrl.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = cs.onSurface;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _goNext,
        child: AnimatedBuilder(
          animation: Listenable.merge(
              [_iconCtrl, _textCtrl, _pulseCtrl, _exitCtrl]),
          builder: (_, __) {
            return Opacity(
              opacity: _exitOpacity.value.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: _exitScale.value,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.15),
                          radius: 1.15,
                          colors: isDark
                              ? [const Color(0xFF171A20), const Color(0xFF0A0B0E)]
                              : [Colors.white, const Color(0xFFEAF0F6)],
                          stops: const [0.0, 1.0],
                        ),
                      ),
                    ),
                    CustomPaint(painter: _RingsPainter(color: cp.accent)),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 180,
                            height: 180,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Transform.scale(
                                  scale: _pulseScale.value,
                                  child: Container(
                                    width: 150,
                                    height: 150,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: cp.accent.withValues(
                                            alpha: _pulseOpacity.value),
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                                Transform.scale(
                                  scale: 1.0 + (_pulseScale.value - 1.0) * 0.6,
                                  child: Container(
                                    width: 150,
                                    height: 150,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: cp.accent.withValues(
                                            alpha: _pulseOpacity.value * 0.5),
                                        width: 1,
                                      ),
                                    ),
                                  ),
                                ),
                                Opacity(
                                  opacity: _glowOpacity.value,
                                  child: Container(
                                    width: 130,
                                    height: 130,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: cp.accent
                                              .withValues(alpha: 0.28),
                                          blurRadius: 48,
                                          spreadRadius: 12,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Transform.translate(
                                  offset: Offset(0, _iconY.value),
                                  child: Opacity(
                                    opacity:
                                        _iconOpacity.value.clamp(0.0, 1.0),
                                    child: Transform.scale(
                                      scale: _iconScale.value,
                                      child: Container(
                                        width: 118,
                                        height: 118,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: isDark
                                                ? [
                                                    const Color(0xFF272B33),
                                                    const Color(0xFF14161A),
                                                  ]
                                                : [
                                                    const Color(0xFF1F2937),
                                                    const Color(0xFF111827),
                                                  ],
                                          ),
                                          border: Border.all(
                                            color: cp.accent
                                                .withValues(alpha: 0.65),
                                            width: 1.8,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: cp.accent
                                                  .withValues(alpha: 0.4),
                                              blurRadius: 28,
                                              spreadRadius: 3,
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.sports_cricket,
                                          size: 62,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 38),
                          Transform.translate(
                            offset: Offset(_titleX.value, 0),
                            child: Opacity(
                              opacity: _titleOpacity.value.clamp(0.0, 1.0),
                              child: Text(
                                'CRICKET',
                                style: TextStyle(
                                  color: fg,
                                  fontSize: 56,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 15,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: 270 * _dividerW.value,
                            height: 1.5,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [
                                  cp.accent.withValues(alpha: 0),
                                  cp.accent,
                                  cp.accent.withValues(alpha: 0),
                                ]),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Transform.translate(
                            offset: Offset(_subtitleX.value, 0),
                            child: Opacity(
                              opacity: _subtitleOpacity.value.clamp(0.0, 1.0),
                              child: Text(
                                'SCOREBOARD',
                                style: TextStyle(
                                  color: fg.withValues(alpha: 0.9),
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 9,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 30),
                          Opacity(
                            opacity: _taglineOpacity.value.clamp(0.0, 1.0),
                            child: Text(
                              'Your Digital Cricket Scorer',
                              style: TextStyle(
                                color: fg.withValues(alpha: 0.45),
                                fontSize: 13,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 54,
                      left: 0,
                      right: 0,
                      child: Opacity(
                        opacity: _taglineOpacity.value.clamp(0.0, 1.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(3, (i) {
                            final phase = (_pulseCtrl.value + i / 3.0) % 1.0;
                            final bright = phase < 0.5
                                ? phase * 2.0
                                : (1.0 - phase) * 2.0;
                            return Container(
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: cp.accent
                                    .withValues(alpha: 0.25 + 0.75 * bright),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  final Color color;
  const _RingsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final cx = size.width / 2;
    final cy = size.height / 2;
    for (final r in [
      size.width * 0.55,
      size.width * 0.78,
      size.width * 1.05,
    ]) {
      canvas.drawCircle(Offset(cx, cy), r, paint);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color;
}

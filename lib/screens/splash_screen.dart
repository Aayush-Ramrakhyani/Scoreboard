import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/cricket_3d.dart';
import 'login_screen.dart';
import 'mode_select_screen.dart';

/// Animated 3D launch screen shown while Firebase initialises. Drops and
/// spins a 3D cricket ball onto a tilted 3D stadium pitch, swings 3D title
/// typography into place, then routes to [LoginScreen] or [ModeSelectScreen].
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _iconCtrl;
  late final AnimationController _textCtrl;
  late final AnimationController _pulseCtrl;
  late final AnimationController _exitCtrl;

  // Ball drop & scale
  late final Animation<double> _iconY;
  late final Animation<double> _iconScale;
  late final Animation<double> _iconOpacity;
  late final Animation<double> _glowOpacity;

  // Text 3D entrance
  late final Animation<double> _titleX;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _subtitleX;
  late final Animation<double> _subtitleOpacity;
  late final Animation<double> _dividerW;
  late final Animation<double> _taglineOpacity;

  // Ground 3D pulse rings
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;

  // Exit 3D zoom + fade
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

    _iconY = Tween(begin: -300.0, end: 0.0)
        .chain(CurveTween(curve: Curves.bounceOut))
        .animate(_iconCtrl);
    _iconScale = TweenSequence<double>([
      TweenSequenceItem(
          tween: Tween(begin: 0.35, end: 1.12)
              .chain(CurveTween(curve: Curves.easeOut)),
          weight: 65),
      TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0), weight: 35),
    ]).animate(_iconCtrl);
    _iconOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _iconCtrl, curve: const Interval(0.0, 0.22)));
    _glowOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _iconCtrl, curve: const Interval(0.45, 1.0)));

    _titleX = Tween(begin: -68.0, end: 0.0)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(CurvedAnimation(
            parent: _textCtrl, curve: const Interval(0.0, 0.54)));
    _titleOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.0, 0.40)));

    _subtitleX = Tween(begin: 68.0, end: 0.0)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(CurvedAnimation(
            parent: _textCtrl, curve: const Interval(0.22, 0.70)));
    _subtitleOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.22, 0.56)));

    _dividerW = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.38, 0.72)));

    _taglineOpacity = Tween(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _textCtrl, curve: const Interval(0.62, 1.0)));

    _pulseScale = Tween(begin: 1.0, end: 1.48)
        .chain(CurveTween(curve: Curves.easeInOut))
        .animate(_pulseCtrl);
    _pulseOpacity = Tween(begin: 0.58, end: 0.0)
        .chain(CurveTween(curve: Curves.easeInOut))
        .animate(_pulseCtrl);

    _exitOpacity = Tween(begin: 1.0, end: 0.0).animate(
        CurvedAnimation(parent: _exitCtrl, curve: Curves.easeInCubic));
    _exitScale = Tween(begin: 1.0, end: 0.92).animate(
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
            // 0 = high in air, 1 = touching ground plane
            final heightFactor = (1.0 - (_iconY.value.abs() / 300.0)).clamp(0.0, 1.0);
            final shadowWidth = 44.0 + heightFactor * 52.0;
            final shadowAlpha = (0.08 + heightFactor * 0.36) *
                _iconOpacity.value.clamp(0.0, 1.0);

            final titleTilt = (1.0 - _titleOpacity.value.clamp(0.0, 1.0)) * -0.55;
            final subtitleTilt =
                (1.0 - _subtitleOpacity.value.clamp(0.0, 1.0)) * 0.55;

            return Opacity(
              opacity: _exitOpacity.value.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: _exitScale.value,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0014)
                    ..rotateX(_exitCtrl.value * 0.14),
                  child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Stadium ambient sky gradient
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.2),
                          radius: 1.15,
                          colors: isDark
                              ? const [Color(0xFF171C24), Color(0xFF0A0B0E)]
                              : const [Colors.white, Color(0xFFE7EEF6)],
                          stops: const [0.0, 1.0],
                        ),
                      ),
                    ),
                    // 3D receding stadium pitch perspective floor
                    CustomPaint(
                      painter: PitchGrid3DPainter(
                        accent: cp.accent,
                        progress: (0.25 + _iconOpacity.value * 0.75)
                            .clamp(0.0, 1.0),
                        isDark: isDark,
                      ),
                    ),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 210,
                            height: 205,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                // Tilted 3D ground shockwave rings
                                Positioned(
                                  bottom: 12,
                                  child: Transform(
                                    alignment: Alignment.center,
                                    transform: Matrix4.identity()
                                      ..setEntry(3, 2, 0.0022)
                                      ..rotateX(1.10),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Transform.scale(
                                          scale: _pulseScale.value,
                                          child: Container(
                                            width: 152,
                                            height: 152,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: cp.accent.withValues(
                                                    alpha:
                                                        _pulseOpacity.value *
                                                            _glowOpacity.value),
                                                width: 2.2,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Transform.scale(
                                          scale: 1.0 +
                                              (_pulseScale.value - 1.0) * 0.55,
                                          child: Container(
                                            width: 152,
                                            height: 152,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: cp.accent.withValues(
                                                    alpha: _pulseOpacity.value *
                                                        0.5 *
                                                        _glowOpacity.value),
                                                width: 1.2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Dynamic pitch ground shadow beneath the ball
                                Positioned(
                                  bottom: 30,
                                  child: Container(
                                    width: shadowWidth,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(100),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: shadowAlpha),
                                          blurRadius:
                                              18.0 - heightFactor * 8.0,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Bouncing & spinning 3D Cricket Ball
                                Transform.translate(
                                  offset: Offset(0, _iconY.value - 8),
                                  child: Opacity(
                                    opacity:
                                        _iconOpacity.value.clamp(0.0, 1.0),
                                    child: Transform.scale(
                                      scale: _iconScale.value,
                                      child: CricketBall3D(
                                        size: 118,
                                        yaw: _iconCtrl.value * 2.2 * pi +
                                            _pulseCtrl.value * 0.75 * pi,
                                        pitch: 0.28 +
                                            (1.0 - _iconCtrl.value) * 1.45,
                                        roll: 0.22,
                                        glowColor: cp.accent.withValues(
                                            alpha: 0.34 * _glowOpacity.value),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          // 3D swinging title plate
                          Transform.translate(
                            offset: Offset(_titleX.value, 0),
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0018)
                                ..rotateX(titleTilt),
                              child: Opacity(
                                opacity: _titleOpacity.value.clamp(0.0, 1.0),
                                child: Text(
                                  'CRICKET',
                                  style: TextStyle(
                                    color: fg,
                                    fontSize: 54,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 15,
                                    height: 1.0,
                                    shadows: [
                                      Shadow(
                                        color:
                                            cp.accent.withValues(alpha: 0.35),
                                        blurRadius: 18,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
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
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0018)
                                ..rotateX(subtitleTilt),
                              child: Opacity(
                                opacity:
                                    _subtitleOpacity.value.clamp(0.0, 1.0),
                                child: Text(
                                  'SCOREBOARD',
                                  style: TextStyle(
                                    color: fg.withValues(alpha: 0.92),
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 9,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          Opacity(
                            opacity: _taglineOpacity.value.clamp(0.0, 1.0),
                            child: Text(
                              'Your Digital Cricket Scorer',
                              style: TextStyle(
                                color: fg.withValues(alpha: 0.48),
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
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 5),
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
              ),
            );
          },
        ),
      ),
    );
  }
}

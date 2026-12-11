import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

typedef _Vec3 = ({double x, double y, double z});

_Vec3 _rotate3(double x, double y, double z, double pitch, double yaw, double roll) {
  final cp = cos(pitch);
  final sp = sin(pitch);
  final y1 = y * cp - z * sp;
  final z1 = y * sp + z * cp;

  final cy = cos(yaw);
  final sy = sin(yaw);
  final x2 = x * cy + z1 * sy;
  final z2 = -x * sy + z1 * cy;

  final cr = cos(roll);
  final sr = sin(roll);
  final x3 = x2 * cr - y1 * sr;
  final y3 = x2 * sr + y1 * cr;

  return (x: x3, y: y3, z: z2);
}

/// Interactive/animated 3D leather cricket ball rendered in pure Flutter
/// using 3D spherical lighting and rotated 3D stitched-seam projection.
class CricketBall3D extends StatelessWidget {
  final double size;
  final double yaw;
  final double pitch;
  final double roll;
  final Color primaryColor;
  final Color highlightColor;
  final Color shadowColor;
  final Color seamColor;
  final Color? glowColor;

  const CricketBall3D({
    super.key,
    this.size = 112,
    this.yaw = 0.0,
    this.pitch = 0.0,
    this.roll = 0.0,
    this.primaryColor = const Color(0xFFC62828),
    this.highlightColor = const Color(0xFFFF5252),
    this.shadowColor = const Color(0xFF4A0707),
    this.seamColor = const Color(0xFFF8FAFC),
    this.glowColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: glowColor == null
          ? null
          : BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: glowColor!,
                  blurRadius: size * 0.36,
                  spreadRadius: size * 0.04,
                ),
              ],
            ),
      child: CustomPaint(
        size: Size.square(size),
        painter: CricketBall3DPainter(
          yaw: yaw,
          pitch: pitch,
          roll: roll,
          primaryColor: primaryColor,
          highlightColor: highlightColor,
          shadowColor: shadowColor,
          seamColor: seamColor,
        ),
      ),
    );
  }
}

/// Paints a 3D shaded cricket ball with rotated 3D stitched equator seam.
class CricketBall3DPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final double roll;
  final Color primaryColor;
  final Color highlightColor;
  final Color shadowColor;
  final Color seamColor;

  const CricketBall3DPainter({
    required this.yaw,
    required this.pitch,
    required this.roll,
    this.primaryColor = const Color(0xFFC62828),
    this.highlightColor = const Color(0xFFFF5252),
    this.shadowColor = const Color(0xFF4A0707),
    this.seamColor = const Color(0xFFF8FAFC),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final r = min(size.width, size.height) / 2;
    if (r <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: r);
    final sphereClip = Path()..addOval(rect);

    canvas.save();
    canvas.clipPath(sphereClip);

    // 1. Spherical 3D leather body shading
    final bodyPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.38, -0.42),
        radius: 1.08,
        colors: [
          Color.lerp(highlightColor, Colors.white, 0.25)!,
          highlightColor,
          primaryColor,
          shadowColor,
        ],
        stops: const [0.0, 0.24, 0.68, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, bodyPaint);

    // Subtle rim bounce light on lower-right limb for depth
    final rimPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.55, 0.62),
        radius: 0.9,
        colors: [
          highlightColor.withValues(alpha: 0.20),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, rimPaint);

    // 2. Rotated 3D equator seam + dual stitch rows
    const steps = 54;
    const baseTiltX = 0.28;
    const baseTiltZ = -0.32;
    final cosBTX = cos(baseTiltX);
    final sinBTX = sin(baseTiltX);
    final cosBTZ = cos(baseTiltZ);
    final sinBTZ = sin(baseTiltZ);

    final groovePaint = Paint()
      ..color = shadowColor.withValues(alpha: 0.72)
      ..strokeWidth = (r * 0.085).clamp(1.6, 5.0)
      ..strokeCap = StrokeCap.round;

    final stitchPaint = Paint()
      ..strokeWidth = (r * 0.032).clamp(1.0, 2.2)
      ..strokeCap = StrokeCap.round;

    final pts = <_Vec3>[];
    for (int i = 0; i < steps; i++) {
      final a = (i / steps) * 2 * pi;
      final lx = cos(a);
      final ly = sin(a);
      // Slight fixed object-space seam cant before dynamic spin
      final tx = lx * cosBTZ - ly * sinBTZ;
      final ty0 = lx * sinBTZ + ly * cosBTZ;
      final ty = ty0 * cosBTX;
      final tz = ty0 * sinBTX;
      pts.add(_rotate3(tx, ty, tz, pitch, yaw, roll));
    }

    for (int i = 0; i < steps; i++) {
      final p0 = pts[i];
      final p1 = pts[(i + 1) % steps];
      final zMid = (p0.z + p1.z) * 0.5;
      if (zMid < -0.10) continue;

      final depthAlpha = ((zMid + 0.10) / 0.42).clamp(0.0, 1.0);
      final s0 = Offset(center.dx + p0.x * r, center.dy + p0.y * r);
      final s1 = Offset(center.dx + p1.x * r, center.dy + p1.y * r);

      groovePaint.color = shadowColor.withValues(alpha: 0.70 * depthAlpha);
      canvas.drawLine(s0, s1, groovePaint);

      final seg = s1 - s0;
      final len = seg.distance;
      if (len < 0.01) continue;
      final normal = Offset(-seg.dy / len, seg.dx / len);
      final gap = (r * 0.052).clamp(1.2, 3.2);

      // Alternating cricket seam stitch pattern
      if (i.isEven) {
        stitchPaint.color = seamColor.withValues(alpha: 0.94 * depthAlpha);
        canvas.drawLine(s0 + normal * gap, s1 + normal * gap, stitchPaint);
        canvas.drawLine(s0 - normal * gap, s1 - normal * gap, stitchPaint);
      }
    }

    // 3. Glossy specular wax reflection
    canvas.save();
    canvas.translate(center.dx - r * 0.34, center.dy - r * 0.36);
    canvas.rotate(-pi / 5);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 0.42, height: r * 0.20),
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.48),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCenter(center: Offset.zero, width: r * 0.44, height: r * 0.22),
        ),
    );
    canvas.restore();

    // Subtle crisp edge rim
    canvas.drawCircle(
      center,
      r - 0.8,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(CricketBall3DPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.roll != roll ||
      old.primaryColor != primaryColor ||
      old.seamColor != seamColor;
}

/// Projects a receding 3D stadium turf grid and cricket pitch corridor
/// onto the lower portion of the screen.
class PitchGrid3DPainter extends CustomPainter {
  final Color accent;
  final double progress;
  final bool isDark;

  const PitchGrid3DPainter({
    required this.accent,
    required this.progress,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    final horizonY = size.height * 0.55;
    final bottomY = size.height;
    final cx = size.width / 2;
    final spanH = bottomY - horizonY;

    // Soft horizon glow behind pitch
    final glowRect = Rect.fromLTWH(0, horizonY - 40, size.width, spanH + 40);
    canvas.drawRect(
      glowRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: 0.0),
            accent.withValues(alpha: (isDark ? 0.10 : 0.07) * progress),
            accent.withValues(alpha: (isDark ? 0.03 : 0.02) * progress),
          ],
        ).createShader(glowRect),
    );

    final gridPaint = Paint()..style = PaintingStyle.stroke;

    // Perspective radial field & pitch rails
    const lanes = [-3.2, -1.8, -0.78, 0.0, 0.78, 1.8, 3.2];
    for (int i = 0; i < lanes.length; i++) {
      final lane = lanes[i];
      final isPitchEdge = lane.abs() == 0.78;
      final farX = cx + lane * size.width * 0.06;
      final nearX = cx + lane * size.width * 0.34;
      gridPaint
        ..strokeWidth = isPitchEdge ? 1.5 : 0.9
        ..color = accent.withValues(
            alpha: (isPitchEdge ? 0.28 : 0.11) * progress);
      canvas.drawLine(Offset(farX, horizonY), Offset(nearX, bottomY), gridPaint);
    }

    // Receding cross-lines / creases via quadratic depth spacing
    const steps = 8;
    for (int i = 1; i <= steps; i++) {
      final t = i / steps;
      final depth = pow(t, 1.85).toDouble();
      final y = horizonY + spanH * depth;
      final isCrease = i == 4 || i == 6;
      final halfW = size.width * (0.18 + depth * 0.85);
      gridPaint
        ..strokeWidth = isCrease ? 1.5 : 0.85
        ..color = accent.withValues(
            alpha: (isCrease ? 0.30 : 0.11) * t * progress);
      canvas.drawLine(Offset(cx - halfW, y), Offset(cx + halfW, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(PitchGrid3DPainter old) =>
      old.accent != accent ||
      old.progress != progress ||
      old.isDark != isDark;
}

/// 3D shattering cricket stumps and tumbling bails celebration painter
/// used when a wicket falls.
class WicketStumps3DPainter extends CustomPainter {
  final double progress;
  final Color accent;
  final Color gold;

  const WicketStumps3DPainter({
    required this.progress,
    required this.accent,
    required this.gold,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final baseY = size.height * 0.76;
    final hitT = ((progress - 0.10) / 0.90).clamp(0.0, 1.0);
    final easeOut = Curves.easeOutCubic.transform(hitT);

    // Ground glow / shadow under stumps
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, baseY + 6), width: 108, height: 18),
      Paint()
        ..color = Colors.black
            .withValues(alpha: 0.28 * (1.0 - easeOut * 0.45)),
    );

    // 3 stumps: left, middle, right
    _drawStump(
      canvas,
      base: Offset(cx - 24 - easeOut * 46, baseY - easeOut * 16),
      height: 82,
      tiltZ: -easeOut * 1.15,
      tiltX: easeOut * 0.45,
      alpha: (1.0 - max(0.0, (progress - 0.72) / 0.28)).clamp(0.0, 1.0),
    );
    _drawStump(
      canvas,
      base: Offset(cx, baseY - easeOut * 10),
      height: 82 * (1.0 - easeOut * 0.16), // recedes along Z
      tiltZ: easeOut * 0.22,
      tiltX: -easeOut * 0.95,
      alpha: (1.0 - max(0.0, (progress - 0.72) / 0.28)).clamp(0.0, 1.0),
    );
    _drawStump(
      canvas,
      base: Offset(cx + 24 + easeOut * 52, baseY - easeOut * 12),
      height: 82 * (1.0 + easeOut * 0.08),
      tiltZ: easeOut * 1.25,
      tiltX: easeOut * 0.35,
      alpha: (1.0 - max(0.0, (progress - 0.72) / 0.28)).clamp(0.0, 1.0),
    );

    // Two bails launching along 3D parabolic paths
    final bailTopY = baseY - 82;
    final bailAlpha = (1.0 - max(0.0, (progress - 0.74) / 0.26)).clamp(0.0, 1.0);
    _drawBail(
      canvas,
      center: Offset(
        cx - 12 - easeOut * 58,
        bailTopY - sin(easeOut * pi) * 68 + easeOut * 22,
      ),
      angle: -easeOut * 7.8,
      scale: 1.0 + easeOut * 0.32,
      alpha: bailAlpha,
    );
    _drawBail(
      canvas,
      center: Offset(
        cx + 12 + easeOut * 66,
        bailTopY - sin(easeOut * pi) * 76 + easeOut * 16,
      ),
      angle: easeOut * 9.2,
      scale: 1.0 - easeOut * 0.15,
      alpha: bailAlpha,
    );

    // Incoming red cricket ball smashing through center
    final ballT = Curves.easeOut.transform(progress);
    final ballRadius = 11.0 + ballT * 7.5;
    final ballCenter = Offset(
      cx - 18 + ballT * 46,
      baseY - 46 - sin(ballT * pi) * 28,
    );
    canvas.save();
    canvas.translate(ballCenter.dx - ballRadius, ballCenter.dy - ballRadius);
    CricketBall3DPainter(
      yaw: progress * 7.0,
      pitch: progress * 4.2,
      roll: progress * 2.0,
    ).paint(canvas, Size.square(ballRadius * 2));
    canvas.restore();

    // Radial impact sparks
    if (hitT > 0) {
      final sparkAlpha = (1.0 - hitT).clamp(0.0, 1.0);
      final sparkPaint = Paint();
      for (int i = 0; i < 12; i++) {
        final a = (i / 12.0) * 2 * pi + 0.3;
        final d = 14.0 + easeOut * 92.0;
        final p = Offset(cx + cos(a) * d, baseY - 48 + sin(a) * d * 0.78);
        sparkPaint.color =
            (i.isEven ? gold : accent).withValues(alpha: sparkAlpha * 0.88);
        canvas.drawCircle(p, 3.0 * (1.0 - hitT * 0.55), sparkPaint);
      }
    }
  }

  void _drawStump(
    Canvas canvas, {
    required Offset base,
    required double height,
    required double tiltZ,
    required double tiltX,
    required double alpha,
  }) {
    if (alpha <= 0.01) return;
    final projH = height * cos(tiltX.clamp(-1.35, 1.35));
    const width = 7.5;
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(tiltZ);
    final rect = Rect.fromLTWH(-width / 2, -projH, width, projH);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3.5));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFFFEF3C7).withValues(alpha: alpha),
            const Color(0xFFD97706).withValues(alpha: alpha),
            const Color(0xFF78350F).withValues(alpha: alpha),
          ],
        ).createShader(rect),
    );
    // 3D cylindrical top cap
    canvas.drawOval(
      Rect.fromCenter(center: Offset(0, -projH), width: width, height: 3.4),
      Paint()..color = const Color(0xFFFFFBEB).withValues(alpha: alpha),
    );
    canvas.restore();
  }

  void _drawBail(
    Canvas canvas, {
    required Offset center,
    required double angle,
    required double scale,
    required double alpha,
  }) {
    if (alpha <= 0.01) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(scale);
    final rect = Rect.fromCenter(center: Offset.zero, width: 18, height: 5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2.5)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFFFFFBEB).withValues(alpha: alpha),
            const Color(0xFFD97706).withValues(alpha: alpha),
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(WicketStumps3DPainter old) =>
      old.progress != progress || old.accent != accent || old.gold != gold;
}

/// Tumbling 3D confetti ribbons projected across [progress] (0.0 -> 1.0).
class Confetti3DPainter extends CustomPainter {
  final double progress;
  final List<Color> colors;
  final int seed;
  final int count;

  const Confetti3DPainter({
    required this.progress,
    required this.colors,
    this.seed = 42,
    this.count = 32,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01 || colors.isEmpty) return;
    final rng = Random(seed);
    final origin = Offset(size.width / 2, size.height * 0.48);
    final fade = progress > 0.72
        ? ((1.0 - progress) / 0.28).clamp(0.0, 1.0)
        : 1.0;
    final paint = Paint();

    for (int i = 0; i < count; i++) {
      final angle = rng.nextDouble() * 2 * pi;
      final speed = 70.0 + rng.nextDouble() * 145.0;
      final vx = cos(angle) * speed;
      final vy = sin(angle) * speed * 0.75 - 48.0;
      final spinX = 4.0 + rng.nextDouble() * 8.0;
      final spinZ = (rng.nextBool() ? 1 : -1) * (2.5 + rng.nextDouble() * 5.0);
      final ph = rng.nextDouble() * 2 * pi;
      final baseColor = colors[i % colors.length];

      final x = origin.dx + vx * progress;
      final y = origin.dy + vy * progress + 125.0 * progress * progress;
      final depthScale = (0.75 + 0.45 * sin(progress * 3.0 + ph)).clamp(0.45, 1.25);
      final flipY = cos(progress * spinX + ph);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * spinZ + ph);
      canvas.scale(depthScale, flipY.abs().clamp(0.18, 1.0) * depthScale);

      // Darken underside slightly as ribbon flips
      final litColor = flipY >= 0
          ? baseColor
          : Color.lerp(baseColor, Colors.black, 0.35)!;
      paint.color = litColor.withValues(alpha: 0.92 * fade);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 10, height: 5.5),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(Confetti3DPainter old) =>
      old.progress != progress || old.seed != seed;
}

/// 3D championship trophy with rotating metallic highlights and celebratory
/// confetti burst for Match Over dialogs.
class Trophy3D extends StatefulWidget {
  final Color gold;
  final Color accent;
  final double size;

  const Trophy3D({
    super.key,
    required this.gold,
    required this.accent,
    this.size = 96,
  });

  @override
  State<Trophy3D> createState() => _Trophy3DState();
}

class _Trophy3DState extends State<Trophy3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _yaw;
  late final Animation<double> _pop;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    )..forward();
    _yaw = Tween<double>(begin: -pi * 2.2, end: -0.14).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
    );
    _pop = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.25, end: 1.12)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 55,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.12, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 45,
      ),
    ]).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size * 2.1,
      height: widget.size * 1.25,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) {
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size(widget.size * 2.1, widget.size * 1.25),
                painter: Confetti3DPainter(
                  progress: _ctrl.value,
                  colors: [
                    widget.gold,
                    widget.accent,
                    Colors.amberAccent,
                    Colors.white,
                  ],
                  seed: 77,
                  count: 28,
                ),
              ),
              Transform.scale(
                scale: _pop.value,
                child: CustomPaint(
                  size: Size.square(widget.size),
                  painter: _Trophy3DPainter(
                    yaw: _yaw.value,
                    gold: widget.gold,
                    accent: widget.accent,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Trophy3DPainter extends CustomPainter {
  final double yaw;
  final Color gold;
  final Color accent;

  const _Trophy3DPainter({
    required this.yaw,
    required this.gold,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final h = size.height;
    final w = size.width;
    final handleScale = cos(yaw).abs().clamp(0.18, 1.0);
    final glintAlign = sin(yaw).clamp(-0.7, 0.7);
    final lightGold = Color.lerp(gold, Colors.white, 0.62)!;
    const deepGold = Color(0xFF78350F);

    // Ambient halo behind cup
    canvas.drawCircle(
      Offset(cx, h * 0.42),
      w * 0.40,
      Paint()
        ..shader = RadialGradient(
          colors: [
            gold.withValues(alpha: 0.32),
            gold.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(cx, h * 0.42), radius: w * 0.40),
        ),
    );

    // Side handles foreshortened by cos(yaw)
    final handlePaint = Paint()
      ..color = gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.06).clamp(3.0, 6.0)
      ..strokeCap = StrokeCap.round;

    final leftHandle = Path()
      ..moveTo(cx - w * 0.21, h * 0.22)
      ..cubicTo(
        cx - w * (0.21 + 0.19 * handleScale),
        h * 0.19,
        cx - w * (0.21 + 0.19 * handleScale),
        h * 0.46,
        cx - w * 0.12,
        h * 0.48,
      );
    final rightHandle = Path()
      ..moveTo(cx + w * 0.21, h * 0.22)
      ..cubicTo(
        cx + w * (0.21 + 0.19 * handleScale),
        h * 0.19,
        cx + w * (0.21 + 0.19 * handleScale),
        h * 0.46,
        cx + w * 0.12,
        h * 0.48,
      );
    canvas.drawPath(leftHandle, handlePaint);
    canvas.drawPath(rightHandle, handlePaint);

    // Pedestal base
    final baseRect = Rect.fromCenter(
        center: Offset(cx, h * 0.87), width: w * 0.44, height: h * 0.13);
    canvas.drawRRect(
      RRect.fromRectAndRadius(baseRect, const Radius.circular(6)),
      Paint()
        ..shader = LinearGradient(
          colors: [deepGold, gold, lightGold, deepGold],
          stops: [0.0, (0.35 + glintAlign * 0.2).clamp(0.1, 0.8), 0.72, 1.0],
        ).createShader(baseRect),
    );

    // Stem
    final stemRect = Rect.fromLTWH(cx - w * 0.06, h * 0.57, w * 0.12, h * 0.25);
    canvas.drawRect(
      stemRect,
      Paint()
        ..shader = LinearGradient(
          colors: [deepGold, lightGold, gold, deepGold],
        ).createShader(stemRect),
    );

    // Goblet bowl
    final bowl = Path()
      ..moveTo(cx - w * 0.24, h * 0.16)
      ..lineTo(cx + w * 0.24, h * 0.16)
      ..quadraticBezierTo(cx + w * 0.22, h * 0.56, cx + w * 0.06, h * 0.60)
      ..lineTo(cx - w * 0.06, h * 0.60)
      ..quadraticBezierTo(cx - w * 0.22, h * 0.56, cx - w * 0.24, h * 0.16)
      ..close();
    final bowlRect = Rect.fromLTWH(cx - w * 0.24, h * 0.16, w * 0.48, h * 0.44);
    canvas.drawPath(
      bowl,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-0.8 + glintAlign * 0.5, -0.3),
          end: Alignment(0.9 + glintAlign * 0.3, 0.4),
          colors: [deepGold, gold, lightGold, gold, deepGold],
          stops: const [0.0, 0.28, 0.48, 0.72, 1.0],
        ).createShader(bowlRect),
    );

    // Perspective rim ellipse
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx, h * 0.16), width: w * 0.48, height: h * 0.10),
      Paint()
        ..shader = LinearGradient(
          colors: [deepGold, lightGold],
        ).createShader(Rect.fromCenter(
            center: Offset(cx, h * 0.16), width: w * 0.48, height: h * 0.10)),
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx, h * 0.16), width: w * 0.40, height: h * 0.065),
      Paint()..color = deepGold.withValues(alpha: 0.75),
    );
  }

  @override
  bool shouldRepaint(_Trophy3DPainter old) =>
      old.yaw != yaw || old.gold != gold || old.accent != accent;
}

/// Pure-Flutter 3D celebration overlay for 50-run (Half-Century) and
/// 100-run (Century) batting milestones, combining a raised 3D willow bat
/// salute, spinning 3D metallic plaque, sunburst rays, and 3D confetti.
class MilestoneCelebration3D extends StatelessWidget {
  final int milestone; // 50 or 100
  final String playerName;
  final int runs;
  final double progress;
  final Color gold;
  final Color accent;
  final Color centuryColor;

  const MilestoneCelebration3D({
    super.key,
    required this.milestone,
    required this.playerName,
    required this.runs,
    required this.progress,
    required this.gold,
    required this.accent,
    this.centuryColor = const Color(0xFFA855F7),
  });

  @override
  Widget build(BuildContext context) {
    final isCentury = milestone >= 100;
    final t = progress.clamp(0.0, 1.0);
    final opacity = t < 0.10
        ? (t / 0.10)
        : t > 0.80
            ? ((1.0 - t) / 0.20)
            : 1.0;
    final enterT = Curves.easeOutBack.transform((t / 0.28).clamp(0.0, 1.0));
    final scale = (0.35 + 0.65 * enterT) * (t > 0.82 ? (1.0 - (t - 0.82) * 0.45) : 1.0);
    final plaqueRotY = (1.0 - (t / 0.28).clamp(0.0, 1.0)) * pi * 1.15;
    final plaqueTiltX = -0.16 * sin(t * pi);
    final primaryTone = isCentury ? centuryColor : gold;
    final rimGold = gold;

    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: scale.clamp(0.2, 1.25),
        child: SizedBox(
          width: 340,
          height: 310,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // 1. 3D tumbling confetti ribbons
              CustomPaint(
                size: const Size(340, 310),
                painter: Confetti3DPainter(
                  progress: t,
                  colors: isCentury
                      ? [
                          gold,
                          centuryColor,
                          accent,
                          Colors.amberAccent,
                          Colors.white,
                        ]
                      : [gold, Colors.amberAccent, Colors.white, accent],
                  seed: isCentury ? 100 : 50,
                  count: isCentury ? 54 : 34,
                ),
              ),
              // 2. Rotating sunburst rays + tilted 3D ground shockwave
              CustomPaint(
                size: const Size(340, 310),
                painter: _MilestoneAuraPainter(
                  progress: t,
                  primary: primaryTone,
                  gold: rimGold,
                  isCentury: isCentury,
                ),
              ),
              // 3. Raised 3D English willow cricket bat salute
              Positioned(
                top: 8,
                left: 16,
                child: CustomPaint(
                  size: const Size(185, 195),
                  painter: CricketBat3DPainter(
                    progress: t,
                    gold: rimGold,
                    accent: primaryTone,
                    isCentury: isCentury,
                  ),
                ),
              ),
              // 4. Orbiting 3D cricket ball for Century
              if (isCentury)
                Positioned(
                  right: 34 - sin(t * pi) * 14,
                  top: 32 + (1.0 - Curves.easeOut.transform(t)) * 30,
                  child: CricketBall3D(
                    size: 46,
                    yaw: t * 11.0,
                    pitch: t * 6.0,
                    roll: 0.35,
                    glowColor: gold.withValues(alpha: 0.55),
                  ),
                ),
              // 5. Spinning 3D metallic 50 / 100 plaque
              Positioned(
                bottom: 24,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0020)
                    ..rotateY(plaqueRotY)
                    ..rotateX(plaqueTiltX),
                  child: Container(
                    width: 238,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isCentury
                            ? [
                                Color.lerp(centuryColor, Colors.white, 0.14)!,
                                const Color(0xFF4C1D95),
                                const Color(0xFF1E1B4B),
                              ]
                            : [
                                const Color(0xFFF59E0B),
                                const Color(0xFFB45309),
                                const Color(0xFF451A03),
                              ],
                      ),
                      border: Border.all(
                        color: const Color(0xFFFEF08A),
                        width: 2.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: primaryTone.withValues(alpha: 0.60),
                          blurRadius: 38,
                          spreadRadius: 8,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isCentury
                                  ? Icons.workspace_premium
                                  : Icons.emoji_events,
                              color: const Color(0xFFFEF08A),
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isCentury ? 'CENTURY!' : 'HALF-CENTURY!',
                              style: const TextStyle(
                                color: Color(0xFFFEF08A),
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2.4,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$milestone',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 64,
                            fontWeight: FontWeight.w900,
                            height: 1.0,
                            letterSpacing: -1.5,
                            fontFeatures: kTabularNumbers,
                            shadows: [
                              Shadow(
                                color: Colors.black54,
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.34),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Text(
                            '$playerName · $runs*',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              fontFeatures: kTabularNumbers,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints a 3D English willow cricket bat raising in salute with bevelled
/// spine faces, extruded dark edge thickness, and grip details.
class CricketBat3DPainter extends CustomPainter {
  final double progress;
  final Color gold;
  final Color accent;
  final bool isCentury;

  const CricketBat3DPainter({
    required this.progress,
    required this.gold,
    required this.accent,
    required this.isCentury,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final raiseT = Curves.easeOutBack.transform((progress / 0.40).clamp(0.0, 1.0));
    // Gentle celebratory bat wave after rising
    final wave = progress > 0.35
        ? sin((progress - 0.35) * 4.5 * pi) * 0.08 * (1.0 - progress)
        : 0.0;
    final angle = 0.55 - raiseT * 0.96 + wave; // swings up cleanly to ~-0.41 rad
    final rollSpin = (1.0 - raiseT) * 0.55 + wave * 1.4;
    final edgeOffset = sin(rollSpin) * 6.5;

    final pivot = Offset(size.width * 0.45, size.height * 0.80);
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(angle);

    // Draw bat anchored near bottom handle/toe raising upward (blade up or down:
    // raised bat in salute has handle held near bottom & willow blade pointing up!)
    const bladeW = 34.0;
    const bladeLen = 104.0;
    const handleLen = 46.0;

    // 1. Extruded 3D side edge behind the blade for physical thickness
    final bladeEdge = RRect.fromRectAndRadius(
      Rect.fromLTWH(-bladeW / 2 + edgeOffset, -bladeLen - handleLen * 0.65,
          bladeW, bladeLen),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      bladeEdge,
      Paint()..color = const Color(0xFF78350F),
    );

    // 2. Main willow blade (shoulder at bottom near handle -> toe high up)
    const bladeTop = -bladeLen - handleLen * 0.65;
    const bladeRect = Rect.fromLTWH(-bladeW / 2, bladeTop, bladeW, bladeLen);
    final bladeRRect =
        RRect.fromRectAndRadius(bladeRect, const Radius.circular(7));
    canvas.drawRRect(
      bladeRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFB45309),
            Color(0xFFFDE68A),
            Color(0xFFFFFBEB),
            Color(0xFFF59E0B),
            Color(0xFF92400E),
          ],
          stops: [0.0, 0.32, 0.50, 0.72, 1.0],
        ).createShader(bladeRect),
    );

    // Central raised spine ridge highlight
    canvas.drawLine(
      const Offset(0, bladeTop + 8),
      const Offset(0, bladeTop + bladeLen - 8),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..strokeWidth = 2.0,
    );

    // Sponsor/milestone sticker across middle of willow
    const stickerRect =
        Rect.fromLTWH(-bladeW / 2 + 2, bladeTop + 34, bladeW - 4, 24);
    canvas.drawRRect(
      RRect.fromRectAndRadius(stickerRect, const Radius.circular(3)),
      Paint()
        ..color = isCentury ? accent : const Color(0xFFB91C1C),
    );
    canvas.drawRect(
      const Rect.fromLTWH(-bladeW / 2 + 2, bladeTop + 43, bladeW - 4, 5),
      Paint()..color = gold.withValues(alpha: 0.9),
    );

    // Protective rubber toe guard at top tip
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(-bladeW / 2, bladeTop, bladeW, 8),
        topLeft: const Radius.circular(7),
        topRight: const Radius.circular(7),
      ),
      Paint()..color = const Color(0xFF1F2937),
    );

    // 3. Rubber grip handle below blade shoulder
    const handleTop = bladeTop + bladeLen - 2;
    const handleRect = Rect.fromLTWH(-5.5, handleTop, 11, handleLen);
    canvas.drawRRect(
      RRect.fromRectAndRadius(handleRect, const Radius.circular(4)),
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xFF111827),
            Color(0xFF374151),
            Color(0xFF111827),
          ],
        ).createShader(handleRect),
    );
    // Grip rings
    final ringPaint = Paint()
      ..color = gold.withValues(alpha: 0.85)
      ..strokeWidth = 2.0;
    for (double y = handleTop + 8; y < handleTop + handleLen - 4; y += 8) {
      canvas.drawLine(Offset(-5.0, y), Offset(5.0, y), ringPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(CricketBat3DPainter old) =>
      old.progress != progress ||
      old.gold != gold ||
      old.accent != accent ||
      old.isCentury != isCentury;
}

class _MilestoneAuraPainter extends CustomPainter {
  final double progress;
  final Color primary;
  final Color gold;
  final bool isCentury;

  const _MilestoneAuraPainter({
    required this.progress,
    required this.primary,
    required this.gold,
    required this.isCentury,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.48);
    final rayCount = isCentury ? 16 : 12;
    final spin = progress * 1.4;
    final alpha = (1.0 - max(0.0, (progress - 0.65) / 0.35)).clamp(0.0, 1.0);

    // Rotating golden sunburst rays
    final rayPaint = Paint()
      ..strokeWidth = isCentury ? 3.2 : 2.2
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < rayCount; i++) {
      final a = (i / rayCount) * 2 * pi + spin;
      const rIn = 46.0;
      final rOut = 92.0 + (i.isEven ? 34.0 : 12.0) * sin(progress * pi);
      rayPaint.color = (i.isEven ? gold : primary)
          .withValues(alpha: (isCentury ? 0.42 : 0.30) * alpha);
      canvas.drawLine(
        Offset(center.dx + cos(a) * rIn, center.dy + sin(a) * rIn),
        Offset(center.dx + cos(a) * rOut, center.dy + sin(a) * rOut),
        rayPaint,
      );
    }

    // Perspective-foreshortened golden base rings
    final ringCenter = Offset(size.width / 2, size.height * 0.78);
    final ringW = 140.0 + progress * 120.0;
    final ringH = ringW * 0.28;
    canvas.drawOval(
      Rect.fromCenter(center: ringCenter, width: ringW, height: ringH),
      Paint()
        ..color = gold.withValues(alpha: 0.48 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  @override
  bool shouldRepaint(_MilestoneAuraPainter old) =>
      old.progress != progress ||
      old.primary != primary ||
      old.gold != gold ||
      old.isCentury != isCentury;
}

/// Pure-Flutter 3D celebration overlay for bowler wicket milestones:
/// 3-wicket haul (T20), 4-wicket haul (ODI), and 5-wicket haul (Test).
class BowlingHaulCelebration3D extends StatelessWidget {
  final int wickets; // 3 (T20), 4 (ODI), or 5 (Test)
  final String bowlerName;
  final int runsConceded;
  final String overs;
  final String formatTag; // 'T20' | 'ODI' | 'TEST'
  final double progress;
  final Color gold;
  final Color crimson;
  final Color accent;

  const BowlingHaulCelebration3D({
    super.key,
    required this.wickets,
    required this.bowlerName,
    required this.runsConceded,
    required this.overs,
    required this.formatTag,
    required this.progress,
    required this.gold,
    required this.crimson,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0);
    final opacity = t < 0.10
        ? (t / 0.10)
        : t > 0.80
            ? ((1.0 - t) / 0.20)
            : 1.0;
    final enterT = Curves.easeOutBack.transform((t / 0.28).clamp(0.0, 1.0));
    final scale = (0.35 + 0.65 * enterT) *
        (t > 0.82 ? (1.0 - (t - 0.82) * 0.45) : 1.0);
    final plaqueRotY = (1.0 - (t / 0.28).clamp(0.0, 1.0)) * -pi * 1.15;
    final plaqueTiltX = 0.16 * sin(t * pi);
    final isFiveFor = wickets >= 5;
    final isFourFor = wickets == 4;

    final badgeLabel = switch (wickets) {
      >= 5 => '$formatTag · FIVE-WICKET HAUL!',
      4 => '$formatTag · 4-WICKET HAUL!',
      _ => '$formatTag · 3-WICKET HAUL!',
    };

    final gradientColors = isFiveFor
        ? const [Color(0xFFB91C1C), Color(0xFF78350F), Color(0xFF290909)]
        : isFourFor
            ? const [Color(0xFFDC2626), Color(0xFF991B1B), Color(0xFF450A0A)]
            : const [Color(0xFFE11D48), Color(0xFF881337), Color(0xFF4C0519)];

    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: scale.clamp(0.2, 1.25),
        child: SizedBox(
          width: 340,
          height: 325,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // 1. 3D tumbling confetti ribbons
              CustomPaint(
                size: const Size(340, 325),
                painter: Confetti3DPainter(
                  progress: t,
                  colors: isFiveFor
                      ? [gold, crimson, Colors.amberAccent, accent, Colors.white]
                      : [crimson, gold, Colors.amberAccent, Colors.white],
                  seed: 300 + wickets,
                  count: isFiveFor
                      ? 56
                      : isFourFor
                          ? 44
                          : 36,
                ),
              ),
              // 2. Aura & perspective ring
              CustomPaint(
                size: const Size(340, 325),
                painter: _MilestoneAuraPainter(
                  progress: t,
                  primary: crimson,
                  gold: gold,
                  isCentury: isFiveFor,
                ),
              ),
              // 3. Shattering 3D stumps & tumbling bails behind badge
              Positioned(
                top: 2,
                child: CustomPaint(
                  size: const Size(290, 175),
                  painter: WicketStumps3DPainter(
                    progress: t,
                    accent: crimson,
                    gold: gold,
                  ),
                ),
              ),
              // 4. Bowler match-ball raised in 3D spin
              Positioned(
                right: 26,
                top: 22 - sin(t * pi) * 14,
                child: CricketBall3D(
                  size: isFiveFor ? 52 : 44,
                  yaw: t * 12.5,
                  pitch: t * 7.0,
                  roll: 0.30,
                  glowColor: gold.withValues(alpha: 0.55),
                ),
              ),
              // 5. Spinning 3D bowler haul plaque
              Positioned(
                bottom: 18,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0020)
                    ..rotateY(plaqueRotY)
                    ..rotateX(plaqueTiltX),
                  child: Container(
                    width: 256,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 13),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: gradientColors,
                      ),
                      border: Border.all(
                        color: isFiveFor
                            ? const Color(0xFFFEF08A)
                            : gold.withValues(alpha: 0.90),
                        width: isFiveFor ? 2.4 : 2.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: crimson.withValues(alpha: 0.62),
                          blurRadius: 38,
                          spreadRadius: 8,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isFiveFor
                                  ? Icons.workspace_premium
                                  : Icons.sports_cricket,
                              color: const Color(0xFFFEF08A),
                              size: 15,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                badgeLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFFEF08A),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.6,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${wickets}W',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 58,
                            fontWeight: FontWeight.w900,
                            height: 1.0,
                            letterSpacing: -1.0,
                            fontFeatures: kTabularNumbers,
                            shadows: [
                              Shadow(
                                color: Colors.black54,
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Wicket pips visually marking 3 / 4 / 5 scalps
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            wickets,
                            (_) => Container(
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFFFEF08A),
                                boxShadow: [
                                  BoxShadow(
                                    color: gold.withValues(alpha: 0.65),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.36),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Text(
                            '$bowlerName · $wickets/$runsConceded ($overs ov)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFeatures: kTabularNumbers,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

enum Mood { idle, happy, sad, thinking, sleeping, wave }

/// The app's companions: a laptop robot and a smartphone robot who look at
/// each other, smile, high-five, worry and doze — drawn entirely in code
/// (shaded, glossy, crisp at any size). Used for empty states, success and
/// sorry messages, and while the app is waiting on something.
///
/// [size] is the height; the scene is 1.5× as wide.
class Mascot extends StatefulWidget {
  final Mood mood;
  final double size;
  const Mascot({super.key, this.mood = Mood.idle, this.size = 96});

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  late final AnimationController _blinkL = AnimationController(vsync: this, duration: const Duration(milliseconds: 150));
  late final AnimationController _blinkP = AnimationController(vsync: this, duration: const Duration(milliseconds: 150));
  late final AnimationController _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..forward();
  final _timers = <Timer>[];
  final _rnd = Random();

  @override
  void initState() {
    super.initState();
    _scheduleBlink(_blinkL);
    _scheduleBlink(_blinkP);
  }

  void _scheduleBlink(AnimationController c) {
    _timers.add(Timer(Duration(milliseconds: 1500 + _rnd.nextInt(3000)), () async {
      if (!mounted) return;
      await c.forward();
      if (!mounted) return;
      await c.reverse();
      if (mounted) _scheduleBlink(c);
    }));
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _enter.forward(from: 0.4);
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _loop.dispose();
    _blinkL.dispose();
    _blinkP.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size * 1.5,
        height: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_loop, _blinkL, _blinkP, _enter]),
          builder: (_, _) => CustomPaint(
            painter: _DuoPainter(
              mood: widget.mood,
              t: still ? 0.2 : _loop.value,
              blinkL: _blinkL.value,
              blinkP: _blinkP.value,
              enter: Curves.easeOutBack.transform(_enter.value.clamp(0.0, 1.0)),
            ),
          ),
        ),
      ),
    );
  }
}

class _DuoPainter extends CustomPainter {
  final Mood mood;
  final double t;
  final double blinkL, blinkP;
  final double enter;
  _DuoPainter({required this.mood, required this.t, required this.blinkL, required this.blinkP, required this.enter});

  // palette
  static const _silverHi = Color(0xFFF4F5F8);
  static const _silverLo = Color(0xFFB4B8C3);
  static const _silverEdge = Color(0xFF8E93A0);
  static const _phoneHi = Color(0xFFFF9A6B);
  static const _phoneLo = Color(0xFFE8461A);
  static const _screenHi = Color(0xFF1E2532);
  static const _screenLo = Color(0xFF0B0E14);
  static const _eyeWhite = Color(0xFFF7FBFF);
  static const _pupil = Color(0xFF141A24);
  static const _blush = Color(0xFFFF6F91);
  static const _limb = Color(0xFF3A3F4B);
  static const _glow = Color(0xFF7FE3FF);

  late double u; // unit = height
  late double w; // 2π·t

  @override
  void paint(Canvas canvas, Size size) {
    u = size.height;
    w = 2 * pi * t;
    final W = size.width;
    final ground = u * 0.93;

    // per-mood motion
    double bobL = 0, bobP = 0, lean = 0;
    switch (mood) {
      case Mood.happy:
        bobL = -((sin(w * 2)).abs()) * u * 0.05;
        bobP = -((sin(w * 2 + 1.2)).abs()) * u * 0.07;
      case Mood.sad:
        bobL = u * 0.015;
        bobP = u * 0.02;
      case Mood.sleeping:
        bobL = sin(w) * u * 0.006;
        bobP = sin(w + 1) * u * 0.006;
        lean = 0.35;
      case Mood.thinking:
        bobL = sin(w) * u * 0.01;
        bobP = sin(w + pi) * u * 0.01;
      default:
        bobL = sin(w) * u * 0.018;
        bobP = sin(w + pi * 0.7) * u * 0.022;
    }

    final pop = 0.55 + 0.45 * enter;
    canvas.save();
    canvas.translate(W / 2, ground);
    canvas.scale(pop);
    canvas.translate(-W / 2, -ground);

    // shadows
    _shadow(canvas, Offset(W * 0.33, ground), u * 0.62 * (1 + bobL / u), u * 0.07);
    _shadow(canvas, Offset(W * 0.76, ground), u * 0.32 * (1 + bobP / u * 2), u * 0.06);

    // "where they look": at each other, except wave (at you) / thinking (up) / sad (down)
    Offset lookL, lookP;
    switch (mood) {
      case Mood.wave:
        lookL = const Offset(0.15, 0.25);
        lookP = const Offset(-0.15, 0.25);
      case Mood.thinking:
        lookL = Offset(0.35 + sin(w) * 0.2, -0.65);
        lookP = Offset(-0.35 + sin(w) * 0.2, -0.65);
      case Mood.sad:
        lookL = const Offset(0.3, 0.7);
        lookP = const Offset(-0.3, 0.7);
      default:
        // glance at the viewer briefly once per loop
        final glance = (t > 0.62 && t < 0.78) ? 0.0 : 1.0;
        lookL = Offset(0.85 * glance, 0.05);
        lookP = Offset(-0.85 * glance, 0.05);
    }

    _laptop(canvas, Offset(W * 0.33, ground + bobL), lookL, lean);
    _phone(canvas, Offset(W * 0.76, ground + bobP), lookP);

    _effects(canvas, W);
    canvas.restore();
  }

  void _shadow(Canvas c, Offset center, double width, double height) {
    c.drawOval(
      Rect.fromCenter(center: center, width: width, height: height),
      Paint()
        ..color = const Color(0x2A000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.02),
    );
  }

  // ───────────────────────── Laptop ─────────────────────────

  void _laptop(Canvas c, Offset base, Offset look, double lean) {
    final bw = u * 0.66, bh = u * 0.075;
    final baseTop = base.dy - u * 0.035 - bh;
    // keyboard deck (perspective trapezoid)
    final deck = Path()
      ..moveTo(base.dx - bw / 2, baseTop + bh)
      ..lineTo(base.dx + bw / 2, baseTop + bh)
      ..lineTo(base.dx + bw * 0.44, baseTop)
      ..lineTo(base.dx - bw * 0.44, baseTop)
      ..close();
    c.drawPath(deck, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_silverHi, _silverLo]).createShader(deck.getBounds()));
    // keys
    final keyP = Paint()..color = const Color(0xFF9EA3AF);
    for (var r = 0; r < 2; r++) {
      final y = baseTop + bh * (0.28 + r * 0.32);
      final span = bw * (0.78 + r * 0.06);
      for (var k = 0; k < 9; k++) {
        final x = base.dx - span / 2 + span * (k + 0.5) / 9;
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: span / 9 * 0.7, height: bh * 0.18), Radius.circular(u * 0.004)), keyP);
      }
    }
    // front lip
    final lip = RRect.fromRectAndCorners(Rect.fromLTWH(base.dx - bw / 2, baseTop + bh, bw, u * 0.035),
        bottomLeft: Radius.circular(u * 0.03), bottomRight: Radius.circular(u * 0.03));
    c.drawRRect(lip, Paint()..color = _silverEdge);

    // arms from the deck sides
    final armY = baseTop + bh * 0.5;
    final leftShoulder = Offset(base.dx - bw / 2 + u * 0.01, armY);
    final rightShoulder = Offset(base.dx + bw / 2 - u * 0.01, armY);
    switch (mood) {
      case Mood.happy:
        final p = (sin(w * 2) + 1) / 2;
        _arm(c, rightShoulder, Offset(rightShoulder.dx + u * (0.1 + 0.08 * p), rightShoulder.dy - u * (0.16 + 0.12 * p)));
        _arm(c, leftShoulder, Offset(leftShoulder.dx - u * 0.08, leftShoulder.dy - u * 0.18 - sin(w * 4) * u * 0.02));
      case Mood.wave:
        _arm(c, leftShoulder, Offset(leftShoulder.dx - u * 0.06 + sin(w * 4) * u * 0.05, leftShoulder.dy - u * 0.22));
        _arm(c, rightShoulder, Offset(rightShoulder.dx + u * 0.07, rightShoulder.dy + u * 0.04));
      case Mood.thinking:
        _arm(c, rightShoulder, Offset(rightShoulder.dx - u * 0.02, rightShoulder.dy - u * 0.13));
        _arm(c, leftShoulder, Offset(leftShoulder.dx - u * 0.07, leftShoulder.dy + u * 0.04));
      case Mood.sad:
        _arm(c, rightShoulder, Offset(rightShoulder.dx + u * 0.04, rightShoulder.dy + u * 0.07));
        _arm(c, leftShoulder, Offset(leftShoulder.dx - u * 0.04, leftShoulder.dy + u * 0.07));
      default:
        _arm(c, rightShoulder, Offset(rightShoulder.dx + u * 0.07, rightShoulder.dy + u * 0.035 + sin(w) * u * 0.01));
        _arm(c, leftShoulder, Offset(leftShoulder.dx - u * 0.07, leftShoulder.dy + u * 0.035 - sin(w) * u * 0.01));
    }

    // lid (hinged at the back of the deck), leans forward when sleepy
    final lidW = u * 0.58, lidH = u * 0.46;
    final hinge = Offset(base.dx, baseTop);
    c.save();
    c.translate(hinge.dx, hinge.dy);
    final tiltBack = mood == Mood.sad ? 0.06 : (mood == Mood.happy ? -0.05 : -0.02 + sin(w) * 0.015);
    c.transform((Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateX(lean + tiltBack))
        .storage);
    final lid = RRect.fromRectAndRadius(Rect.fromLTWH(-lidW / 2, -lidH, lidW, lidH), Radius.circular(u * 0.045));
    c.drawRRect(lid.shift(Offset(0, u * 0.008)), Paint()
      ..color = const Color(0x22000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.012));
    c.drawRRect(lid, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_silverHi, _silverLo]).createShader(lid.outerRect));
    final screen = RRect.fromRectAndRadius(lid.outerRect.deflate(u * 0.03), Radius.circular(u * 0.025));
    _screen(c, screen, dim: mood == Mood.sleeping || mood == Mood.sad);
    // webcam
    c.drawCircle(Offset(0, -lidH + u * 0.016), u * 0.006, Paint()..color = const Color(0xFF2B3140));
    _face(c, screen.outerRect, look, blinkL, isPhone: false);
    c.restore();
  }

  // ───────────────────────── Phone ─────────────────────────

  void _phone(Canvas c, Offset feet, Offset look) {
    final pw = u * 0.27, ph = u * 0.5;
    final legH = u * 0.06;
    final bottom = feet.dy - legH;
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(feet.dx - pw / 2, bottom - ph, pw, ph), Radius.circular(u * 0.055));

    // legs + shoes
    final legP = Paint()
      ..color = _limb
      ..strokeWidth = u * 0.024
      ..strokeCap = StrokeCap.round;
    for (final dx in [-pw * 0.22, pw * 0.22]) {
      final kick = mood == Mood.happy ? sin(w * 4 + dx) * u * 0.01 : 0.0;
      c.drawLine(Offset(feet.dx + dx, bottom - u * 0.01), Offset(feet.dx + dx + kick, feet.dy - u * 0.012), legP);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(feet.dx + dx + kick + u * 0.006, feet.dy - u * 0.008), width: u * 0.06, height: u * 0.028), Radius.circular(u * 0.014)),
          Paint()..color = const Color(0xFF2A2E38));
    }

    // arms
    final shoulderL = Offset(body.left + u * 0.008, body.top + ph * 0.55);
    final shoulderR = Offset(body.right - u * 0.008, body.top + ph * 0.55);
    switch (mood) {
      case Mood.happy:
        final p = (sin(w * 2) + 1) / 2;
        _arm(c, shoulderL, Offset(shoulderL.dx - u * (0.08 + 0.07 * p), shoulderL.dy - u * (0.12 + 0.1 * p)));
        _arm(c, shoulderR, Offset(shoulderR.dx + u * 0.07, shoulderR.dy - u * 0.15 - sin(w * 4) * u * 0.02));
      case Mood.wave:
        _arm(c, shoulderR, Offset(shoulderR.dx + u * 0.05 + sin(w * 4 + 1) * u * 0.05, shoulderR.dy - u * 0.2));
        _arm(c, shoulderL, Offset(shoulderL.dx - u * 0.06, shoulderL.dy + u * 0.06));
      case Mood.thinking:
        _arm(c, shoulderL, Offset(shoulderL.dx + u * 0.03, shoulderL.dy - u * 0.12)); // hand to chin
        _arm(c, shoulderR, Offset(shoulderR.dx + u * 0.06, shoulderR.dy + u * 0.06));
      case Mood.sad:
        _arm(c, shoulderL, Offset(shoulderL.dx - u * 0.03, shoulderL.dy + u * 0.09));
        _arm(c, shoulderR, Offset(shoulderR.dx + u * 0.03, shoulderR.dy + u * 0.09));
      default:
        _arm(c, shoulderL, Offset(shoulderL.dx - u * 0.06, shoulderL.dy + u * 0.06 + sin(w + 1) * u * 0.01));
        _arm(c, shoulderR, Offset(shoulderR.dx + u * 0.06, shoulderR.dy + u * 0.06 - sin(w + 1) * u * 0.01));
    }

    // body
    c.drawRRect(body.shift(Offset(0, u * 0.006)), Paint()
      ..color = const Color(0x26000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.012));
    c.drawRRect(body, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_phoneHi, _phoneLo]).createShader(body.outerRect));
    // side buttons
    final btn = Paint()..color = const Color(0xFFC2380F);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(body.right - u * 0.004, body.top + ph * 0.22, u * 0.01, ph * 0.12), Radius.circular(u * 0.004)), btn);
    // rim highlight
    c.drawRRect(body.deflate(u * 0.004), Paint()
      ..color = const Color(0x55FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.004);

    final screen = RRect.fromRectAndRadius(body.outerRect.deflate(u * 0.018), Radius.circular(u * 0.042));
    _screen(c, screen, dim: mood == Mood.sleeping || mood == Mood.sad);
    // camera pill
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(screen.center.dx, screen.top + u * 0.02), width: u * 0.06, height: u * 0.016), Radius.circular(u * 0.008)),
        Paint()..color = const Color(0xFF05070A));
    _face(c, Rect.fromLTRB(screen.left, screen.top + u * 0.04, screen.right, screen.bottom - u * 0.1), look, blinkP, isPhone: true);
  }

  // ───────────────────────── Parts ─────────────────────────

  void _arm(Canvas c, Offset from, Offset hand) {
    final mid = Offset((from.dx + hand.dx) / 2, max(from.dy, hand.dy) + u * 0.01);
    c.drawPath(
      Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, hand.dx, hand.dy),
      Paint()
        ..color = _limb
        ..style = PaintingStyle.stroke
        ..strokeWidth = u * 0.022
        ..strokeCap = StrokeCap.round,
    );
    c.drawCircle(hand, u * 0.024, Paint()..color = const Color(0xFFF1F2F6));
    c.drawCircle(hand, u * 0.024, Paint()
      ..color = const Color(0x33000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.004);
  }

  void _screen(Canvas c, RRect r, {bool dim = false}) {
    c.drawRRect(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dim ? const [Color(0xFF151922), Color(0xFF07090D)] : const [_screenHi, _screenLo]).createShader(r.outerRect));
    // soft inner glow
    if (!dim) {
      c.drawRRect(r.deflate(u * 0.01), Paint()
        ..color = _glow.withValues(alpha: 0.06)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.03));
    }
    // diagonal glare
    c.save();
    c.clipRRect(r);
    final g = Path()
      ..moveTo(r.left + r.width * 0.55, r.top)
      ..lineTo(r.left + r.width * 0.75, r.top)
      ..lineTo(r.left + r.width * 0.35, r.bottom)
      ..lineTo(r.left + r.width * 0.15, r.bottom)
      ..close();
    c.drawPath(g, Paint()..color = const Color(0x12FFFFFF));
    c.restore();
  }

  void _face(Canvas c, Rect screen, Offset look, double blink, {required bool isPhone}) {
    final cx = screen.center.dx + look.dx * screen.width * 0.06;
    final cy = screen.center.dy - screen.height * 0.08;
    final gap = screen.width * (isPhone ? 0.2 : 0.17);
    final eyeW = screen.width * (isPhone ? 0.2 : 0.13);
    final eyeH = eyeW * 1.25;

    for (final side in [-1.0, 1.0]) {
      final ec = Offset(cx + side * gap, cy);
      if (mood == Mood.happy) {
        // ^ ^ happy eyes
        c.drawPath(
          Path()
            ..moveTo(ec.dx - eyeW * 0.55, ec.dy + eyeH * 0.15)
            ..quadraticBezierTo(ec.dx, ec.dy - eyeH * 0.55, ec.dx + eyeW * 0.55, ec.dy + eyeH * 0.15),
          Paint()
            ..color = _eyeWhite
            ..style = PaintingStyle.stroke
            ..strokeWidth = eyeW * 0.28
            ..strokeCap = StrokeCap.round,
        );
        continue;
      }
      if (mood == Mood.sleeping) {
        c.drawPath(
          Path()
            ..moveTo(ec.dx - eyeW * 0.5, ec.dy)
            ..quadraticBezierTo(ec.dx, ec.dy + eyeH * 0.3, ec.dx + eyeW * 0.5, ec.dy),
          Paint()
            ..color = _eyeWhite.withValues(alpha: 0.8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = eyeW * 0.18
            ..strokeCap = StrokeCap.round,
        );
        continue;
      }
      final h = eyeH * (1 - blink * 0.92);
      final eyeRect = Rect.fromCenter(center: ec, width: eyeW, height: h);
      // glow
      c.drawOval(eyeRect.inflate(eyeW * 0.15), Paint()
        ..color = _glow.withValues(alpha: 0.18)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, eyeW * 0.3));
      c.drawOval(eyeRect, Paint()..color = _eyeWhite);
      if (blink < 0.6) {
        final pr = eyeW * 0.3;
        final pc = Offset(ec.dx + look.dx * eyeW * 0.2, ec.dy + look.dy * h * 0.2);
        c.save();
        c.clipPath(Path()..addOval(eyeRect));
        c.drawCircle(pc, pr, Paint()..color = _pupil);
        c.drawCircle(pc + Offset(-pr * 0.35, -pr * 0.4), pr * 0.32, Paint()..color = Colors.white);
        c.restore();
      }
      if (mood == Mood.sad) {
        // worried brows
        c.drawLine(Offset(ec.dx - side * eyeW * 0.6, ec.dy - eyeH * 0.75), Offset(ec.dx + side * eyeW * 0.3, ec.dy - eyeH * 0.95), Paint()
          ..color = _eyeWhite.withValues(alpha: 0.9)
          ..strokeWidth = eyeW * 0.14
          ..strokeCap = StrokeCap.round);
      }
    }

    // blush
    if (mood != Mood.sad && mood != Mood.sleeping) {
      final bp = Paint()
        ..color = _blush.withValues(alpha: mood == Mood.happy ? 0.75 : 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, eyeW * 0.15);
      for (final side in [-1.0, 1.0]) {
        c.drawOval(Rect.fromCenter(center: Offset(cx + side * gap * 1.45, cy + eyeH * 0.75), width: eyeW * 0.55, height: eyeW * 0.3), bp);
      }
    }

    // mouth
    final my = cy + eyeH * (isPhone ? 1.0 : 0.95);
    final mw = eyeW * (isPhone ? 0.9 : 1.1);
    final stroke = Paint()
      ..color = _eyeWhite
      ..style = PaintingStyle.stroke
      ..strokeWidth = eyeW * 0.16
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case Mood.happy:
      case Mood.wave:
        final open = Path()
          ..moveTo(cx - mw * 0.6, my - mw * 0.05)
          ..quadraticBezierTo(cx, my + mw * 0.85, cx + mw * 0.6, my - mw * 0.05)
          ..close();
        c.drawPath(open, Paint()..color = _eyeWhite);
        c.save();
        c.clipPath(open);
        c.drawCircle(Offset(cx, my + mw * 0.45), mw * 0.3, Paint()..color = const Color(0xFFFF7A90));
        c.restore();
      case Mood.sad:
        c.drawPath(Path()
          ..moveTo(cx - mw * 0.45, my + mw * 0.2)
          ..quadraticBezierTo(cx, my - mw * 0.2, cx + mw * 0.45, my + mw * 0.2), stroke);
      case Mood.thinking:
        c.drawOval(Rect.fromCenter(center: Offset(cx + mw * 0.15, my + mw * 0.05), width: mw * 0.35, height: mw * 0.3), stroke..strokeWidth = eyeW * 0.12);
      case Mood.sleeping:
        c.drawOval(Rect.fromCenter(center: Offset(cx, my), width: mw * (0.25 + 0.08 * sin(w)), height: mw * (0.2 + 0.06 * sin(w))), Paint()..color = _eyeWhite.withValues(alpha: 0.8));
      case Mood.idle:
        c.drawPath(Path()
          ..moveTo(cx - mw * 0.5, my)
          ..quadraticBezierTo(cx, my + mw * 0.45, cx + mw * 0.5, my), stroke);
    }

    // tear (phone) / sweat drop (laptop) when sad
    if (mood == Mood.sad) {
      final ph = (t * 1.3) % 1;
      final start = Offset(cx + (isPhone ? -gap : gap) * 1.05, cy + eyeH * 0.5);
      final p = start + Offset(0, ph * screen.height * 0.35);
      final r = eyeW * 0.16;
      c.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - r * 1.6)
          ..quadraticBezierTo(p.dx + r * 1.1, p.dy, p.dx, p.dy + r)
          ..quadraticBezierTo(p.dx - r * 1.1, p.dy, p.dx, p.dy - r * 1.6),
        Paint()..color = const Color(0xFF7CC4FF).withValues(alpha: 1 - ph * 0.8),
      );
    }
  }

  // ───────────────────────── Effects ─────────────────────────

  void _effects(Canvas c, double W) {
    final mid = Offset(W * 0.555, u * 0.36);
    switch (mood) {
      case Mood.idle:
      case Mood.wave:
        // a little heart floats up between them
        final ph = t;
        _heart(c, mid + Offset(sin(ph * 6) * u * 0.02, -ph * u * 0.22), u * (0.035 + 0.015 * ph), const Color(0xFFFF5A7A).withValues(alpha: (sin(ph * pi)).clamp(0.0, 1.0) * 0.9));
      case Mood.happy:
        final p = (sin(w * 2) + 1) / 2;
        if (p > 0.75) {
          final k = (p - 0.75) / 0.25;
          c.drawCircle(mid + Offset(0, -u * 0.08), u * 0.07 * k, Paint()..color = const Color(0xFFFFD25A).withValues(alpha: 0.5 * k));
        }
        for (var i = 0; i < 6; i++) {
          final ph = (t * 2 + i / 6) % 1;
          final a = i * pi / 3 + 0.3;
          final r = u * (0.1 + ph * 0.22);
          final colors = [const Color(0xFFFF5A1F), const Color(0xFFFFC53D), const Color(0xFF7FE3FF)];
          _star(c, mid + Offset(cos(a) * r, sin(a) * r * 0.8 - u * 0.08), u * 0.03 * (1 - ph) + u * 0.008, colors[i % 3].withValues(alpha: 1 - ph));
        }
      case Mood.thinking:
        final bubble = Offset(W * 0.55, u * 0.13);
        final bp = Paint()..color = Colors.white;
        final border = Paint()
          ..color = const Color(0x22000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.006;
        final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: bubble, width: u * 0.3, height: u * 0.15), Radius.circular(u * 0.075));
        c.drawRRect(rr.shift(Offset(0, u * 0.006)), Paint()
          ..color = const Color(0x18000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.01));
        c.drawRRect(rr, bp);
        c.drawRRect(rr, border);
        c.drawCircle(bubble + Offset(-u * 0.05, u * 0.12), u * 0.022, bp);
        c.drawCircle(bubble + Offset(-u * 0.08, u * 0.17), u * 0.013, bp);
        for (var i = 0; i < 3; i++) {
          final on = ((t * 3).floor() % 3) >= i;
          c.drawCircle(bubble + Offset((i - 1) * u * 0.07, 0), u * 0.022, Paint()..color = (on ? const Color(0xFFFF5A1F) : const Color(0xFFD5D7DD)));
        }
      case Mood.sleeping:
        for (var i = 0; i < 3; i++) {
          final ph = (t + i / 3) % 1;
          final tp = TextPainter(
            text: TextSpan(
                text: 'z',
                style: TextStyle(color: const Color(0xFF7C8AA5).withValues(alpha: (1 - ph) * 0.9), fontSize: u * (0.07 + ph * 0.07), fontWeight: FontWeight.w800)),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(c, Offset(W * 0.5 + ph * u * 0.18, u * 0.3 - ph * u * 0.26));
        }
      case Mood.sad:
        break;
    }
  }

  void _heart(Canvas c, Offset p, double s, Color color) {
    final path = Path()
      ..moveTo(p.dx, p.dy + s * 0.9)
      ..cubicTo(p.dx - s * 1.4, p.dy - s * 0.1, p.dx - s * 0.6, p.dy - s * 1.1, p.dx, p.dy - s * 0.35)
      ..cubicTo(p.dx + s * 0.6, p.dy - s * 1.1, p.dx + s * 1.4, p.dy - s * 0.1, p.dx, p.dy + s * 0.9)
      ..close();
    c.drawPath(path, Paint()..color = color);
  }

  void _star(Canvas c, Offset center, double r, Color color) {
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * pi / 4;
      final rr = i.isEven ? r : r * 0.42;
      final pt = center + Offset(cos(a), sin(a)) * rr;
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    c.drawPath(p..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DuoPainter o) => o.t != t || o.blinkL != blinkL || o.blinkP != blinkP || o.enter != enter || o.mood != mood;
}

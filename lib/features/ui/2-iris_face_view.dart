import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../core/services/emotion.dart';
import '../../core/services/iris_mouth.dart';

const Color _blue = Color(0xFF5AA0FF);

class _P {
  double happy, eyeR, eyeH, browIn, browOut, browL, browR, smile, hw, open, dots, gx, gy;
  _P(this.happy, this.eyeR, this.eyeH, this.browIn, this.browOut, this.browL, this.browR, this.smile, this.hw, this.open, this.dots, this.gx, this.gy);
  _P copy() => _P(happy, eyeR, eyeH, browIn, browOut, browL, browR, smile, hw, open, dots, gx, gy);
  void approach(_P t, double k) {
    double l(double a, double b) => a + (b - a) * k;
    happy = l(happy, t.happy); eyeR = l(eyeR, t.eyeR); eyeH = l(eyeH, t.eyeH);
    browIn = l(browIn, t.browIn); browOut = l(browOut, t.browOut);
    browL = l(browL, t.browL); browR = l(browR, t.browR);
    smile = l(smile, t.smile); hw = l(hw, t.hw); open = l(open, t.open);
    dots = l(dots, t.dots); gx = l(gx, t.gx); gy = l(gy, t.gy);
  }
}

// القيم: happy عين مبتسمة، eyeR نصف قطر العين، eyeH نسبة الارتفاع، browIn/browOut انحدار الحاجب (موجب = الداخل أوطى)،
// browL/browR ارتفاع الحاجب (0 مخفي، 1 ظاهر)، smile من -1 إلى 1، hw نصف عرض الفم، open فتح الفم الأساسي، dots فقاعات التفكير.
_P _target(IrisEmotion e) {
  switch (e) {
    case IrisEmotion.happy:
      return _P(1, 1, 1, 0, 0, 0, 0, 1, 0.11, 0, 0, 0, 0);
    case IrisEmotion.surprised:
      return _P(0, 1.55, 1.1, 0, 0, 1, 1, 0, 0.045, 0.55, 0, 0, 0);
    case IrisEmotion.angry:
      return _P(0, 1, 0.8, 1, 0, 1, 1, -0.9, 0.08, 0, 0, 0, 0);
    case IrisEmotion.thinking:
      return _P(0, 1, 1, 0.1, 0, 1, 1, -0.1, 0.07, 0, 1, 0.8, -0.8);
    case IrisEmotion.neutral:
      return _P(0, 1, 1, 0, 0, 0, 0, 0, 0.06, 0, 0, 0, 0);
  }
}

// وش آيرس المتحرك: سحابة بحدود زرقاء بتتفتح عينها وترمش، وفمها بيتحرك مع الصوت، وتعبيرها بيتحول بنعومة.
class IrisFaceView extends StatefulWidget {
  final IrisEmotion emotion;
  final double size;
  final bool talk; // حركة فم تجريبية (للشاشة التجريبية)
  final bool useVoice; // يتابع صوت آيرس الحقيقي (IrisMouth)
  const IrisFaceView({super.key, this.emotion = IrisEmotion.neutral, this.size = 120, this.talk = false, this.useVoice = false});
  @override
  State<IrisFaceView> createState() => _IrisFaceViewState();
}

class _IrisFaceViewState extends State<IrisFaceView> with SingleTickerProviderStateMixin {
  late final Ticker _tk;
  final ValueNotifier<int> _frame = ValueNotifier(0);
  late _P _cur = _target(widget.emotion);
  double _time = 0, _last = 0, _mouth = 0, _nextBlink = 2.2, _blinkT = -1, _floatY = 0, _driftX = 0, _driftY = 0;
  final math.Random _rnd = math.Random();

  @override
  void initState() {
    super.initState();
    _tk = createTicker((d) {
      final t = d.inMicroseconds / 1e6;
      final dt = (t - _last).clamp(0.0, 0.1);
      _last = t;
      _time = t;
      _step(dt);
      _frame.value++;
    })..start();
  }

  void _step(double dt) {
    _cur.approach(_target(widget.emotion), 1 - math.exp(-dt * 9));
    // رمشة كل ٢ إلى ٥ ثواني
    if (_blinkT >= 0) {
      _blinkT += dt;
      if (_blinkT > 0.18) {
        _blinkT = -1;
        _nextBlink = _time + 2 + _rnd.nextDouble() * 3;
      }
    } else if (_time >= _nextBlink) {
      _blinkT = 0;
    }
    // نظرة حية صغيرة وطفو خفيف
    _driftX = 0.012 * math.sin(_time * 0.7) + 0.006 * math.sin(_time * 1.9);
    _driftY = 0.008 * math.sin(_time * 0.9 + 1);
    _floatY = 0.012 * math.sin(_time * 1.6);
    // الفم
    var lvl = 0.0;
    if (widget.talk) {
      lvl = (0.55 + 0.45 * math.sin(_time * 12)).abs() * (0.6 + 0.4 * math.sin(_time * 4.3).abs());
    } else if (widget.useVoice) {
      lvl = IrisMouth.level();
    }
    final k = 1 - math.exp(-dt * (lvl > _mouth ? 28 : 14));
    _mouth += (lvl - _mouth) * k;
  }

  @override
  void dispose() {
    _tk.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _FacePainter(this, _frame),
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  final _IrisFaceViewState s;
  _FacePainter(this.s, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final P = size.width;
    final w = 0.74 * P;
    final cx = 0.5 * P;
    final cy = 0.52 * P + s._floatY * P;
    // الجسم: اتحاد دواير
    const circ = [
      [-0.30, 0.05, 0.26], [0.0, -0.14, 0.32], [0.30, 0.02, 0.27], [-0.08, 0.12, 0.30],
      [0.12, 0.14, 0.27], [-0.28, 0.16, 0.20], [0.30, 0.18, 0.19],
    ];
    var body = Path();
    for (final c in circ) {
      body = Path.combine(PathOperation.union, body, Path()..addOval(Rect.fromCircle(center: Offset(cx + c[0] * w, cy + c[1] * w), radius: c[2] * w)));
    }
    canvas.drawPath(body, Paint()..color = Colors.black);
    final line = Paint()..color = _blue..style = PaintingStyle.stroke..strokeWidth = math.max(1.4, 0.034 * w)..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round;
    canvas.drawPath(body, line);

    final p = s._cur;
    final er = 0.045 * w * p.eyeR;
    final ex = 0.17 * w, ey = cy;
    final gx = (p.gx * 0.045 * w) + s._driftX * w, gy = (p.gy * 0.045 * w) + s._driftY * w;
    var blink = 1.0;
    if (s._blinkT >= 0) blink = (1 - math.sin(math.pi * (s._blinkT / 0.18))).clamp(0.08, 1.0);
    final fill = Paint()..color = _blue;
    final thin = Paint()..color = _blue..style = PaintingStyle.stroke..strokeWidth = math.max(1.3, 0.03 * w)..strokeCap = StrokeCap.round;
    for (final side in [-1.0, 1.0]) {
      final x = cx + side * ex + gx, y = ey + gy;
      final dotA = (1 - p.happy).clamp(0.0, 1.0);
      if (dotA > 0.02) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: er * 2, height: er * 2 * p.eyeH * blink), Paint()..color = _blue.withOpacity(dotA));
      }
      if (p.happy > 0.02) {
        final a = Paint()..color = _blue.withOpacity(p.happy.clamp(0.0, 1.0))..style = PaintingStyle.stroke..strokeWidth = thin.strokeWidth..strokeCap = StrokeCap.round;
        canvas.drawArc(Rect.fromLTRB(x - er * 1.6, y - er * 1.3, x + er * 1.6, y + er * 1.3), math.pi * 1.1, math.pi * 0.8, false, a);
      }
      // الحواجب
      final bA = (side < 0 ? p.browL : p.browR).clamp(0.0, 1.0);
      if (bA > 0.03) {
        final inner = side < 0 ? 1.0 : -1.0; // اتجاه الداخل
        final bx = cx + side * ex + gx * 0.5;
        final by = ey - er * 3.0 + gy * 0.4;
        var lift = 0.0;
        if (p.dots > 0.5 && side > 0) lift = -er * 1.1; // حاجب مرفوع في التفكير
        if (p.open > 0.3) lift = -er * 1.6; // مفاجأة: الحواجب لفوق
        final dIn = p.browIn * er * 1.9; // الداخل أوطى في الغضب
        final bp = Paint()..color = _blue.withOpacity(bA)..style = PaintingStyle.stroke..strokeWidth = thin.strokeWidth..strokeCap = StrokeCap.round;
        final L = er * 2.0;
        canvas.drawLine(Offset(bx - inner * L, by + lift - dIn * 0.6), Offset(bx + inner * L, by + lift + dIn), bp);
      }
    }
    // فقاعات التفكير
    if (p.dots > 0.05) {
      for (var i = 0; i < 3; i++) {
        final r = [0.014, 0.02, 0.028][i] * w;
        final c = Offset(cx + 0.36 * w + i * 0.08 * w, cy - 0.30 * w - i * 0.07 * w);
        canvas.drawCircle(c, r, Paint()..color = _blue.withOpacity(p.dots.clamp(0.0, 1.0))..style = PaintingStyle.stroke..strokeWidth = math.max(1.0, 0.016 * w));
      }
    }
    // الفم
    final my = cy + 0.17 * w + gy * 0.4;
    final o = math.max(p.open, s._mouth * 0.85).clamp(0.0, 1.0);
    var hw = p.hw * w * (1 - 0.3 * o);
    final ctrl = my + p.smile * 0.06 * w;
    final mx = cx + gx * 0.5;
    final path = Path()..moveTo(mx - hw, my);
    if (o < 0.07) {
      path.quadraticBezierTo(mx, my + p.smile * 0.12 * w, mx + hw, my);
      canvas.drawPath(path, thin);
    } else {
      path.quadraticBezierTo(mx, ctrl, mx + hw, my);
      path.quadraticBezierTo(mx, ctrl + o * 0.36 * w, mx - hw, my);
      path.close();
      canvas.drawPath(path, Paint()..color = const Color(0xFF0A1A2E));
      canvas.drawPath(path, thin);
    }
  }

  @override
  bool shouldRepaint(_FacePainter o) => true;
}

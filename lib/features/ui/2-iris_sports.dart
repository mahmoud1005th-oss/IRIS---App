import 'dart:async';
import 'package:flutter/material.dart';

// وضع الرياضة: ١٣ وضعية من الإحماء للختام، رسم بالكود (نفس رسومات الموافقة).
const Color _acc = Color(0xFF9DB9CE);
const Color _blue = Color(0xFF42A5FF); // الأزرق الأصلي بتاع الرسومات
const Color _bg = Color(0xFF05070D);

class _Pose {
  final String name, phase, tip;
  final int secs;
  final Offset head; // مركز الراس (مربع ١٠٠×١٠٠)
  final List<List<Offset>> lines;
  final bool ground;
  const _Pose(this.name, this.phase, this.tip, this.secs, this.head, this.lines,
      {this.ground = false});
}

Offset _o(double x, double y) => Offset(x, y);

final List<_Pose> _poses = [
  _Pose('قفز الجاك', 'إحماء', 'اقفز وافتح رجليك وإيديك فوق راسك وارجع.', 30, _o(50, 14), [
    [_o(50, 21), _o(50, 55)],
    [_o(50, 26), _o(41, 17), _o(35, 4)],
    [_o(50, 26), _o(59, 17), _o(65, 4)],
    [_o(50, 55), _o(36, 92)],
    [_o(50, 55), _o(64, 92)],
  ]),
  _Pose('تدوير الذراعين', 'إحماء', 'افتح إيديك جنب وارسم دواير صغيرة وبعدين كبيرة.', 30, _o(50, 14), [
    [_o(50, 21), _o(50, 55)],
    [_o(16, 26), _o(84, 26)],
    [_o(50, 55), _o(46, 92)],
    [_o(50, 55), _o(54, 92)],
  ]),
  _Pose('جري في المكان', 'إحماء', 'اجري مكانك بخفة وارفع ركبتيك.', 40, _o(52, 16), [
    [_o(51, 23), _o(50, 55)],
    [_o(51, 27), _o(40, 43), _o(36, 55)],
    [_o(51, 27), _o(61, 38), _o(70, 34)],
    [_o(50, 55), _o(44, 72), _o(32, 82)],
    [_o(50, 55), _o(62, 64), _o(56, 80)],
  ]),
  _Pose('وقفة وتنفس', 'إحماء', 'قف مستقيم وخد نفس عميق من مناخيرك.', 20, _o(50, 14), [
    [_o(50, 21), _o(50, 55)],
    [_o(50, 26), _o(47, 55)],
    [_o(50, 26), _o(53, 55)],
    [_o(50, 55), _o(45, 92)],
    [_o(50, 55), _o(55, 92)],
  ]),
  _Pose('قرفصاء', 'تمارين', 'الضهر مايل لقدام، الركبتين مثنية، الإيدين قدام. انزل واطلع ببطء.', 30, _o(62, 22), [
    [_o(58, 30), _o(38, 52)],
    [_o(38, 52), _o(66, 56), _o(58, 90)],
    [_o(58, 31), _o(82, 33)],
  ], ground: true),
  _Pose('ضغط: فوق', 'تمارين', 'الجسم مستقيم من الكعب للراس والذراعين مفرودة.', 20, _o(87, 42), [
    [_o(10, 88), _o(80, 50)],
    [_o(80, 52), _o(80, 90)],
  ], ground: true),
  _Pose('ضغط: تحت', 'تمارين', 'انزل بصدرك لتحت والجسم مستقيم، وبعدين ادفع.', 20, _o(92, 71), [
    [_o(6, 88), _o(80, 76)],
    [_o(80, 77), _o(72, 86), _o(82, 90)],
  ], ground: true),
  _Pose('بلانك على الكوعين', 'تمارين', 'اثبت والجسم خط مستقيم، شد بطنك ومتحبسش نفسك.', 30, _o(85, 61), [
    [_o(4, 88), _o(74, 66)],
    [_o(74, 67), _o(74, 90), _o(90, 90)],
  ], ground: true),
  _Pose('اندفاع (لانج)', 'تمارين', 'خطوة كبيرة لقدام، الركبة الأمامية فوق الكعب. بدّل الرجلين.', 30, _o(50, 12), [
    [_o(50, 20), _o(50, 50)],
    [_o(50, 24), _o(38, 37), _o(46, 44)],
    [_o(50, 24), _o(62, 37), _o(54, 44)],
    [_o(50, 50), _o(74, 58), _o(74, 90)],
    [_o(50, 50), _o(32, 74), _o(14, 86)],
  ], ground: true),
  _Pose('طيّ البطن', 'تمارين', 'نايم على ضهرك، ركبتيك مثنية، اطلع بكتفك لفوق من غير ما تشد رقبتك.', 30, _o(12, 62), [
    [_o(18, 66), _o(56, 86)],
    [_o(56, 86), _o(76, 64), _o(92, 88)],
    [_o(18, 64), _o(27, 55)],
  ], ground: true),
  _Pose('رفع الرجلين', 'تمارين', 'نايم على ضهرك، ارفع رجليك مفرودة لفوق وانزل ببطء.', 30, _o(8, 82), [
    [_o(14, 86), _o(60, 86)],
    [_o(60, 86), _o(66, 50)],
  ], ground: true),
  _Pose('إطالة جانبية', 'ختام', 'ارفع إيد فوق راسك وميّل جنب، وبعدين بدّل.', 30, _o(55, 16), [
    [_o(52, 22), _o(48, 52)],
    [_o(48, 52), _o(44, 92)],
    [_o(48, 52), _o(52, 92)],
    [_o(52, 24), _o(60, 10), _o(68, 2)],
    [_o(52, 26), _o(46, 38), _o(45, 50)],
  ]),
  _Pose('تهدئة وتنفس', 'ختام', 'قف مستقيم، شهيق من المناخير وزفير من الفم. اشرب ماية.', 30, _o(50, 14), [
    [_o(50, 21), _o(50, 55)],
    [_o(50, 26), _o(47, 55)],
    [_o(50, 26), _o(53, 55)],
    [_o(50, 55), _o(45, 92)],
    [_o(50, 55), _o(55, 92)],
  ]),
];

class _PosePainter extends CustomPainter {
  final _Pose p;
  _PosePainter(this.p);
  @override
  void paint(Canvas c, Size s) {
    final k = s.shortestSide / 100;
    final dx = (s.width - 100 * k) / 2, dy = (s.height - 100 * k) / 2;
    Offset m(Offset o) => Offset(dx + o.dx * k, dy + o.dy * k);
    final glow = Paint()
      ..color = _blue.withOpacity(.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * k / 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final line = Paint()
      ..color = _blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4 * k / 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (p.ground) {
      c.drawLine(m(_o(2, 92)), m(_o(98, 92)),
          Paint()..color = Colors.white24..strokeWidth = 1.5);
    }
    for (final pl in p.lines) {
      final path = Path()..moveTo(m(pl[0]).dx, m(pl[0]).dy);
      for (final q in pl.skip(1)) {
        path.lineTo(m(q).dx, m(q).dy);
      }
      c.drawPath(path, glow);
      c.drawPath(path, line);
    }
    c.drawCircle(m(p.head), 5.6 * k, glow);
    c.drawCircle(m(p.head), 5.6 * k, line);
  }

  @override
  bool shouldRepaint(covariant _PosePainter o) => o.p != p;
}

class SportsPage extends StatefulWidget {
  const SportsPage({super.key});
  @override
  State<SportsPage> createState() => _SportsPageState();
}

class _SportsPageState extends State<SportsPage> {
  int _i = 0;
  bool _run = false;
  int _left = _poses[0].secs;
  Timer? _t;

  void _go(int i) {
    if (i < 0 || i >= _poses.length) return;
    setState(() {
      _i = i;
      _left = _poses[i].secs;
    });
  }

  void _toggle() {
    if (_run) {
      _t?.cancel();
      setState(() => _run = false);
      return;
    }
    setState(() => _run = true);
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_left > 1) {
        setState(() => _left--);
      } else if (_i < _poses.length - 1) {
        _go(_i + 1);
      } else {
        _t?.cancel();
        setState(() {
          _run = false;
          _left = 0;
        });
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Widget _round(IconData ic, VoidCallback? f, {bool big = false}) => GestureDetector(
      onTap: f,
      child: Container(
          width: big ? 64 : 48,
          height: big ? 64 : 48,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: big ? _acc : Colors.transparent,
              border: Border.all(color: _acc, width: 1.5)),
          child: Icon(ic, color: big ? Colors.black : _acc, size: big ? 34 : 24)));

  @override
  Widget build(BuildContext context) {
    final p = _poses[_i];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(context)),
              const Expanded(
                  child: Text('الوضع الرياضي',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800))),
              Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Text('${_i + 1} / ${_poses.length}',
                      style: const TextStyle(color: Colors.white54))),
            ]),
            Text(p.phase,
                style: const TextStyle(
                    color: _acc, fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(p.name,
                style: const TextStyle(
                    color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SizedBox.expand(
                        child: CustomPaint(painter: _PosePainter(p))))),
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(p.tip,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 15, height: 1.6))),
            const SizedBox(height: 10),
            Text('$_left ث',
                style: const TextStyle(
                    color: _acc, fontSize: 30, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _round(Icons.skip_next_rounded, _i < _poses.length - 1 ? () => _go(_i + 1) : null),
              const SizedBox(width: 18),
              _round(_run ? Icons.pause_rounded : Icons.play_arrow_rounded, _toggle, big: true),
              const SizedBox(width: 18),
              _round(Icons.skip_previous_rounded, _i > 0 ? () => _go(_i - 1) : null),
            ]),
            const SizedBox(height: 12),
            SizedBox(
                height: 54,
                child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _poses.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => GestureDetector(
                        onTap: () => _go(i),
                        child: Container(
                            width: 54,
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: i == _i ? _acc : Colors.white12,
                                    width: i == _i ? 1.8 : 1)),
                            child: CustomPaint(painter: _PosePainter(_poses[i])))))),
            const SizedBox(height: 10),
            const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text('لو حسيت بألم حاد أو دوخة، وقّف وارتاح. وده مش بديل عن دكتور.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12))),
            const SizedBox(height: 10),
          ]),
        ),
      ),
    );
  }
}

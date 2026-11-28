import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../l10n.dart';
import 'login_page.dart' show LoginPage, kIrisAccent;

const String kOnboardSeenKey = 'onboard_seen';

// جولة التعريف (أول فتح بس): ٥ شرائح، كل واحدة فيها شكل متوهج بيتحرك + كارت زجاجي تحت
class IrisOnboard extends StatefulWidget {
  final int initialPage; // للمعاينة
  const IrisOnboard({super.key, this.initialPage = 0});

  @override
  State<IrisOnboard> createState() => _IrisOnboardState();
}

class _IrisOnboardState extends State<IrisOnboard>
    with SingleTickerProviderStateMixin {
  late final PageController _pc = PageController(initialPage: widget.initialPage);
  late final AnimationController _t =
      AnimationController(vsync: this, duration: const Duration(seconds: 8))
        ..repeat();
  late int _page = widget.initialPage;
  static const int _n = 5;

  @override
  void dispose() {
    _pc.dispose();
    _t.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(kOnboardSeenKey, true);
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 600),
      pageBuilder: (_, __, ___) => const LoginPage(),
      transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
    ));
  }

  void _next() {
    if (_page >= _n - 1) {
      _finish();
    } else {
      _pc.nextPage(
          duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: irisLang,
      builder: (context, lang, _) => Directionality(
        textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pc,
                itemCount: _n,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) => _Slide(index: i, t: _t, pc: _pc),
              ),
              // تخطي
              SafeArea(
                child: Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: _page == _n - 1 ? 0 : 1,
                    child: TextButton(
                      onPressed: _page == _n - 1 ? null : _finish,
                      child: Text(tr('skip'),
                          style: const TextStyle(color: Colors.white60, fontSize: 14)),
                    ),
                  ),
                ),
              ),
              // الكارت الزجاجي تحت
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(30),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0B131B).withOpacity(0.72),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: kIrisAccent.withOpacity(0.22)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 104),
                              child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              layoutBuilder: (cur, prev) => Stack(
                                alignment: AlignmentDirectional.topStart,
                                children: [...prev, if (cur != null) cur],
                              ),
                              child: Column(
                                key: ValueKey('$_page-$lang'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('ob${_page + 1}_t'),
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 27,
                                          height: 1.2,
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 8),
                                  Text(tr('ob${_page + 1}_s'),
                                      style: const TextStyle(
                                          color: Colors.white60,
                                          fontSize: 14.5,
                                          height: 1.4)),
                                ],
                              ),
                            )),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0; i < _n; i++)
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 250),
                                    margin: const EdgeInsets.symmetric(horizontal: 3),
                                    width: i == _page ? 22 : 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: i == _page
                                          ? kIrisAccent
                                          : Colors.white24,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              height: 52,
                              child: ElevatedButton(
                                onPressed: _next,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: kIrisAccent,
                                  foregroundColor: const Color(0xFF05080C),
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16)),
                                ),
                                child: Text(
                                    _page == _n - 1 ? tr('start') : tr('next'),
                                    style: const TextStyle(
                                        fontSize: 16, fontWeight: FontWeight.w800)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            TextButton(
                              onPressed: _finish,
                              child: Text(tr('have_account'),
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 13.5)),
                            ),
                          ],
                        ),
                      ),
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

class _Slide extends StatelessWidget {
  final int index;
  final Animation<double> t;
  final PageController pc;
  const _Slide({required this.index, required this.t, required this.pc});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    final w = MediaQuery.of(context).size.width;
    final s = math.min(w * 0.78, h * 0.36);
    return AnimatedBuilder(
      animation: t,
      builder: (context, _) {
        final v = t.value;
        final float = math.sin(v * 2 * math.pi);
        final tilt = math.sin(v * 2 * math.pi + 1.2) * 0.22;
        final pulse = 0.5 + 0.5 * math.sin(v * 4 * math.pi);
        return Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: const Alignment(0, -0.42),
              child: Container(
                width: s * 1.9,
                height: s * 1.9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    kIrisAccent.withOpacity(0.10 + 0.10 * pulse),
                    Colors.transparent,
                  ]),
                ),
              ),
            ),
            Align(
              alignment: const Alignment(0, -0.42),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..translate(0.0, float * 9)
                  ..rotateY(tilt)
                  ..rotateX(-tilt * 0.4),
                child: SizedBox(
                  width: s,
                  height: s,
                  child: Stack(fit: StackFit.expand, children: [
                    CustomPaint(painter: _HeroPainter(const [9, 1, 3, 2, 4][index], v)),
                    if (index == 4)
                      Padding(
                        padding: EdgeInsets.all(s * 0.14),
                        child: ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (r) => const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFD3E3EF), kIrisAccent, Color(0xFF5E7F96)],
                          ).createShader(r),
                          child: Image.asset('assets/icon/art.png', fit: BoxFit.contain),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HeroPainter extends CustomPainter {
  final int kind;
  final double t; // 0..1 loop
  _HeroPainter(this.kind, this.t);

  Paint _stroke(double w, {double a = 1, double blur = 0}) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = kIrisAccent.withOpacity(a);
    if (blur > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    return p;
  }

  // خط متوهج: طبقة ضبابية تحت طبقة حادة
  void _glow(Canvas c, Path path, double w, {double a = 1}) {
    c.drawPath(path, _stroke(w * 3.2, a: 0.45 * a, blur: 9));
    c.drawPath(path, _stroke(w, a: a));
  }

  void _glowCircle(Canvas c, Offset o, double r, double w, {double a = 1}) {
    _glow(c, Path()..addOval(Rect.fromCircle(center: o, radius: r)), w, a: a);
  }

  void _dot(Canvas c, Offset o, double r, {double a = 1}) {
    c.drawCircle(o, r * 2.6,
        Paint()..color = kIrisAccent.withOpacity(0.4 * a)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawCircle(o, r, Paint()..color = Colors.white.withOpacity(a));
  }

  @override
  void paint(Canvas c, Size sz) {
    final r = sz.width / 2;
    final o = Offset(r, r);
    final a2 = t * 2 * math.pi;
    switch (kind) {
      case 1: // سرعة البديهة: برق وشرارات
        final bolt = Path()
          ..moveTo(o.dx + r * 0.16, o.dy - r * 0.86)
          ..lineTo(o.dx - r * 0.42, o.dy + r * 0.06)
          ..lineTo(o.dx - r * 0.04, o.dy + r * 0.06)
          ..lineTo(o.dx - r * 0.2, o.dy + r * 0.86)
          ..lineTo(o.dx + r * 0.44, o.dy - r * 0.12)
          ..lineTo(o.dx + r * 0.05, o.dy - r * 0.12)
          ..close();
        final fl = 0.75 + 0.25 * math.sin(a2 * 3);
        c.drawPath(bolt, Paint()..color = kIrisAccent.withOpacity(0.16 * fl));
        _glow(c, bolt, 2.8, a: fl);
        for (var i = 0; i < 10; i++) {
          final ang = i * 2 * math.pi / 10 + 0.3;
          final ph = (t * 2 + i * 0.173) % 1.0;
          final r1 = r * (0.5 + 0.42 * ph);
          final p1 = o + Offset(math.cos(ang), math.sin(ang)) * r1;
          final p2 = o + Offset(math.cos(ang), math.sin(ang)) * (r1 + r * 0.06);
          c.drawLine(p1, p2, _stroke(2.0, a: (1 - ph) * 0.9));
        }
        _glowCircle(c, o, r * (0.55 + 0.3 * ((t * 2) % 1.0)), 1.2, a: 1 - ((t * 2) % 1.0));
        break;
      case 2: // العزيمة: جبل وسهم طالع
        final m = Path()
          ..moveTo(o.dx - r * 0.95, o.dy + r * 0.62)
          ..lineTo(o.dx - r * 0.38, o.dy - r * 0.12)
          ..lineTo(o.dx - r * 0.18, o.dy + r * 0.12)
          ..lineTo(o.dx + r * 0.2, o.dy - r * 0.5)
          ..lineTo(o.dx + r * 0.95, o.dy + r * 0.62)
          ..close();
        c.drawPath(m, Paint()..color = kIrisAccent.withOpacity(0.08));
        _glow(c, m, 2.4);
        _glow(c, Path()..moveTo(o.dx + r * 0.2, o.dy - r * 0.5)..lineTo(o.dx + r * 0.05, o.dy - r * 0.2)..lineTo(o.dx + r * 0.2, o.dy - r * 0.08)..lineTo(o.dx + r * 0.36, o.dy - r * 0.22), 1.2, a: 0.6);
        // سهم بيطلع لفوق ويتكرر
        final up = (t * 1.6) % 1.0;
        final ay = o.dy + r * 0.2 - up * r * 0.95;
        final al = math.sin(up * math.pi).clamp(0.0, 1.0);
        final ax = o.dx + r * 0.2;
        _glow(c, Path()..moveTo(ax, ay + r * 0.34)..lineTo(ax, ay - r * 0.1)..moveTo(ax - r * 0.13, ay + r * 0.03)..lineTo(ax, ay - r * 0.13)..lineTo(ax + r * 0.13, ay + r * 0.03), 2.6, a: al);
        // نجمة على القمة
        final tw = 0.6 + 0.4 * math.sin(a2 * 3);
        _dot(c, Offset(o.dx + r * 0.2, o.dy - r * 0.62), 3.4 * tw, a: tw);
        c.drawLine(o.translate(-r * 0.95, r * 0.66), o.translate(r * 0.95, r * 0.66), _stroke(1.0, a: 0.4));
        break;
      case 3: // اختيار النموذج: مخ من دوائر
        final pts = <Offset>[o];
        for (var i = 0; i < 6; i++) {
          final ang = i * math.pi / 3 + math.pi / 6;
          pts.add(o + Offset(math.cos(ang), math.sin(ang)) * r * 0.42);
        }
        for (var i = 0; i < 6; i++) {
          final ang = i * math.pi / 3;
          pts.add(o + Offset(math.cos(ang), math.sin(ang)) * r * 0.82);
        }
        final links = <List<int>>[];
        for (var i = 1; i <= 6; i++) {
          links.add([0, i]);
          links.add([i, i % 6 + 1]);
          links.add([i, 7 + (i - 1)]);
          links.add([i, 7 + (i % 6)]);
        }
        final path = Path();
        for (final l in links) {
          path.moveTo(pts[l[0]].dx, pts[l[0]].dy);
          path.lineTo(pts[l[1]].dx, pts[l[1]].dy);
        }
        _glow(c, path, 1.2, a: 0.7);
        for (var k = 0; k < links.length; k++) {
          final ph = (t * 2 + k * 0.137) % 1.0;
          final l = links[k];
          _dot(c, Offset.lerp(pts[l[0]], pts[l[1]], ph)!, 2.2, a: 0.9);
        }
        for (var i = 0; i < pts.length; i++) {
          final big = i == 0;
          _glowCircle(c, pts[i], big ? r * 0.14 : (i < 7 ? r * 0.07 : r * 0.05), big ? 2.4 : 1.6);
          if (big) c.drawCircle(pts[i], r * 0.06 * (0.8 + 0.4 * math.sin(a2 * 2)), Paint()..color = Colors.white.withOpacity(0.9));
        }
        break;
      case 4: // لمعة اللوجو: هالة وخطوط ضوء
        final k = 0.7 + 0.3 * math.sin(a2 * 2);
        c.drawCircle(o, r * 0.9, Paint()..shader = RadialGradient(colors: [kIrisAccent.withOpacity(0.35 * k), Colors.transparent]).createShader(Rect.fromCircle(center: o, radius: r * 0.9)));
        final fy = o.dy;
        c.drawRect(Rect.fromLTRB(o.dx - r * 1.1, fy - 1.2, o.dx + r * 1.1, fy + 1.2),
            Paint()..shader = LinearGradient(colors: [Colors.transparent, Colors.white.withOpacity(0.8 * k), Colors.transparent]).createShader(Rect.fromLTRB(o.dx - r * 1.1, 0, o.dx + r * 1.1, 1)));
        c.drawRect(Rect.fromLTRB(o.dx - 1.2, o.dy - r * 0.9, o.dx + 1.2, o.dy + r * 0.9),
            Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.white.withOpacity(0.45 * k), Colors.transparent]).createShader(Rect.fromLTRB(0, o.dy - r * 0.9, 1, o.dy + r * 0.9)));
        _glowCircle(c, o, r * 0.97, 1.0, a: 0.35);
        break;
      default: // الخصوصية: درع وقفل
        final sh = Path()
          ..moveTo(o.dx, o.dy - r * 0.84)
          ..cubicTo(o.dx + r * 0.3, o.dy - r * 0.66, o.dx + r * 0.6, o.dy - r * 0.62, o.dx + r * 0.72, o.dy - r * 0.6)
          ..cubicTo(o.dx + r * 0.74, o.dy + r * 0.2, o.dx + r * 0.5, o.dy + r * 0.62, o.dx, o.dy + r * 0.9)
          ..cubicTo(o.dx - r * 0.5, o.dy + r * 0.62, o.dx - r * 0.74, o.dy + r * 0.2, o.dx - r * 0.72, o.dy - r * 0.6)
          ..cubicTo(o.dx - r * 0.6, o.dy - r * 0.62, o.dx - r * 0.3, o.dy - r * 0.66, o.dx, o.dy - r * 0.84)
          ..close();
        c.drawPath(sh, Paint()..color = kIrisAccent.withOpacity(0.07));
        _glow(c, sh, 2.6);
        final inner = Path.from(sh).transform((Matrix4.identity()..translate(o.dx * 0.16, o.dy * 0.16)..scale(0.84)).storage);
        _glow(c, inner, 1.0, a: 0.4);
        // قفل
        final body = RRect.fromRectAndRadius(Rect.fromCenter(center: o.translate(0, r * 0.12), width: r * 0.5, height: r * 0.38), Radius.circular(r * 0.06));
        _glow(c, Path()..addRRect(body), 2.2);
        final sk = Rect.fromCenter(center: o.translate(0, -r * 0.1), width: r * 0.3, height: r * 0.4);
        _glow(c, Path()..addArc(sk, math.pi, math.pi)..moveTo(sk.left, sk.center.dy)..lineTo(sk.left, body.top)..moveTo(sk.right, sk.center.dy)..lineTo(sk.right, body.top), 2.2);
        _dot(c, o.translate(0, r * 0.12), 3.6);
        // لمعة بتعدّي على الدرع
        final x = o.dx - r * 0.9 + (t * 2 % 1.0) * r * 1.8;
        c.save();
        c.clipPath(sh);
        c.drawRect(Rect.fromLTWH(x - 14, 0, 28, sz.height),
            Paint()..shader = LinearGradient(colors: [Colors.transparent, Colors.white.withOpacity(0.28), Colors.transparent]).createShader(Rect.fromLTWH(x - 14, 0, 28, sz.height)));
        c.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _HeroPainter old) => old.t != t || old.kind != kind;
}

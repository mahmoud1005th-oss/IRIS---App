import 'package:flutter/material.dart';

/// أيقونات بيضاء بخطوط عريضة مرسومة بالكود (مش ألوان، زي ما اتفقنا).
enum G { photo, camera, file, cloud, notes, map, search, image, cap, canvas, bolt }

class IrisGlyph extends StatelessWidget {
  final G g;
  final double size;
  final Color color;
  const IrisGlyph(this.g, {super.key, this.size = 30, this.color = Colors.white});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size), painter: _GlyphPainter(g, color));
}

class _GlyphPainter extends CustomPainter {
  final G g;
  final Color color;
  _GlyphPainter(this.g, this.color);

  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 24;
    c.scale(k);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    RRect rr(double l, double t, double w, double h, [double r = 2.5]) =>
        RRect.fromLTRBR(l, t, l + w, t + h, Radius.circular(r));
    void line(double x1, double y1, double x2, double y2) =>
        c.drawLine(Offset(x1, y1), Offset(x2, y2), p);
    Path poly(List<double> v, {bool close = false}) {
      final q = Path()..moveTo(v[0], v[1]);
      for (var i = 2; i < v.length; i += 2) {
        q.lineTo(v[i], v[i + 1]);
      }
      if (close) q.close();
      return q;
    }

    void picture(double dx, double dy) {
      c.drawRRect(rr(3 + dx, 5 + dy, 18, 15), p);
      c.drawPath(poly([5.5 + dx, 17.5 + dy, 10 + dx, 12.5 + dy, 13 + dx, 15.5 + dy, 15 + dx, 13.5 + dy, 18.5 + dx, 17.5 + dy]), p);
      c.drawCircle(Offset(15.5 + dx, 9.5 + dy), 1.5, p);
    }

    switch (g) {
      case G.photo:
        picture(0, 0);
        line(3, 1.2, 3, 4.8);
        line(1.2, 3, 4.8, 3);
        break;
      case G.image:
        picture(0, 0);
        line(20, 1.2, 20, 4.8);
        line(18.2, 3, 21.8, 3);
        break;
      case G.camera:
        c.drawRRect(rr(3, 8, 18, 12), p);
        c.drawPath(poly([8, 8, 9.5, 5, 14.5, 5, 16, 8]), p);
        c.drawCircle(const Offset(12, 14), 3.3, p);
        break;
      case G.file:
        c.drawPath(poly([6, 3, 14, 3, 19, 8, 19, 21, 6, 21], close: true), p);
        c.drawPath(poly([14, 3, 14, 8, 19, 8]), p);
        line(9.5, 13, 15.5, 13);
        line(9.5, 17, 14, 17);
        break;
      case G.cloud:
        final q = Path()
          ..moveTo(7, 18.5)
          ..cubicTo(2.5, 18.5, 2.5, 11.5, 8, 11.2)
          ..cubicTo(8.8, 6.5, 16, 6.5, 16.6, 11.2)
          ..cubicTo(21.8, 11.2, 21.8, 18.5, 17.5, 18.5);
        c.drawPath(q, p);
        line(12, 17.5, 12, 11.5);
        c.drawPath(poly([9.6, 13.7, 12, 11.3, 14.4, 13.7]), p);
        break;
      case G.notes:
        c.drawRRect(rr(6.5, 3, 13, 18, 2.5), p);
        line(9.8, 8, 16, 8);
        line(9.8, 12, 16, 12);
        line(9.8, 16, 13.5, 16);
        line(3.5, 7, 6.5, 7);
        line(3.5, 12, 6.5, 12);
        line(3.5, 17, 6.5, 17);
        break;
      case G.map:
        c.drawPath(poly([3, 6.5, 9, 4, 15, 6.5, 21, 4, 21, 17.5, 15, 20, 9, 17.5, 3, 20], close: true), p);
        line(9, 4, 9, 17.5);
        line(15, 6.5, 15, 20);
        break;
      case G.search:
        c.drawCircle(const Offset(10, 10.5), 6, p);
        line(14.6, 15.2, 20, 20.5);
        line(19, 2.5, 19, 7);
        line(16.8, 4.8, 21.2, 4.8);
        break;
      case G.cap:
        c.drawPath(poly([12, 4, 22, 9, 12, 14, 2, 9], close: true), p);
        c.drawPath(poly([6, 11.8, 6, 16, 12, 19, 18, 16, 18, 11.8]), p);
        line(22, 9, 22, 15);
        break;
      case G.canvas:
        c.drawRRect(rr(3.5, 3.5, 17, 17, 4), p);
        line(8, 16, 16, 8);
        break;
      case G.bolt:
        c.drawCircle(const Offset(12, 12), 9.5, p);
        c.drawPath(poly([13, 6, 8.5, 12.8, 12, 12.8, 11, 18, 15.5, 11, 12, 11], close: true), p);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter o) => o.g != g || o.color != color;
}

/// ظهور متتابع: العنصر بيطلع من فوق أو من تحت بعد تأخير على حسب ترتيبه.
class StaggerIn extends StatefulWidget {
  final int index;
  final bool fromTop;
  final Widget child;
  final int stepMs;
  const StaggerIn(
      {super.key,
      required this.index,
      required this.child,
      this.fromTop = false,
      this.stepMs = 70});
  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 60 + widget.index * widget.stepMs), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: a,
      builder: (_, ch) => Opacity(
        opacity: a.value.clamp(0.0, 1.0),
        child: Transform.translate(
            offset: Offset(0, (1 - a.value) * (widget.fromTop ? -18 : 22)), child: ch),
      ),
      child: widget.child,
    );
  }
}

class AttachActions {
  final VoidCallback photos, camera, files, drive, notes, map, deep, image, student, canvas, energy;
  final bool deepOn;
  const AttachActions(
      {required this.photos,
      required this.camera,
      required this.files,
      required this.drive,
      required this.notes,
      required this.map,
      required this.deep,
      required this.image,
      required this.student,
      required this.canvas,
      required this.energy,
      this.deepOn = false});
}

Future<void> showAttachSheet(BuildContext context, AttachActions a) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF1C1D1F),
    barrierColor: Colors.black54,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AnimationStyle(
        duration: Duration(milliseconds: 420),
        reverseDuration: Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => Directionality(
        textDirection: TextDirection.rtl, child: _AttachBody(a: a)),
  );
}

class _AttachBody extends StatelessWidget {
  final AttachActions a;
  const _AttachBody({required this.a});

  @override
  Widget build(BuildContext context) {
    void go(VoidCallback f) {
      Navigator.pop(context);
      Future.delayed(const Duration(milliseconds: 80), f);
    }

    final tiles = <(G, String, VoidCallback, bool)>[
      (G.photo, 'الصور', a.photos, false),
      (G.camera, 'الكاميرا', a.camera, false),
      (G.file, 'الملفات', a.files, false),
      (G.cloud, 'Google Drive', a.drive, true),
      (G.notes, 'الملاحظات', a.notes, true),
      (G.map, 'خريطة', a.map, true),
    ];
    final rows = <(G, String, String, VoidCallback, bool)>[
      (G.search, 'Deep Search', a.deepOn ? 'شغّال دلوقتي، دوس تقفله' : 'بحث معمق في الويب بمصادر', a.deep, false),
      (G.image, 'إنشاء صورة', 'إنشاء الصور (٥ في اليوم)', a.image, false),
      (G.cap, 'وضع الطالب', 'شرح الدروس على السبورة', a.student, false),
      (G.canvas, 'Canvas', 'كتابة وكود وشرائح', a.canvas, true),
      (G.bolt, 'تركيز الطاقة', 'الوضع الرياضي: تمارين وتغذية وجري', a.energy, true),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.white38, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          SizedBox(
            height: 108,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: tiles.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final t = tiles[i];
                return StaggerIn(
                  index: i,
                  child: _Press(
                    onTap: () => go(t.$3),
                    child: Container(
                      width: 96,
                      decoration: BoxDecoration(
                          color: const Color(0xFF111213),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white10)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        IrisGlyph(t.$1, size: 32, color: t.$4 ? Colors.white54 : Colors.white),
                        const SizedBox(height: 8),
                        Text(t.$2,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: t.$4 ? Colors.white54 : Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800)),
                        if (t.$4)
                          const Text('قريباً',
                              style: TextStyle(color: Color(0xFFE6C77A), fontSize: 10)),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < rows.length; i++)
            StaggerIn(
              index: tiles.length + i,
              child: _Press(
                onTap: () => go(rows[i].$4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                  child: Row(children: [
                    IrisGlyph(rows[i].$1, size: 28, color: rows[i].$5 ? Colors.white54 : Colors.white),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(rows[i].$2,
                              style: TextStyle(
                                  color: rows[i].$5 ? Colors.white54 : Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                          if (rows[i].$5) ...const [
                            SizedBox(width: 8),
                            Text('قريباً',
                                style: TextStyle(color: Color(0xFFE6C77A), fontSize: 11)),
                          ],
                        ]),
                        Text(rows[i].$3,
                            style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// ضغطة: العنصر بيكبر ويلمع لما تلمسه.
class _Press extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _Press({required this.child, required this.onTap});
  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _d = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _d = true),
        onTapCancel: () => setState(() => _d = false),
        onTapUp: (_) => setState(() => _d = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _d ? 1.1 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: _d
                  ? [BoxShadow(color: Colors.white.withOpacity(.28), blurRadius: 18)]
                  : const [],
            ),
            child: widget.child,
          ),
        ),
      );
}


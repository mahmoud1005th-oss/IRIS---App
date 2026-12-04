import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'student_models.dart';
import 'student_tex.dart';

const Color kBoardBg = Color(0xFF0B0D0C);
const Color kChalk = Color(0xFFF2F0E6);
const Color kChalkDim = Color(0xFFB9C4BC);

/// عنصر مرسوم على السبورة
class BoardItem {
  final BoardOp op;
  final int stepId;
  const BoardItem(this.op, this.stepId);
  String get plain {
    switch (op.op) {
      case 'write':
      case 'box':
        return op.t;
      case 'math':
        return texToText(op.tex);
      case 'arrow':
        return '${op.from} ← ${op.t.isEmpty ? '' : '(${op.t}) '}${op.to}'.replaceAll('←', '→');
      case 'split':
        return '${op.left.join(' ، ')}  |  ${op.right.join(' ، ')}';
      case 'table':
        return [op.cols.join(' | '), for (final r in op.rows) r.join(' | ')].where((e) => e.trim().isNotEmpty).join('\n');
      case 'draw':
        return op.label;
      default:
        return '';
    }
  }
}

const _drawn = {'write', 'box', 'arrow', 'split', 'table', 'math', 'draw'};

/// العناصر الظاهرة على السبورة بعد تنفيذ الخطوات من 0 لحد upTo (شاملة). erase بتفضّي السبورة.
List<BoardItem> boardAt(List<BoardStep> steps, int upTo) {
  final items = <BoardItem>[];
  for (var i = 0; i < steps.length && i <= upTo; i++) {
    for (final o in steps[i].ops) {
      if (o.op == 'erase') {
        items.clear();
      } else if (_drawn.contains(o.op)) {
        items.add(BoardItem(o, steps[i].id));
      }
    }
  }
  return items;
}

Color _col(String n) {
  switch (n.toLowerCase()) {
    case 'red':
    case 'أحمر':
      return const Color(0xFFFF8A80);
    case 'yellow':
    case 'أصفر':
      return const Color(0xFFFFE082);
    case 'blue':
    case 'أزرق':
      return const Color(0xFF90CAF9);
    case 'green':
    case 'أخضر':
      return const Color(0xFFA5D6A7);
    case 'orange':
      return const Color(0xFFFFCC80);
    default:
      return kChalk;
  }
}

class BoardView extends StatefulWidget {
  final List<BoardItem> items;
  final int currentStepId; // العناصر بتاعة الخطوة دي بتتكتب قدام العين
  final void Function(double dy)? onLast; // مكان آخر سطر (للعصاية)
  const BoardView({super.key, required this.items, this.currentStepId = -1, this.onLast});
  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  final _sc = ScrollController();
  final _lastKey = GlobalKey();
  final _frameKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _sc.addListener(_report);
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  void _report() {
    if (widget.onLast == null || !mounted) return;
    try {
      final fb = _frameKey.currentContext?.findRenderObject() as RenderBox?;
      final lb = _lastKey.currentContext?.findRenderObject() as RenderBox?;
      if (fb == null || !fb.hasSize) return;
      double dy = fb.size.height * 0.3;
      if (lb != null && lb.hasSize) {
        dy = lb.localToGlobal(Offset(0, math.min(lb.size.height / 2, 16)), ancestor: fb).dy;
      }
      widget.onLast!(dy.clamp(20.0, fb.size.height - 40.0));
    } catch (_) {}
  }

  @override
  void didUpdateWidget(BoardView old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    Future.delayed(const Duration(milliseconds: 450), _report);
    if (widget.items.length > old.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_sc.hasClients) {
          _sc.animateTo(_sc.position.maxScrollExtent, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
        }
      });
    }
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // إطار خشب + سبورة سودا + حامل طباشير
    return Container(
      key: _frameKey,
      padding: const EdgeInsets.fromLTRB(9, 9, 9, 0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8A5A2B), Color(0xFF6B4320), Color(0xFF8A5A2B)]),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(color: kBoardBg, borderRadius: BorderRadius.circular(3), border: Border.all(color: const Color(0xFF3A2A18), width: 2)),
            child: widget.items.isEmpty
                ? const Center(child: Text('السبورة فاضية', style: TextStyle(color: kChalkDim, fontSize: 16)))
                : ListView.separated(
                    controller: _sc,
                    padding: const EdgeInsets.all(14),
                    itemCount: widget.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (c, i) {
                      final it = widget.items[i];
                      final cur = it.stepId == widget.currentStepId;
                      Widget w = SafeItem(item: it, reveal: cur);
                      if (cur && !_isText(it.op.op)) {
                        w = TweenAnimationBuilder<double>(
                          key: ValueKey('a${it.stepId}_$i'),
                          tween: Tween(begin: 0, end: 1),
                          duration: Duration(milliseconds: 600 + 150 * i.clamp(0, 4)),
                          curve: Curves.easeOut,
                          builder: (c, v, ch) => Opacity(opacity: v, child: ch),
                          child: w,
                        );
                      }
                      if (i == widget.items.length - 1) w = KeyedSubtree(key: _lastKey, child: w);
                      return w;
                    },
                  ),
          ),
        ),
        Container(
          height: 16,
          margin: const EdgeInsets.only(top: 0),
          child: Stack(children: [
            Positioned.fill(child: Container(decoration: const BoxDecoration(color: Color(0xFF9A6A38), border: Border(top: BorderSide(color: Color(0xFFB98650), width: 2))))),
            Positioned(left: 24, top: 4, child: Container(width: 26, height: 6, decoration: BoxDecoration(color: const Color(0xFFF2F0E6), borderRadius: BorderRadius.circular(3)))),
            Positioned(left: 60, top: 4, child: Container(width: 26, height: 6, decoration: BoxDecoration(color: const Color(0xFFF5D246), borderRadius: BorderRadius.circular(3)))),
          ]),
        ),
      ]),
    );
  }
}

bool _isText(String op) => op == 'write' || op == 'box' || op == 'math';

/// كتابة بالطباشير: الحروف بتظهر واحد واحد. الحجم محجوز من أول لحظة.
class ChalkText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final TextAlign align;
  final TextDirection dir;
  final bool reveal;
  const ChalkText(this.text, {super.key, required this.style, this.align = TextAlign.start, this.dir = TextDirection.rtl, this.reveal = false});
  @override
  State<ChalkText> createState() => _ChalkTextState();
}

class _ChalkTextState extends State<ChalkText> {
  Timer? _t;
  int _n = 0;
  @override
  void initState() {
    super.initState();
    final len = widget.text.length;
    if (!widget.reveal || len == 0) {
      _n = len;
      return;
    }
    _n = 0;
    final ms = (1100 / math.max(len, 1)).clamp(18, 60).round();
    _t = Timer.periodic(Duration(milliseconds: ms), (t) {
      if (!mounted) return;
      if (_n >= len) {
        t.cancel();
        return;
      }
      setState(() => _n++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.style.copyWith(shadows: const [Shadow(color: Color(0x55FFFFFF), blurRadius: 3)]);
    final full = widget.text;
    if (_n >= full.length) {
      return Text(full, textAlign: widget.align, textDirection: widget.dir, style: st);
    }
    return Stack(children: [
      Opacity(opacity: 0, child: Text(full, textAlign: widget.align, textDirection: widget.dir, style: st)),
      Text(full.substring(0, _n), textAlign: widget.align, textDirection: widget.dir, style: st),
    ]);
  }
}

/// السبورة + المدرس واقف جنبها وعصايته على آخر سطر.
class TeacherBoard extends StatefulWidget {
  final List<BoardItem> items;
  final int currentStepId;
  final bool female;
  const TeacherBoard({super.key, required this.items, required this.currentStepId, required this.female});
  @override
  State<TeacherBoard> createState() => _TeacherBoardState();
}

class _TeacherBoardState extends State<TeacherBoard> {
  double _py = 40;
  @override
  Widget build(BuildContext context) {
    final aspect = widget.female ? 280 / 640 : 371 / 640;
    final tipFrac = widget.female ? 0.261 : 0.168;
    final asset = widget.female ? 'assets/teachers/1-teacher_nada.png' : 'assets/teachers/2-teacher_shaker.png';
    return LayoutBuilder(builder: (ctx, bc) {
      final th = math.min(bc.maxHeight, 210.0);
      final tw = th * aspect;
      final tipX = bc.maxWidth - tw;
      final tipY = bc.maxHeight - th + tipFrac * th;
      return Stack(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: BoardView(key: const Key('stu_board'), items: widget.items, currentStepId: widget.currentStepId, onLast: (y) {
            if ((y - _py).abs() > 2 && mounted) setState(() => _py = y);
          })),
          SizedBox(
            width: tw,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                height: th,
                width: tw,
                decoration: const BoxDecoration(boxShadow: []),
                child: Image.asset(asset, key: const Key('stu_teacher'), fit: BoxFit.contain, alignment: Alignment.bottomCenter, errorBuilder: (_, __, ___) => const SizedBox()),
              ),
            ),
          ),
        ]),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _StickPainter(Offset(tipX, tipY), Offset(tipX - 34, _py + 9))),
          ),
        ),
      ]);
    });
  }
}

class _StickPainter extends CustomPainter {
  final Offset a, b;
  const _StickPainter(this.a, this.b);
  @override
  void paint(Canvas c, Size s) {
    c.drawLine(a, b, Paint()..color = const Color(0xFFD9A25E)..strokeWidth = 4..strokeCap = StrokeCap.round);
    c.drawCircle(b, 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _StickPainter o) => o.a != a || o.b != b;
}

/// أي عنصر بيفشل في الرسم يتعرض كنص عادي بدل ما السبورة تقع.
class SafeItem extends StatelessWidget {
  final BoardItem item;
  final bool reveal;
  const SafeItem({super.key, required this.item, this.reveal = false});
  @override
  Widget build(BuildContext context) {
    try {
      return _build(item.op);
    } catch (_) {
      return Text(item.plain, textDirection: TextDirection.rtl, style: const TextStyle(color: kChalk, fontSize: 18));
    }
  }

  Widget _build(BoardOp o) {
    switch (o.op) {
      case 'write':
        return _write(o);
      case 'box':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(border: Border.all(color: _col(o.color) == kChalk ? const Color(0xFF9DB9CE) : _col(o.color), width: 2), borderRadius: BorderRadius.circular(10)),
          child: ChalkText(o.t, reveal: reveal, align: TextAlign.center, style: const TextStyle(color: kChalk, fontSize: 19, height: 1.5)),
        );
      case 'math':
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(10)),
            child: ChalkText(texToText(o.tex), reveal: reveal, dir: TextDirection.ltr, align: TextAlign.center, style: const TextStyle(color: Color(0xFFFFE082), fontSize: 24, height: 1.5, fontWeight: FontWeight.w600)),
          ),
        );
      case 'arrow':
        return _arrow(o);
      case 'split':
        return _split(o);
      case 'table':
        return _table(o);
      case 'draw':
        return _draw(o);
    }
    return const SizedBox.shrink();
  }

  Widget _write(BoardOp o) {
    final top = o.at == 'top';
    final bottom = o.at == 'bottom';
    final align = o.at == 'left' ? Alignment.centerLeft : (o.at == 'right' ? Alignment.centerRight : Alignment.center);
    return Align(
      alignment: top || bottom ? Alignment.center : align,
      child: Container(
        padding: bottom ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6) : EdgeInsets.zero,
        decoration: bottom ? BoxDecoration(color: const Color(0x22FFE082), borderRadius: BorderRadius.circular(8)) : null,
        child: ChalkText(o.t,
            reveal: reveal,
            align: top || bottom ? TextAlign.center : TextAlign.start,
            style: TextStyle(color: top ? const Color(0xFFFFE082) : _col(o.color), fontSize: top ? 24 : 19, height: 1.5, fontWeight: top ? FontWeight.w700 : FontWeight.w500, decoration: null)),
      ),
    );
  }

  Widget _arrow(BoardOp o) {
    Widget chip(String t) => Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(border: Border.all(color: kChalkDim), borderRadius: BorderRadius.circular(8)),
            child: Text(t, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: const TextStyle(color: kChalk, fontSize: 16)),
          ),
        );
    return Row(textDirection: TextDirection.rtl, mainAxisAlignment: MainAxisAlignment.center, children: [
      chip(o.from),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (o.t.isNotEmpty) Text(o.t, textDirection: TextDirection.rtl, style: const TextStyle(color: kChalkDim, fontSize: 13)),
          const SizedBox(width: 56, height: 18, child: CustomPaint(painter: _ArrowPainter())),
        ]),
      ),
      chip(o.to),
    ]);
  }

  Widget _split(BoardOp o) {
    Widget col(List<String> l) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final s in l)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text('• $s', textDirection: TextDirection.rtl, style: const TextStyle(color: kChalk, fontSize: 17, height: 1.4)),
              )
          ]),
        );
    return IntrinsicHeight(
      child: Row(textDirection: TextDirection.rtl, crossAxisAlignment: CrossAxisAlignment.start, children: [
        col(o.right.isNotEmpty ? o.right : o.left),
        Container(width: 2, margin: const EdgeInsets.symmetric(horizontal: 10), color: kChalkDim),
        col(o.right.isNotEmpty ? o.left : const []),
      ]),
    );
  }

  Widget _table(BoardOp o) {
    final cols = o.cols;
    final rows = o.rows;
    final n = math.max(cols.length, rows.fold<int>(0, (m, r) => math.max(m, r.length)));
    if (n == 0) return const SizedBox.shrink();
    List<String> pad(List<String> r) => [...r, for (var i = r.length; i < n; i++) ''];
    Widget cell(String t, {bool head = false}) => Padding(
          padding: const EdgeInsets.all(8),
          child: Text(t, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: TextStyle(color: head ? const Color(0xFFFFE082) : kChalk, fontSize: 16, fontWeight: head ? FontWeight.w700 : FontWeight.w400)),
        );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Table(
        border: TableBorder.all(color: kChalkDim, width: 1),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          if (cols.isNotEmpty) TableRow(decoration: const BoxDecoration(color: Color(0x22FFFFFF)), children: [for (final c in pad(cols)) cell(c, head: true)]),
          for (final r in rows) TableRow(children: [for (final c in pad(r)) cell(c)]),
        ],
      ),
    );
  }

  Widget _draw(BoardOp o) {
    return Column(children: [
      SizedBox(height: 110, width: 160, child: CustomPaint(painter: _ShapePainter(o.kind))),
      if (o.label.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(o.label, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: const TextStyle(color: kChalk, fontSize: 16))),
    ]);
  }
}

Paint _chalk([double w = 2.6]) => Paint()
  ..color = kChalk
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();
  @override
  void paint(Canvas c, Size s) {
    final p = _chalk();
    final y = s.height / 2;
    c.drawLine(Offset(s.width, y), Offset(2, y), p);
    c.drawLine(Offset(2, y), Offset(12, y - 6), p);
    c.drawLine(Offset(2, y), Offset(12, y + 6), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _ShapePainter extends CustomPainter {
  final String kind;
  const _ShapePainter(this.kind);
  @override
  void paint(Canvas c, Size s) {
    final p = _chalk();
    final cx = s.width / 2, cy = s.height / 2;
    switch (kind) {
      case 'line':
        c.drawLine(Offset(10, cy), Offset(s.width - 10, cy), p);
        break;
      case 'underline':
        c.drawLine(Offset(10, cy), Offset(s.width - 10, cy), _chalk(4));
        break;
      case 'axis':
        c.drawLine(Offset(14, s.height - 14), Offset(s.width - 8, s.height - 14), p);
        c.drawLine(Offset(14, s.height - 14), const Offset(14, 8), p);
        c.drawLine(Offset(s.width - 8, s.height - 14), Offset(s.width - 18, s.height - 20), p);
        c.drawLine(const Offset(14, 8), const Offset(8, 18), p);
        c.drawLine(const Offset(14, 8), const Offset(20, 18), p);
        final path = Path()..moveTo(20, s.height - 24);
        for (var x = 0.0; x <= 1.0; x += 0.05) {
          path.lineTo(20 + x * (s.width - 40), s.height - 24 - math.pow(x, 2) * (s.height - 44));
        }
        c.drawPath(path, Paint()..color = const Color(0xFFFFE082)..style = PaintingStyle.stroke..strokeWidth = 2.6);
        break;
      case 'triangle':
        final t = Path()..moveTo(cx, 10)..lineTo(s.width - 20, s.height - 10)..lineTo(20, s.height - 10)..close();
        c.drawPath(t, p);
        break;
      case 'gravity':
        // كوكب في تحت، جسم فوق، وسهم القوة (الوزن) ناحية الكوكب
        c.save();
        c.clipRect(Offset.zero & s);
        final pr = s.width * 0.9;
        c.drawCircle(Offset(cx, s.height - 16 + pr), pr, _chalk(2.4));
        c.restore();
        final obj = Rect.fromCenter(center: Offset(cx, s.height * 0.22), width: 26, height: 26);
        c.drawRect(obj, p);
        final fy0 = obj.bottom + 4, fy1 = s.height - 24;
        final fp = Paint()..color = const Color(0xFFFF8A80)..strokeWidth = 3.2..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
        c.drawLine(Offset(cx, fy0), Offset(cx, fy1), fp);
        c.drawLine(Offset(cx, fy1), Offset(cx - 8, fy1 - 10), fp);
        c.drawLine(Offset(cx, fy1), Offset(cx + 8, fy1 - 10), fp);
        break;
      case 'force':
        // جسم على سطح وسهم قوة أفقي
        final gy = s.height * 0.72;
        c.drawLine(Offset(10, gy), Offset(s.width - 10, gy), _chalk(2.4));
        final bx = Rect.fromLTWH(cx - 22, gy - 38, 44, 38);
        c.drawRect(bx, p);
        final ap = Paint()..color = const Color(0xFFFFE082)..strokeWidth = 3.2..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
        final ay = gy - 19;
        c.drawLine(Offset(bx.right + 2, ay), Offset(s.width - 14, ay), ap);
        c.drawLine(Offset(s.width - 14, ay), Offset(s.width - 24, ay - 8), ap);
        c.drawLine(Offset(s.width - 14, ay), Offset(s.width - 24, ay + 8), ap);
        break;
      case 'atom':
        final o = _chalk(2);
        for (var i = 0; i < 3; i++) {
          c.save();
          c.translate(cx, cy);
          c.rotate(i * math.pi / 3);
          c.drawOval(Rect.fromCenter(center: Offset.zero, width: s.width * 0.8, height: s.height * 0.32), o);
          c.restore();
        }
        c.drawCircle(Offset(cx, cy), 6, Paint()..color = const Color(0xFFFFE082));
        break;
      case 'flask':
        final f = Path()
          ..moveTo(cx - 12, 8)
          ..lineTo(cx - 12, cy - 6)
          ..lineTo(cx - 46, s.height - 12)
          ..lineTo(cx + 46, s.height - 12)
          ..lineTo(cx + 12, cy - 6)
          ..lineTo(cx + 12, 8);
        c.drawPath(f, p);
        c.drawLine(Offset(cx - 12, 8), Offset(cx + 12, 8), p);
        c.drawLine(Offset(cx - 30, s.height - 40), Offset(cx + 30, s.height - 40), Paint()..color = const Color(0xFF90CAF9)..strokeWidth = 3);
        break;
      case 'checkmark':
        final ck = Path()..moveTo(cx - 34, cy)..lineTo(cx - 8, cy + 26)..lineTo(cx + 40, cy - 28);
        c.drawPath(ck, Paint()..color = const Color(0xFFA5D6A7)..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
        break;
      default:
        c.drawCircle(Offset(cx, cy), math.min(cx, cy) - 8, p);
    }
  }

  @override
  bool shouldRepaint(covariant _ShapePainter old) => old.kind != kind;
}

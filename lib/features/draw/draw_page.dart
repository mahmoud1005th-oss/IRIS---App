// صفحة الرسم: القلم بيتحرك ويرسم الصورة خطوة بخطوة.
// الهندسة بتيجي من الـ Worker من مسار /draw (نقاط، مش صورة)، وهنا بنحوّلها
// لخطوط ناعمة وبنمشي عليها بالطول عشان القلم يبان وهو بيرسم.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/services/chat_service.dart' show kChatEndpoint, kAppToken;

const Color _kInk = Color(0xFF9DB9CE);
const Color _kCanvas = Color(0xFF0E1014);
const Color _kPaper = Color(0xFF11151A);

class DrawPage extends StatefulWidget {
  const DrawPage({super.key, this.prompt, this.strokes});
  final String? prompt;
  final List<List<Offset>>? strokes;

  @override
  State<DrawPage> createState() => _DrawPageState();
}

class _DrawPageState extends State<DrawPage> with SingleTickerProviderStateMixin {
  final TextEditingController _text = TextEditingController();
  final GlobalKey _boundary = GlobalKey();

  AnimationController? _anim;
  List<Path> _paths = <Path>[];
  List<ui.PathMetric> _metrics = <ui.PathMetric>[];
  double _total = 1;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    final injected = widget.strokes;
    if (injected != null && injected.isNotEmpty) {
      _prepare(injected);
      return;
    }
    final p = (widget.prompt ?? '').trim();
    if (p.isNotEmpty) {
      _text.text = p;
      _load(p);
    }
  }

  @override
  void dispose() {
    _anim?.dispose();
    _text.dispose();
    super.dispose();
  }

  static const Map<String, List<String>> _library = <String, List<String>>{
    'cat': <String>['قطة', 'قط', 'قطة صغيرة', 'cat'],
    'dog': <String>['كلب', 'كلبة', 'dog'],
    'house': <String>['بيت', 'منزل', 'house'],
    'flower': <String>['وردة', 'زهرة', 'flower'],
    'star': <String>['نجمة', 'نجم', 'star'],
    'heart': <String>['قلب', 'heart'],
    'tree': <String>['شجرة', 'tree'],
    'car': <String>['عربية', 'سيارة', 'car'],
  };

  String? _subjectFor(String prompt) {
    final q = prompt.trim().toLowerCase();
    for (final e in _library.entries) {
      for (final k in e.value) {
        if (q == k.toLowerCase() || q.contains(k.toLowerCase())) return e.key;
      }
    }
    return null;
  }

  Future<void> _load(String prompt) async {
    if (prompt.trim().isEmpty) return;
    final subject = _subjectFor(prompt);
    if (subject != null) {
      try {
        final raw = await rootBundle.loadString('assets/draw_library/$subject.json');
        final strokes = _parseStrokes(jsonDecode(raw) as Map<String, dynamic>);
        if (strokes.length >= 6) {
          _prepare(strokes);
          return;
        }
      } catch (_) {
        // مفيش ملف للموضوع ده، نكمّل للـ Worker
      }
    }
    setState(() {
      _loading = true;
      _error = null;
      _done = false;
    });
    try {
      final res = await http
          .post(
            Uri.parse('$kChatEndpoint/draw'),
            headers: <String, String>{
              'Content-Type': 'application/json',
              if (kAppToken.isNotEmpty) 'X-IRIS-Token': kAppToken,
            },
            body: jsonEncode(<String, dynamic>{'prompt': prompt, 'variant': 4}),
          )
          .timeout(const Duration(seconds: 90));
      if (res.statusCode != 200) {
        setState(() {
          _loading = false;
          _error = 'مقدرتش أرسم دلوقتي (${res.statusCode}). جرّب تاني.';
        });
        return;
      }
      final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final strokes = _parseStrokes(body);
      if (strokes.length < 6) {
        setState(() {
          _loading = false;
          _error = 'الرسمة طلعت ناقصة. جرّب تاني.';
        });
        return;
      }
      _prepare(strokes);
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'حصلت مشكلة في الاتصال. جرّب تاني.';
      });
    }
  }

  List<List<Offset>> _parseStrokes(Map<String, dynamic> body) {
    final raw = body['strokes'];
    final strokes = <List<Offset>>[];
    if (raw is List) {
      for (final s in raw) {
        final pts = <Offset>[];
        final list = (s is Map) ? s['points'] : null;
        if (list is List) {
          for (final p in list) {
            if (p is List && p.length >= 2) {
              pts.add(Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()));
            }
          }
        }
        if (pts.length >= 2) strokes.add(pts);
      }
    }
    return strokes;
  }

  /// Catmull-Rom عبر النقاط ثم تحويلها لمسار ناعم، وحساب الطول الكلي.
  void _prepare(List<List<Offset>> strokes) {
    final paths = <Path>[];
    var total = 0.0;
    for (final s in strokes) {
      final dense = _smooth(s);
      final path = Path()..moveTo(dense.first.dx, dense.first.dy);
      for (var i = 1; i < dense.length; i++) {
        path.lineTo(dense[i].dx, dense[i].dy);
      }
      for (final m in path.computeMetrics()) {
        total += m.length;
      }
      paths.add(path);
    }
    _anim?.dispose();
    final ms = (total * 0.9).clamp(3500.0, 20000.0).toInt();
    final anim = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: ms),
    );
    anim.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _done = true);
      }
    });
    setState(() {
      _paths = paths;
      _metrics = <ui.PathMetric>[for (final p in paths) ...p.computeMetrics()];
      _total = total <= 0 ? 1 : total;
      _anim = anim;
      _loading = false;
      _done = false;
    });
    anim.forward(from: 0);
  }

  List<Offset> _smooth(List<Offset> pts) => smoothStroke(pts);

  Future<void> _save() async {
    if (_saving || _paths.isEmpty) return;
    setState(() => _saving = true);
    try {
      final ctx = _boundary.currentContext;
      final obj = ctx?.findRenderObject();
      if (obj is! RenderRepaintBoundary) throw 'no boundary';
      final image = await obj.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw 'no bytes';
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/iris_draw_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await OpenFilex.open(file.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('مقدرتش أحفظ الرسمة')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final anim = _anim;
    return Scaffold(
      backgroundColor: _kCanvas,
      appBar: AppBar(
        backgroundColor: _kCanvas,
        elevation: 0,
        title: const Text('ارسم', style: TextStyle(color: _kInk, fontSize: 18)),
        iconTheme: const IconThemeData(color: _kInk),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _text,
                      style: const TextStyle(color: Colors.white70),
                      textInputAction: TextInputAction.go,
                      onSubmitted: (v) => _load(v),
                      decoration: const InputDecoration(
                        hintText: 'ارسم إيه؟',
                        hintStyle: TextStyle(color: Colors.white24),
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _loading ? null : () => _load(_text.text),
                    icon: const Icon(Icons.auto_fix_high, color: _kInk),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _kPaper,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: _kInk.withOpacity(0.18)),
                      ),
                      child: RepaintBoundary(
                        key: _boundary,
                        child: _loading
                            ? const Center(
                                child: CircularProgressIndicator(color: _kInk, strokeWidth: 2),
                              )
                            : _error != null
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Text(
                                        _error!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(color: Colors.white54, height: 1.6),
                                      ),
                                    ),
                                  )
                                : anim == null
                                    ? const Center(
                                        child: Text('اكتب حاجة وخلّي القلم يرسمها',
                                            style: TextStyle(color: Colors.white38)),
                                      )
                                    : AnimatedBuilder(
                                        animation: anim,
                                        builder: (_, __) => CustomPaint(
                                          painter: DrawPenPainter(
                                            paths: _paths,
                                            metrics: _metrics,
                                            total: _total,
                                            progress: anim.value,
                                          ),
                                          size: Size.infinite,
                                        ),
                                      ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _loading || _paths.isEmpty ? null : () => _load(_text.text),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _kInk,
                        side: BorderSide(color: _kInk.withOpacity(0.4)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('ارسم تاني'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _done && !_saving ? _save : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kInk,
                        foregroundColor: _kCanvas,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(_saving ? '...' : 'احفظ الصورة'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DrawPenPainter extends CustomPainter {
  DrawPenPainter({
    required this.paths,
    required this.metrics,
    required this.total,
    required this.progress,
  });

  final List<Path> paths;
  final List<ui.PathMetric> metrics;
  final double total;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const double vb = 1000;
    final scale = math.min(size.width, size.height) / vb;
    canvas.save();
    canvas.translate((size.width - vb * scale) / 2, (size.height - vb * scale) / 2);
    canvas.scale(scale);

    final paint = Paint()
      ..color = _kInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    var budget = total * progress;
    Offset? nib;
    const double fade = 34;
    double nibAlpha = 0;
    for (var i = 0; i < paths.length; i++) {
      if (budget <= 0) break;
      final m = metrics.length > i ? metrics[i] : null;
      if (m == null) continue;
      if (budget >= m.length) {
        canvas.drawPath(paths[i], paint);
        final tan = m.getTangentForOffset(m.length);
        nib = tan?.position;
        budget -= m.length;
        nibAlpha = 0;
      } else {
        final part = m.extractPath(0, budget);
        canvas.drawPath(part, paint);
        final tan = m.getTangentForOffset(budget);
        nib = tan?.position;
        final head = budget < fade ? budget / fade : 1.0;
        final tail = (m.length - budget) < fade ? (m.length - budget) / fade : 1.0;
        nibAlpha = math.min(head, tail).clamp(0.0, 1.0);
        budget = 0;
      }
    }
    if (nib != null && nibAlpha > 0.02) {
      canvas.drawCircle(nib, 9, Paint()..color = const Color(0xFFF0F5FA).withOpacity(nibAlpha));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DrawPenPainter old) => old.progress != progress;
}

/// Catmull-Rom: turns the model's corner points into a smooth pen line.
List<Offset> smoothStroke(List<Offset> pts) {
  if (pts.length < 3) return pts;
  final p = <Offset>[pts.first, ...pts, pts.last];
  final out = <Offset>[];
  const steps = 8;
  for (var i = 1; i < p.length - 2; i++) {
    final p0 = p[i - 1], p1 = p[i], p2 = p[i + 1], p3 = p[i + 2];
    for (var j = 0; j < steps; j++) {
      final t = j / steps;
      final t2 = t * t, t3 = t2 * t;
      final x = 0.5 *
          ((2 * p1.dx) +
              (-p0.dx + p2.dx) * t +
              (2 * p0.dx - 5 * p1.dx + 4 * p2.dx - p3.dx) * t2 +
              (-p0.dx + 3 * p1.dx - 3 * p2.dx + p3.dx) * t3);
      final y = 0.5 *
          ((2 * p1.dy) +
              (-p0.dy + p2.dy) * t +
              (2 * p0.dy - 5 * p1.dy + 4 * p2.dy - p3.dy) * t2 +
              (-p0.dy + 3 * p1.dy - 3 * p2.dy + p3.dy) * t3);
      out.add(Offset(x, y));
    }
  }
  out.add(pts.last);
  return out;
}


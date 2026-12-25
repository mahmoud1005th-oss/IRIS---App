import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iris_app/features/draw/draw_page.dart';

// رسمة القطة اللي الـ Worker رجّعها فعلاً، متخزنة هنا عشان الفريمات تطلع من
// نفس الكود اللي على الموبايل من غير ما التست يحتاج نت.
const String _samplePath = 'assets/draw_library/cat.json';

void main() {
  test('renders the pen frames from the live sample drawing', () async {
    final raw = jsonDecode(File(_samplePath).readAsStringSync()) as Map<String, dynamic>;
    final strokes = <List<Offset>>[];
    for (final s in raw['strokes'] as List) {
      final pts = <Offset>[];
      for (final p in (s as Map)['points'] as List) {
        pts.add(Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()));
      }
      if (pts.length >= 2) strokes.add(pts);
    }
    expect(strokes.length, greaterThan(6));

    final paths = <Path>[];
    final metrics = <ui.PathMetric>[];
    var total = 0.0;
    for (final s in strokes) {
      final dense = smoothStroke(s);
      final path = Path()..moveTo(dense.first.dx, dense.first.dy);
      for (var i = 1; i < dense.length; i++) {
        path.lineTo(dense[i].dx, dense[i].dy);
      }
      for (final m in path.computeMetrics()) {
        total += m.length;
      }
      paths.add(path);
      metrics.addAll(path.computeMetrics());
    }

    final dir = Directory('build/draw_frames')..createSync(recursive: true);
    final marks = <double>[0.30, 0.60, 0.85, 1.0];
    for (var i = 0; i < marks.length; i++) {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      const size = Size(1000, 1000);
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0E1014));
      DrawPenPainter(paths: paths, metrics: metrics, total: total, progress: marks[i])
          .paint(canvas, size);
      final img = await rec.endRecording().toImage(1000, 1000);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('${dir.path}/cat_${(marks[i] * 100).round()}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }
    expect(File('${dir.path}/cat_100.png').existsSync(), isTrue);
  });
}

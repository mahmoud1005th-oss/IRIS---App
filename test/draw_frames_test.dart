import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iris_app/features/draw/draw_page.dart';

// رسمة القطة اللي الـ Worker رجّعها فعلاً، متخزنة هنا عشان الفريمات تطلع من
// نفس الكود اللي على الموبايل من غير ما التست يحتاج نت.
const String _sample = r'''{"strokes":[{"points":[[500,200],[530,201],[560,208],[585,223],[605,246],[620,275],[625,310],[620,345],[605,374],[585,397],[560,412],[530,419],[500,420],[470,419],[440,412],[415,397],[395,374],[380,345],[375,310],[380,275],[395,246],[415,223],[440,208],[470,201],[500,200]]},{"points":[[425,208],[415,160],[405,120],[418,125],[435,145],[455,185],[465,203],[425,208]]},{"points":[[575,208],[585,165],[595,125],[582,130],[565,150],[545,190],[535,205],[575,208]]},{"points":[[500,350],[545,355],[585,380],[615,420],[630,470],[635,530],[625,590],[600,645],[565,685],[520,710],[470,710],[425,695],[385,670],[355,630],[340,580],[335,525],[345,470],[365,420],[400,380],[445,355],[500,350]]},{"points":[[415,405],[450,455],[485,495],[525,525]]},{"points":[[585,550],[570,605],[555,660],[540,710]]},{"points":[[415,675],[410,725],[405,775],[400,825],[405,855]]},{"points":[[475,690],[475,745],[475,800],[470,845],[475,875]]},{"points":[[545,690],[555,745],[565,800],[570,845],[575,875]]},{"points":[[605,665],[615,715],[625,765],[630,815],[635,850]]},{"points":[[455,270],[465,270],[475,275],[475,285],[465,290],[455,290],[445,285],[445,275],[455,270]]},{"points":[[545,270],[555,270],[565,275],[565,285],[555,290],[545,290],[535,285],[535,275],[545,270]]},{"points":[[500,320],[505,330],[500,340],[495,340],[495,330],[500,320]]},{"points":[[490,360],[495,370],[500,375],[505,370],[510,360]]},{"points":[[445,320],[420,315],[395,310],[370,305]]},{"points":[[445,330],[420,335],[395,340],[370,345]]},{"points":[[445,340],[420,355],[395,370],[370,385]]},{"points":[[555,320],[580,315],[605,310],[630,305]]},{"points":[[555,330],[580,335],[605,340],[630,345]]},{"points":[[555,340],[580,355],[605,370],[630,385]]},{"points":[[620,600],[650,575],[680,550],[715,530],[750,520],[785,520],[820,535],[845,560],[860,600],[860,640],[845,675],[820,705],[785,720],[750,720],[715,705],[690,675]]}]}''';

void main() {
  test('renders the pen frames from the live sample drawing', () async {
    final raw = jsonDecode(_sample) as Map<String, dynamic>;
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
    final metrics = <PathMetric>[];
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
    final marks = <double>[0.15, 0.35, 0.55, 0.8, 1.0];
    for (var i = 0; i < marks.length; i++) {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      const size = Size(1000, 1000);
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0E1014));
      DrawPenPainter(paths: paths, metrics: metrics, total: total, progress: marks[i])
          .paint(canvas, size);
      final img = await rec.endRecording().toImage(1000, 1000);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('${dir.path}/frame_${i + 1}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }
    expect(File('${dir.path}/frame_5.png').existsSync(), isTrue);
  });
}

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

/// نتيجة اختبار مقطع واحد على الموديل.
class WakeClipResult {
  final String name;
  final double score;
  final double expected;
  final bool shouldFire;
  const WakeClipResult({
    required this.name,
    required this.score,
    required this.expected,
    required this.shouldFire,
  });

  bool passes(double threshold) =>
      shouldFire ? score >= threshold : score < threshold;
}

/// نتيجة عرض بسيطة لصفحة الاختبار.
class WakeTestResult {
  final double maxScore;
  final int windows;
  final String shapes;
  final String? error;
  const WakeTestResult({
    required this.maxScore,
    required this.windows,
    required this.shapes,
    this.error,
  });

  bool get detected => maxScore >= 0.5;
}

/// مسار openWakeWord: ميل (mel) ثم embedding ثم موديل الكلمة.
///
/// الأنابيب هنا مطابقة للي اتحسبت بيه أرقام الموديل المعلنة:
///   - مدخل الميل: عينات PCM16 خام كـ float32، طول متغير (2.5 ثانية على الأقل).
///   - تحويل الميل: x/10 + 2 (زي openWakeWord بالحرف).
///   - embedding: نافذة 76 فريم ميل، بخطوة 4 فريمات (64 ms).
///   - موديل الكلمة: آخر 16 embedding، مخرج sigmoid واحد.
class WakeDetector {
  static const String dir = 'assets/wake/';
  static const String testPackDir = 'assets/wake/testpack/';
  static const double defaultThreshold = 0.5;

  static const int melBins = 32;
  static const int melWindow = 76;
  static const int embWindow = 16;
  static const int embStep = 4;
  static const int minSamples = 40000; // 2.5 s

  /// الأرقام المعلنة للموديل على نفس المقاطع، للمقارنة في الصفحة.
  static const Map<String, double> expected = {
    'pos_hey_iris.wav': 0.9537,
    'pos_hey_iris_slow.wav': 0.9462,
    'pos_ok_iris.wav': 0.9544,
    'neg_hay_only.wav': 0.001,
    'neg_iris_only.wav': 0.0017,
    'neg_hey_google.wav': 0.0034,
    'neg_okay_only.wav': 0.0017,
    'neg_hello.wav': 0.0009,
  };

  Interpreter? _mel;
  Interpreter? _emb;
  Interpreter? _clf;
  String _shapes = '';

  String get shapes => _shapes;

  Future<void> load() async {
    if (_mel != null) return;
    _mel = await Interpreter.fromAsset('${dir}melspectrogram.tflite');
    _emb = await Interpreter.fromAsset('${dir}embedding_model.tflite');
    _clf = await Interpreter.fromAsset('${dir}iris.tflite');
    final sb = StringBuffer();
    void dump(String label, Interpreter m) {
      final ins = m.getInputTensors().map((t) => t.shape.toString()).join(' ');
      final outs = m.getOutputTensors().map((t) => t.shape.toString()).join(' ');
      sb.writeln('$label in=$ins out=$outs');
    }

    dump('mel', _mel!);
    dump('emb', _emb!);
    dump('clf', _clf!);
    _shapes = sb.toString();
  }

  void _feed(Interpreter it, Float32List data, List<int> shape) {
    final t = it.getInputTensors().first;
    final same = t.shape.length == shape.length &&
        List.generate(shape.length, (i) => t.shape[i] == shape[i])
            .every((ok) => ok);
    if (!same) {
      it.resizeInputTensor(0, shape);
      it.allocateTensors();
    }
    it.getInputTensors().first.setTo(data);
    it.invoke();
  }

  Float32List _out(Interpreter it) => it.getOutputTensors().first.asFloat32View();

  /// بيحسب أعلى score لمقطع PCM16 أحادي 16kHz.
  Future<double> scorePcm(Int16List pcm, {double? threshold}) async {
    await load();
    final samples = pcm.length < minSamples
        ? (Int16List(minSamples)..setRange(0, pcm.length, pcm))
        : pcm;
    final input = Float32List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      input[i] = samples[i].toDouble();
    }
    _feed(_mel!, input, [1, samples.length]);
    final melOut = _out(_mel!);
    final frames = melOut.length ~/ melBins;
    if (frames < melWindow) return 0;
    final mel = Float32List(frames * melBins);
    for (var i = 0; i < mel.length; i++) {
      mel[i] = melOut[i] / 10.0 + 2.0;
    }

    final embs = <Float32List>[];
    for (var start = 0; start + melWindow <= frames; start += embStep) {
      final win = Float32List(melWindow * melBins);
      win.setRange(0, win.length, mel, start * melBins);
      _feed(_emb!, win, [1, melWindow, melBins, 1]);
      final e = Float32List.fromList(_out(_emb!));
      if (e.length < 96) return 0;
      embs.add(e.sublist(0, math.min(96, e.length)));
    }
    if (embs.length < embWindow) return 0;

    var best = 0.0;
    for (var k = 0; k + embWindow <= embs.length; k++) {
      final win = Float32List(embWindow * 96);
      for (var r = 0; r < embWindow; r++) {
        win.setRange(r * 96, r * 96 + 96, embs[k + r]);
      }
      _feed(_clf!, win, [1, embWindow, 96]);
      final s = _out(_clf!).first;
      best = math.max(best, s);
    }
    return best;
  }

  /// بيقرا ملف wav من الذاكرة. بيرجع null لو الملف مش 16kHz أحادي 16-bit.
  Int16List? pcmFromWav(Uint8List bytes) {
    if (bytes.length < 44) return null;
    final bd = ByteData.sublistView(bytes);
    var pos = 12;
    int? rate;
    int? channels;
    int? bits;
    while (pos + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
      final size = bd.getUint32(pos + 4, Endian.little);
      final body = pos + 8;
      if (id == 'fmt ') {
        channels = bd.getUint16(body + 2, Endian.little);
        rate = bd.getUint32(body + 4, Endian.little);
        bits = bd.getUint16(body + 14, Endian.little);
      } else if (id == 'data') {
        if (rate != 16000 || channels != 1 || bits != 16) return null;
        final end = math.min(body + size, bytes.length);
        final n = (end - body) ~/ 2;
        final out = Int16List(n);
        for (var i = 0; i < n; i++) {
          out[i] = bd.getInt16(body + i * 2, Endian.little);
        }
        return out;
      }
      pos = body + size + (size.isOdd ? 1 : 0);
    }
    return null;
  }

  /// بيشغّل الحزمة المرفقة (8 مقاطع) ويقارنها بالأرقام المعلنة.
  Future<List<WakeClipResult>> runTestPack() async {
    await load();
    final out = <WakeClipResult>[];
    for (final entry in expected.entries) {
      final data = await rootBundle.load('$testPackDir${entry.key}');
      final pcm = pcmFromWav(data.buffer.asUint8List());
      final score = pcm == null ? -1.0 : await scorePcm(pcm);
      out.add(WakeClipResult(
        name: entry.key,
        score: score,
        expected: entry.value,
        shouldFire: entry.key.startsWith('pos_'),
      ));
    }
    return out;
  }
}

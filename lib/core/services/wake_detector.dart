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

  /// الموديل المتشحن (melspectrogram.tflite) مثبت على 40000 عينة = 2.5 ثانية،
  /// وده مقصود: الشكل الديناميكي الأصلي مش بيعدي AllocateTensors على أندرويد.
  static const int windowSamples = 40000;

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

  /// بيلف أي فشل باسم المرحلة، عشان الشاشة تقول فشل فين بالظبط.
  Future<T> _stage<T>(String name, Future<T> Function() body) async {
    try {
      return await body();
    } catch (e) {
      throw 'فشل في $name: $e';
    }
  }

  /// المسار اللي فتحنا بيه الموديلات: CPU بثرِيد واحد، ولا الاحتياطي.
  static String openPath = '';

  /// بيفتح موديل: الأول CPU بثرِيد واحد من غير NNAPI/GPU، ولو فشل يجرّب
  /// المسار التلقائي بدل ما يرمي على طول.
  Future<Interpreter> _open(String file) async {
    try {
      final opts = InterpreterOptions()..threads = 1;
      final it = await Interpreter.fromAsset('${dir}$file', options: opts);
      if (openPath.isEmpty) openPath = 'CPU · ثرِيد واحد · من غير NNAPI/GPU';
      return it;
    } catch (e) {
      if (openPath.isEmpty) openPath = 'احتياطي (تلقائي)';
      return Interpreter.fromAsset('${dir}$file');
    }
  }

  Future<void> load() async {
    if (_mel != null) return;
    _mel = await _stage('تحميل موديل الميل', () => _open('melspectrogram.tflite'));
    final melShape = _mel!.getInputTensors().first.shape;
    if (melShape.length != 2 || melShape[1] != windowSamples) {
      throw 'شكل مدخل الميل غلط: $melShape (المتوقع [1, $windowSamples])، '
          'يعني ملف melspectrogram.tflite اللي في التطبيق مش المعدّل';
    }
    _emb = await _stage(
        'تحميل موديل الـembedding', () => _open('embedding_model.tflite'));
    _clf = await _stage('تحميل موديل الكلمة', () => _open('iris.tflite'));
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
  /// الموديل بياخد 2.5 ثانية بالظبط، فالمقطع الأطول بيتقسم نوافذ والنتيجة أعلى واحدة.
  Future<double> scorePcm(Int16List pcm) async {
    await load();
    if (pcm.length <= windowSamples) {
      final buf = Int16List(windowSamples);
      buf.setRange(0, pcm.length, pcm);
      return _scoreWindow(buf);
    }
    const hop = 8000;
    var best = 0.0;
    var runs = 0;
    for (var start = 0;
        start + windowSamples <= pcm.length && runs < 40;
        start += hop, runs++) {
      final s = await _scoreWindow(
          Int16List.sublistView(pcm, start, start + windowSamples));
      if (s > best) best = s;
    }
    final tail =
        await _scoreWindow(Int16List.sublistView(pcm, pcm.length - windowSamples));
    return math.max(best, tail);
  }

  Future<double> _scoreWindow(Int16List win) async {
    final input = Float32List(windowSamples);
    for (var i = 0; i < windowSamples; i++) {
      input[i] = win[i].toDouble();
    }
    try {
      _feed(_mel!, input, [1, windowSamples]);
    } catch (e) {
      throw 'فشل في تشغيل الميل (شكل المدخل ${_mel!.getInputTensors().first.shape}): $e';
    }
    final melOut = _out(_mel!);
    final frames = melOut.length ~/ melBins;
    if (frames < melWindow) return 0;
    final mel = Float32List(frames * melBins);
    for (var i = 0; i < mel.length; i++) {
      mel[i] = melOut[i] / 10.0 + 2.0;
    }

    final embs = <Float32List>[];
    for (var start = 0; start + melWindow <= frames; start += embStep) {
      final mwin = Float32List(melWindow * melBins);
      mwin.setRange(0, mwin.length, mel, start * melBins);
      try {
        _feed(_emb!, mwin, [1, melWindow, melBins, 1]);
      } catch (e) {
        throw 'فشل في تشغيل الـembedding: $e';
      }
      final e = Float32List.fromList(_out(_emb!));
      if (e.length < 96) return 0;
      embs.add(e.sublist(0, 96));
    }
    if (embs.length < embWindow) return 0;

    var best = 0.0;
    for (var k = 0; k + embWindow <= embs.length; k++) {
      final cwin = Float32List(embWindow * 96);
      for (var r = 0; r < embWindow; r++) {
        cwin.setRange(r * 96, r * 96 + 96, embs[k + r]);
      }
      try {
        _feed(_clf!, cwin, [1, embWindow, 96]);
      } catch (e) {
        throw 'فشل في تشغيل موديل الكلمة: $e';
      }
      final s = _out(_clf!).first;
      if (s > best) best = s;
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
      final Uint8List data;
      try {
        data = (await rootBundle.load('$testPackDir${entry.key}'))
            .buffer
            .asUint8List();
      } catch (e) {
        throw 'فشل في قراءة ملفات الاختبار (${entry.key}): $e';
      }
      final pcm = pcmFromWav(data);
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

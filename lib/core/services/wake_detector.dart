import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';

/// نتيجة اختبار موديل كلمة التنبيه على تسجيل.
class WakeTestResult {
  final double maxScore;
  final int windows;
  final String? error;
  final String shapes;
  const WakeTestResult({
    required this.maxScore,
    required this.windows,
    required this.shapes,
    this.error,
  });

  bool get detected => maxScore >= 0.5;
}

/// مسار openWakeWord: ميل → embedding → موديل الكلمة.
/// الغرض منه دلوقتي إننا نتأكد إن الأنابيب شغالة قبل ما الموديل بتاع «هاي آيريس» يوصل:
/// بنشيل موديل الكلمة من assets/wake/iris.tflite لو موجود، وإلا hey_jarvis للتجربة.
class WakeDetector {
  static const String dir = 'assets/wake/';
  static const int frameSamples = 1280; // 80ms @ 16kHz
  static const int melBins = 32;
  static const int melWindow = 76;
  static const int embWindow = 16;

  Interpreter? _mel;
  Interpreter? _emb;
  Interpreter? _clf;
  String _shapes = '';

  String get shapes => _shapes;

  Future<void> load() async {
    _mel = await Interpreter.fromAsset('${dir}melspectrogram.tflite');
    _emb = await Interpreter.fromAsset('${dir}embedding_model.tflite');
    String clfPath = '${dir}iris.tflite';
    try {
      _clf = await Interpreter.fromAsset(clfPath);
    } catch (_) {
      clfPath = '${dir}hey_jarvis_v0.1.tflite';
      _clf = await Interpreter.fromAsset(clfPath);
    }
    final sb = StringBuffer();
    void dump(String label, Interpreter m) {
      final ins = m.getInputTensors().map((t) => t.shape.toString()).join(' ');
      final outs = m.getOutputTensors().map((t) => t.shape.toString()).join(' ');
      sb.writeln('$label: in $ins | out $outs');
    }

    dump('mel', _mel!);
    dump('emb', _emb!);
    dump('clf', _clf!);
    sb.writeln('keyword model: $clfPath');
    _shapes = sb.toString();
  }

  Future<WakeTestResult> scoreWav(Uint8List wav) async {
    try {
      if (_mel == null) await load();
      final pcm = _pcm16FromWav(wav);
      if (pcm == null) {
        return WakeTestResult(
            maxScore: 0, windows: 0, shapes: _shapes, error: 'WAV مش 16kHz mono');
      }
      final melFrames = <List<double>>[];
      for (var i = 0; i + frameSamples <= pcm.length; i += frameSamples) {
        final frame = Int16List(frameSamples);
        for (var j = 0; j < frameSamples; j++) {
          frame[j] = pcm[i + j];
        }
        final out = List.generate(1, (_) => List.generate(1,
            (_) => List.generate(5, (_) => List.filled(melBins, 0.0))));
        _mel!.run([frame], out);
        for (var f = 0; f < 5; f++) {
          melFrames.add(List<double>.from(out[0][0][f]));
        }
      }
      if (melFrames.length < melWindow) {
        return WakeTestResult(
            maxScore: 0,
            windows: 0,
            shapes: _shapes,
            error: 'التسجيل قصير: ${melFrames.length} فريم، محتاج ${melWindow}+');
      }
      final embs = <List<double>>[];
      for (var i = 0; i + melWindow <= melFrames.length; i++) {
        final win = List.generate(
            1,
            (_) => List.generate(
                melWindow, (r) => List<double>.from(melFrames[i + r])));
        final out = List.generate(1, (_) => List.generate(1, (_) => List.filled(96, 0.0)));
        _emb!.run(win, out);
        embs.add(List<double>.from(out[0][0]));
      }
      if (embs.length < embWindow) {
        return WakeTestResult(
            maxScore: 0, windows: 0, shapes: _shapes, error: 'مفيش فريمات كفاية');
      }
      var maxScore = 0.0;
      var windows = 0;
      for (var i = 0; i + embWindow <= embs.length; i++) {
        final win = List.generate(
            1,
            (_) => List.generate(
                embWindow, (r) => List<double>.from(embs[i + r])));
        final out = List.generate(1, (_) => List.filled(1, 0.0));
        _clf!.run(win, out);
        final s = out[0][0];
        maxScore = math.max(maxScore, s);
        windows++;
      }
      return WakeTestResult(maxScore: maxScore, windows: windows, shapes: _shapes);
    } catch (e) {
      return WakeTestResult(maxScore: 0, windows: 0, shapes: _shapes, error: '$e');
    }
  }

  /// بيقرا chunk البيانات من WAV ويرجع PCM16 mono لو 16kHz.
  Int16List? _pcm16FromWav(Uint8List b) {
    if (b.length < 44) return null;
    final bd = ByteData.sublistView(b);
    var pos = 12;
    int? rate;
    int? channels;
    int? bits;
    while (pos + 8 <= b.length) {
      final id = String.fromCharCodes(b.sublist(pos, pos + 4));
      final size = bd.getUint32(pos + 4, Endian.little);
      final body = pos + 8;
      if (id == 'fmt ') {
        rate = bd.getUint32(body + 4, Endian.little);
        channels = bd.getUint16(body + 2, Endian.little);
        bits = bd.getUint16(body + 14, Endian.little);
      } else if (id == 'data') {
        if (rate != 16000 || channels != 1 || bits != 16) return null;
        final end = math.min(body + size, b.length);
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
}

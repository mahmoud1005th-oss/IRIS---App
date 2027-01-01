import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:record/record.dart';

import 'wake_detector.dart';
import 'wake_word.dart';

/// أرقام الكشف الحيّة، بتتعرض في صفحة كلمة التنبيه.
class WakeEngineStats {
  final int cycles;
  final int gateOpens;
  final int runs;
  final int hits;
  final double avgMs;
  final double dutyPct;
  final int chunks;
  final int lastChunkAgeSec;
  final int recRestarts;

  const WakeEngineStats({
    required this.cycles,
    required this.gateOpens,
    required this.runs,
    required this.hits,
    required this.avgMs,
    required this.dutyPct,
    required this.chunks,
    required this.lastChunkAgeSec,
    required this.recRestarts,
  });

  static const empty = WakeEngineStats(
    cycles: 0,
    gateOpens: 0,
    runs: 0,
    hits: 0,
    avgMs: 0,
    dutyPct: 0,
    chunks: 0,
    lastChunkAgeSec: -1,
    recRestarts: 0,
  );

  String get line {
    final g = cycles == 0 ? 0.0 : 100.0 * gateOpens / cycles;
    return 'فحوصات البوابة: $cycles، فتحت $gateOpens (${g.toStringAsFixed(1)}%)\n'
        'مرات تشغيل الموديل: $runs، متوسط ${avgMs.toStringAsFixed(0)} ms\n'
        'حمل المعالج: ${dutyPct.toStringAsFixed(2)}% من نواة واحدة\n'
        'كلمات اتلقطت: $hits\n'
        'باكيتات الصوت: $chunks، آخر باكت قبل ${lastChunkAgeSec < 0 ? "-" : lastChunkAgeSec.toString() + "s"}\n'
        'اعادات تشغيل المسجل: $recRestarts';
  }
}

/// محرك openWakeWord: بيسمع من المايك، وبوابة طاقة رخيصة بتمنع الموديل
/// من إنه يشتغل على الصمت، والموديل بيشتغل بس لما يكون فيه كلام.
class OpenWakeWordEngine implements WakeEngine {
  static const int sampleRate = 16000;
  static const int ringLen = 40000; // 2.5 ثانية
  static const int evalHop = 1600; // 100 ms
  static const int minGapMs = 350;
  static const int hangoverMs = 600;
  static const double floorMin = 200;

  final WakeDetector _det = WakeDetector();
  final Int16List _ring = Int16List(ringLen);
  final Int16List _chunk = Int16List(evalHop);

  int _w = 0;
  int _filled = 0;
  int _chunkFill = 0;
  int _samples = 0;
  int _lastRunSample = -1 << 30;
  int _hangUntilSample = -1;
  double _floor = floorMin;
  bool _busy = false;

  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _sub;
  void Function(int)? _onDetect;

  double threshold = WakeDetector.defaultThreshold;
  bool _selfOk = false;
  String _selfReport = '';
  String? lastError;

  int _cycles = 0;
  int _chunks = 0;
  int _lastChunkMs = 0;
  int _recRestarts = 0;
  bool _wantListening = false;
  int _gateOpens = 0;
  int _runs = 0;
  int _hits = 0;
  int _detMicros = 0;
  int _listenStartMs = 0;

  @override
  String get name => 'openWakeWord - هاي آيريس';

  @override
  bool get ready => _selfOk;

  String get selfReport => _selfReport;

  /// الفحص الذاتي: بيشغّل الحزمة الثمانية على نفس المسار اللي هيشتغل بيه
  /// الكشف. لو أي مقطع طلع غلط، المحرك بيفضل مقفول.
  Future<bool> selfCheck({double? thr}) async {
    final t = thr ?? threshold;
    try {
      final rows = await _det.runTestPack();
      final b = StringBuffer();
      var bad = 0;
      for (final r in rows) {
        final ok = r.passes(t);
        if (!ok) bad++;
        b.writeln('${ok ? "✓" : "✗"} ${r.name}  '
            '${r.score.toStringAsFixed(3)}');
      }
      _selfOk = bad == 0;
      _selfReport = b.toString();
      return _selfOk;
    } catch (e) {
      _selfOk = false;
      _selfReport = 'الفحص فشل: $e';
      lastError = '$e';
      return false;
    }
  }

  WakeEngineStats get stats {
    final elapsedMs = _listenStartMs == 0
        ? 0
        : DateTime.now().millisecondsSinceEpoch - _listenStartMs;
    final duty =
        elapsedMs <= 0 ? 0.0 : 100.0 * (_detMicros / 1000.0) / elapsedMs;
    return WakeEngineStats(
      cycles: _cycles,
      gateOpens: _gateOpens,
      runs: _runs,
      hits: _hits,
      avgMs: _runs == 0 ? 0 : (_detMicros / 1000.0) / _runs,
      dutyPct: duty,
      chunks: _chunks,
      lastChunkAgeSec: _lastChunkMs == 0
          ? -1
          : (DateTime.now().millisecondsSinceEpoch - _lastChunkMs) ~/ 1000,
      recRestarts: _recRestarts,
    );
  }

  @override
  Future<void> start(void Function(int keywordIndex) onDetect) async {
    if (!_selfOk) {
      throw WakeError('الفحص الذاتي ما نجحش، والكشف مش هيتشغّل.');
    }
    _onDetect = onDetect;
    final rec = AudioRecorder();
    if (!await rec.hasPermission()) {
      throw WakeError('التطبيق محتاج إذن المايك عشان يسمع الكلمة.');
    }
    final stream = await rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: sampleRate,
      numChannels: 1,
      autoGain: false,
      echoCancel: false,
      noiseSuppress: false,
    ));
    _rec = rec;
    _wantListening = true;
    _listenStartMs = DateTime.now().millisecondsSinceEpoch;
    _sub = stream.listen(
      _onPcm,
      onError: (Object e) {
        lastError = '$e';
        _restartRecorder();
      },
      onDone: _restartRecorder,
      cancelOnError: false,
    );
  }

  /// لو النظام قطع التسجيل (مكالمة، تطبيق تاني خد المايك، او قفل الشاشة)
  /// بنعيد تشغيله بدل ما الكشف يموت في الهدوء.
  Future<void> _restartRecorder() async {
    if (!_wantListening || _recRestarts > 20) return;
    _recRestarts++;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!_wantListening) return;
    try {
      await _sub?.cancel();
      _sub = null;
      await _rec?.stop();
    } catch (_) {}
    try {
      _rec?.dispose();
    } catch (_) {}
    final rec = AudioRecorder();
    try {
      if (!await rec.hasPermission()) return;
      final stream = await rec.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
      ));
      _rec = rec;
      _sub = stream.listen(
        _onPcm,
        onError: (Object e) {
          lastError = '$e';
          _restartRecorder();
        },
        onDone: _restartRecorder,
        cancelOnError: false,
      );
    } catch (e) {
      lastError = '$e';
    }
  }

  @override
  Future<void> stop() async {
    _wantListening = false;
    await _sub?.cancel();
    _sub = null;
    try {
      await _rec?.stop();
    } catch (_) {}
    try {
      _rec?.dispose();
    } catch (_) {}
    _rec = null;
    _listenStartMs = 0;
  }

  void _onPcm(Uint8List bytes) {
    _chunks++;
    _lastChunkMs = DateTime.now().millisecondsSinceEpoch;
    final n = bytes.length ~/ 2;
    if (n == 0) return;
    // تحويل دفعة واحدة بدل قراءة عيّنة عيّنة: نفس النتيجة ووقت CPU أقل.
    final Int16List src;
    if (bytes.offsetInBytes.isEven) {
      src = Int16List.view(bytes.buffer, bytes.offsetInBytes, n);
    } else {
      final bd = ByteData.sublistView(bytes);
      final tmp = Int16List(n);
      for (var k = 0; k < n; k++) {
        tmp[k] = bd.getInt16(k * 2, Endian.little);
      }
      src = tmp;
    }
    var i = 0;
    while (i < n) {
      final take = math.min(evalHop - _chunkFill, n - i);
      _chunk.setRange(_chunkFill, _chunkFill + take, src, i);
      var w = _w;
      for (var k = 0; k < take; k++) {
        _ring[w] = src[i + k];
        w = w + 1 == ringLen ? 0 : w + 1;
      }
      _w = w;
      _filled = math.min(ringLen, _filled + take);
      _samples += take;
      _chunkFill += take;
      i += take;
      if (_chunkFill == evalHop) {
        _chunkFill = 0;
        _evaluate();
      }
    }
  }

  void _evaluate() {
    _cycles++;
    var sum = 0.0;
    for (var i = 0; i < evalHop; i++) {
      final v = _chunk[i].toDouble();
      sum += v * v;
    }
    final rms = math.sqrt(sum / evalHop);
    if (rms < _floor * 1.5) _floor = 0.98 * _floor + 0.02 * rms;
    final open = rms > math.max(3 * _floor, floorMin);
    if (open) {
      _gateOpens++;
      final until = _samples + hangoverMs * sampleRate ~/ 1000;
      if (until > _hangUntilSample) _hangUntilSample = until;
    }
    final inHang = _samples <= _hangUntilSample;
    if (!open && !inHang) return;
    if (_busy) return;
    if (_samples - _lastRunSample < minGapMs * sampleRate ~/ 1000) return;
    _lastRunSample = _samples;
    _busy = true;
    _runDetector();
  }

  Future<void> _runDetector() async {
    final sw = Stopwatch()..start();
    try {
      final buf = Int16List(_filled);
      final start = _filled == ringLen ? _w : 0;
      for (var i = 0; i < _filled; i++) {
        buf[i] = _ring[(start + i) % ringLen];
      }
      final score = await _det.scorePcm(buf);
      _runs++;
      if (score >= threshold) {
        _hits++;
        _onDetect?.call(0);
      }
    } catch (e) {
      lastError = '$e';
    } finally {
      sw.stop();
      _detMicros += sw.elapsedMicroseconds;
      _busy = false;
    }
  }
}

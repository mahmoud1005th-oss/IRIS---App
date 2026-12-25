import 'dart:typed_data';

import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';

/// بيشغّل الصوت اللي جاي من جوجل كستريم واحد متصل.
///
/// أهم حاجتين هنا:
/// ١) بنستنى شوية صوت يتراكم (٢٠٠ مللي) قبل ما نبدأ التشغيل، عشان أول جملة
///    متتقطعش والسماعة متفضلش تفتح وتقفل.
/// ٢) الـ setup بيحصل مرة واحدة بس، والـ callback بيغذّي من طابور من غير
///    ما نعيد start كل ما الطابور يفضى (إعادة التشغيل هي سبب النقر والتقطيع).
class PcmPlayer {
  static const int sampleRate = 24000;

  /// ٢٠٠ مللي تقريبًا قبل ما نبدأ.
  static const int _prebufferSamples = 4800;

  final _queue = <List<int>>[];
  int _queued = 0;
  bool _ready = false;
  bool _playing = false;
  bool _closed = false;
  Future<void>? _setup;

  /// المايك لازم يفضل مقفول طول ما في صوت لسه بيطلع.
  bool get busy => _playing || _queued > 0;

  Future<void> _ensure() {
    if (_ready || _closed) return Future<void>.value();
    return _setup ??= _doSetup();
  }

  Future<void> _doSetup() async {
    await FlutterPcmSound.setup(sampleRate: sampleRate, channelCount: 1);
    // ٢٥٠ مللي متزن في المخزن قبل ما يطلب تزويد تاني.
    FlutterPcmSound.setFeedThreshold(sampleRate ~/ 4);
    FlutterPcmSound.setFeedCallback((remaining) {
      if (_queue.isEmpty) {
        if (remaining == 0) _playing = false;
        return;
      }
      final next = _queue.removeAt(0);
      _queued -= next.length;
      FlutterPcmSound.feed(PcmArrayInt16.fromList(next));
    });
    _ready = true;
  }

  Future<void> add(Uint8List pcm) async {
    if (_closed) return;
    await _ensure();
    if (_closed) return;
    final samples = _toSamples(pcm);
    _queue.add(samples);
    _queued += samples.length;
    if (!_playing && _queued >= _prebufferSamples) {
      _playing = true;
      FlutterPcmSound.start();
    }
  }

  /// تحويل سريع من PCM16 little-endian لعيّنات، من غير لفة على كل بايت —
  /// اللفة دي كانت بتاكل وقت على خيط الـ WebSocket وبتسبب تقطيع.
  static List<int> _toSamples(Uint8List bytes) {
    final n = bytes.lengthInBytes ~/ 2;
    if (n == 0) return const <int>[];
    if (bytes.offsetInBytes.isEven) {
      // Int16List على ARM بترتيب little-endian، وده نفس ترتيب جوجل.
      return bytes.buffer.asInt16List(bytes.offsetInBytes, n);
    }
    final d = ByteData.sublistView(bytes);
    final out = List<int>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      out[i] = d.getInt16(i * 2, Endian.little);
    }
    return out;
  }

  Future<void> clear() async {
    _queue.clear();
    _queued = 0;
    _playing = false;
  }

  Future<void> dispose() async {
    _closed = true;
    _queue.clear();
    _queued = 0;
    _playing = false;
    try {
      await FlutterPcmSound.release();
    } catch (_) {}
  }
}

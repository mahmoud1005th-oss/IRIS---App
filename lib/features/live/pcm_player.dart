import 'dart:typed_data';

import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';

/// بيشغّل الصوت اللي جاي من جوجل كستريم واحد متصل.
///
/// قبل كده كنا بنكتب كل قطعة صوت في ملف WAV لوحدها ونشغّلها بمشغّل جديد،
/// فكان بيحصل فجوة صغيرة بين كل قطعة والتانية — 31 قطعة في الرد الواحد يعني
/// 31 فجوة، وده اللي كان بيخلي الصوت يطلع متقطع زي خط نت وحش.
/// دلوقتي بنغذّي عيّنات PCM مباشرة في مخزن صوت واحد متصل.
class PcmPlayer {
  static const int sampleRate = 24000;
  final _queue = <List<int>>[];
  bool _ready = false;
  bool _playing = false;
  bool _closed = false;

  /// المايك لازم يفضل مقفول طول ما في صوت لسه بيطلع، مش بس لما السيرفر يقول
  /// إن الدور خلص. غير كده السماعة بترجع لسمع نفسها والجلسة بتتلغبط.
  bool get busy => _playing;

  Future<void> _ensure() async {
    if (_ready || _closed) return;
    await FlutterPcmSound.setup(sampleRate: sampleRate, channelCount: 1);
    FlutterPcmSound.setFeedThreshold(sampleRate ~/ 2);
    FlutterPcmSound.setFeedCallback((remaining) {
      final next = _queue.isEmpty ? null : _queue.removeAt(0);
      if (next != null) {
        FlutterPcmSound.feed(PcmArrayInt16.fromList(next));
      } else if (remaining == 0) {
        _playing = false;
      }
    });
    _ready = true;
  }

  Future<void> add(Uint8List pcm) async {
    if (_closed) return;
    await _ensure();
    _queue.add(_toSamples(pcm));
    if (!_playing) {
      _playing = true;
      // start() بينادي الـ callback اللي بيسحب من الطابور ويغذّي الصوت،
      // فالصوت بيمشي كستريم واحد متصل من غير أي إعادة تشغيل.
      FlutterPcmSound.start();
    }
  }

  static List<int> _toSamples(Uint8List bytes) {
    final d = ByteData.sublistView(bytes);
    final n = bytes.lengthInBytes ~/ 2;
    final out = List<int>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      out[i] = d.getInt16(i * 2, Endian.little);
    }
    return out;
  }

  Future<void> clear() async {
    _queue.clear();
    _playing = false;
  }

  Future<void> dispose() async {
    _closed = true;
    _queue.clear();
    _playing = false;
    try {
      await FlutterPcmSound.release();
    } catch (_) {}
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

/// بيشغّل PCM16 اللي جاي من جوجل على دفعات.
/// جوجل بتبعت الصوت خام (24000 هرتز، قناة واحدة)، فبنلفّه WAV صغير ونشغّله
/// بالترتيب. مش مثالي زي التشغيل المتصل، بس بيستخدم مكتبة موجودة في التطبيق
/// أصلاً ومن غير ما نزوّد اعتماديات جديدة.
class PcmPlayer {
  static const int sampleRate = 24000;
  final _player = AudioPlayer();
  final _queue = <Uint8List>[];
  bool _busy = false;
  int _seq = 0;
  bool _closed = false;

  Future<void> add(Uint8List pcm) async {
    if (_closed) return;
    _queue.add(pcm);
    if (!_busy) await _drain();
  }

  Future<void> _drain() async {
    _busy = true;
    while (_queue.isNotEmpty && !_closed) {
      final chunk = _queue.removeAt(0);
      try {
        final f = await _writeWav(chunk);
        await _player.play(DeviceFileSource(f.path));
        await _player.onPlayerComplete.first.timeout(
          const Duration(seconds: 20),
          onTimeout: () {},
        );
      } catch (_) {
        // chunk واحد بايظ مينفعش يوقف الجلسة
      }
    }
    _busy = false;
  }

  Future<File> _writeWav(Uint8List pcm) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/iris_live_${_seq++}.wav');
    final header = _wavHeader(pcm.lengthInBytes);
    await f.writeAsBytes([...header, ...pcm], flush: true);
    return f;
  }

  static Uint8List _wavHeader(int dataLen) {
    final b = ByteData(44);
    void s(int o, String v) {
      for (var i = 0; i < v.length; i++) {
        b.setUint8(o + i, v.codeUnitAt(i));
      }
    }

    s(0, 'RIFF');
    b.setUint32(4, 36 + dataLen, Endian.little);
    s(8, 'WAVE');
    s(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little); // PCM
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, sampleRate, Endian.little);
    b.setUint32(28, sampleRate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    s(36, 'data');
    b.setUint32(40, dataLen, Endian.little);
    return b.buffer.asUint8List();
  }

  Future<void> clear() async {
    _queue.clear();
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    _closed = true;
    _queue.clear();
    try {
      await _player.dispose();
    } catch (_) {}
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WakeError implements Exception {
  final String message;
  WakeError(this.message);
  @override
  String toString() => message;
}

/// أرقام القياس اللي بتيجي من الجزء الأندرويدي.
class WakeStats {
  final bool running;
  final int batteryPct;
  final int chargeUah;
  final int rssMb;
  final int starts;
  final int lastBeatMs;

  const WakeStats({
    required this.running,
    required this.batteryPct,
    required this.chargeUah,
    required this.rssMb,
    required this.starts,
    required this.lastBeatMs,
  });

  static const empty = WakeStats(
    running: false,
    batteryPct: -1,
    chargeUah: -1,
    rssMb: -1,
    starts: 0,
    lastBeatMs: 0,
  );
}

/// أي محرك كشف بيمشي بالواجهة دي. النهارده مفيش محرك متثبت،
/// وبكره openWakeWord، ولو احتاجنا Porcupine بيتحط هنا من غير ما نلمس الباقي.
abstract class WakeEngine {
  String get name;
  bool get ready;
  Future<void> start(void Function(int keywordIndex) onDetect);
  Future<void> stop();
}

class NoEngine implements WakeEngine {
  @override
  String get name => 'مفيش محرك متثبت';
  @override
  bool get ready => false;
  @override
  Future<void> start(void Function(int keywordIndex) onDetect) async {
    throw WakeError('محرك كلمة التنبيه لسه مش متثبت في البناء ده.');
  }

  @override
  Future<void> stop() async {}
}

/// كلمة التنبيه: الخدمة بتخلّي العملية عايشة، والمحرك بيكشف،
/// والكولداون بيمنع الكلمة الواحدة من إنها تفتح الشاشة مرتين.
class WakeWord {
  static const MethodChannel _ch = MethodChannel('iris/wake');

  static WakeEngine engine = NoEngine();
  static void Function(int keywordIndex)? onWake;

  static DateTime? _lastHit;
  static int hits = 0;
  static String? lastError;
  static bool _listening = false;

  static bool get listening => _listening;
  static bool get configured => engine.ready;

  static Future<bool> isAssistant() async {
    try {
      return await _ch.invokeMethod<bool>('assistantRole') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestAssistant() async {
    try {
      return await _ch.invokeMethod<bool>('requestAssistant') ?? false;
    } catch (e) {
      lastError = '$e';
      return false;
    }
  }

  /// بتجيب التطبيق قدام الشاشة لما الكلمة تتلقط من الخلفية.
  static Future<void> bringToFront() async {
    try {
      await _ch.invokeMethod('bringToFront');
    } catch (_) {}
  }

  static Future<void> batteryExemption() async {
    try {
      await _ch.invokeMethod('batteryExemption');
    } catch (_) {}
  }

  static Future<void> openAssistantSettings() async {
    try {
      await _ch.invokeMethod('assistantSettings');
    } catch (_) {}
  }

  /// نسخة أندرويد واسم الموبايل، عشان نعرف من غير ما نسأله.
  static Future<String> deviceInfo() async {
    try {
      return await _ch.invokeMethod<String>('deviceInfo') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<WakeStats> stats() async {
    try {
      final raw = await _ch.invokeMethod<String>('stats');
      if (raw == null) return WakeStats.empty;
      final parts = raw.split(';');
      int n(int i) => i < parts.length ? (int.tryParse(parts[i]) ?? -1) : -1;
      return WakeStats(
        running: n(0) == 1,
        batteryPct: n(1),
        chargeUah: n(2),
        rssMb: n(3),
        starts: n(4) < 0 ? 0 : n(4),
        lastBeatMs: n(5) < 0 ? 0 : n(5),
      );
    } catch (_) {
      return WakeStats.empty;
    }
  }

  static Future<void> start() async {
    if (!engine.ready) {
      throw WakeError('محرك كلمة التنبيه مش جاهز في البناء ده.');
    }
    await _ch.invokeMethod('start');
    await engine.start(_detected);
    _listening = true;
  }

  static Future<void> stop() async {
    try {
      await engine.stop();
    } catch (_) {}
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
    _listening = false;
  }

  static void _detected(int index) {
    final now = DateTime.now();
    if (_lastHit != null && now.difference(_lastHit!).inMilliseconds < 2000) {
      return; // كولداون ثانيتين
    }
    _lastHit = now;
    hits++;
    SharedPreferences.getInstance().then((sp) {
      sp.setInt('iris_wake_hits', (sp.getInt('iris_wake_hits') ?? 0) + 1);
      sp.setInt('iris_wake_last_hit', now.millisecondsSinceEpoch);
    });
    onWake?.call(index);
  }
}

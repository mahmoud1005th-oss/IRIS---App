import 'dart:math' as math;

// حالة فم آيرس: مستوى الصوت اللحظي (0 إلى 1) من مصدرين:
// 1) الصوت العصبي: مغلف الصوت (RMS كل 40 مللي ثانية) محسوب من ملف wav ومتزامن مع مكان التشغيل.
// 2) صوت الموبايل: نبضة مع كل كلمة (progress handler)، ولو مفيش نبضات حركة تقريبية.
class IrisMouth {
  static List<double> _env = const [];
  static bool _envOn = false; // الصوت العصبي شغال
  static int _baseMs = 0, _baseTs = 0;
  static bool _device = false;
  static int _lastPulse = 0;
  static bool _anyPulse = false;

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  static void begin(List<double> env) {
    _env = env;
    _envOn = true;
    _baseMs = 0;
    _baseTs = _now();
    _device = false;
  }

  static void setPos(int ms) {
    _baseMs = ms;
    _baseTs = _now();
  }

  static void startDevice() {
    _device = true;
    _anyPulse = false;
    _lastPulse = 0;
    _envOn = false;
  }

  static void pulse() {
    _anyPulse = true;
    _lastPulse = _now();
  }

  static void stop() {
    _envOn = false;
    _device = false;
    _env = const [];
  }

  static bool get active => _envOn || _device;

  static double _sim(int now) {
    final t = now / 1000.0;
    return (0.55 + 0.45 * math.sin(t * 13)).abs() * (0.6 + 0.4 * math.sin(t * 4.1).abs());
  }

  static double level() {
    final now = _now();
    if (_envOn) {
      if (_env.isEmpty) return _sim(now) * 0.8; // مفيش مغلف: حركة تقريبية
      final i = ((_baseMs + now - _baseTs) / 40).floor();
      if (i < 0 || i >= _env.length) return 0;
      return _env[i];
    }
    if (_device) {
      if (!_anyPulse) return _sim(now) * 0.5;
      final age = now - _lastPulse;
      return age < 320 ? 0.9 * (1 - age / 320) : 0;
    }
    return 0;
  }
}

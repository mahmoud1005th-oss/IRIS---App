import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/wake_detector.dart';
import '../../core/services/wake_listener.dart';
import '../../core/services/wake_word.dart';

const Color _accent = Color(0xFF9DB9CE);
const Color _bg = Color(0xFF0A0C0E);

/// شاشة كلمة التنبيه: حالة الدور والسماع، وزرار القياس اللي بيطلع رقم حقيقي
/// عن البطارية والرام بدل التخمين.
class WakePage extends StatefulWidget {
  const WakePage({super.key});

  @override
  State<WakePage> createState() => _WakePageState();
}

class _WakePageState extends State<WakePage> {
  WakeStats _stats = WakeStats.empty;
  bool _assistant = false;
  bool _busy = false;
  String? _note;
  String _device = '';
  Timer? _tick;

  // القياس
  bool _measuring = false;
  DateTime? _measureStart;
  WakeStats? _measureFrom;
  String? _report;
  int _hitsAtStart = 0;

  // اختبار موديل الكلمة
  bool _testing = false;
  WakeTestResult? _test;
  double _threshold = WakeDetector.defaultThreshold;
  final TextEditingController _thr = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refresh();
    _loadThreshold();
    _tick = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await WakeWord.stats();
    final a = await WakeWord.isAssistant();
    final dev = await WakeWord.deviceInfo();
    if (!mounted) return;
    setState(() {
      _stats = s;
      _assistant = a;
      _device = dev;
    });
    if (_measuring) await _maybeFinishMeasurement();
  }

  Future<void> _arm() async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final eng = WakeWord.engine;
      if (eng is OpenWakeWordEngine) {
        eng.threshold = _threshold;
        final ok = await eng.selfCheck(thr: _threshold);
        if (!ok) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _note = 'الفحص الذاتي ما نجحش، فالكشف قافل:\n${eng.selfReport}';
          });
          await _refresh();
          return;
        }
      }
      await WakeWord.start();
      _note = 'الفحص نجح والسماع شغال. جرّب تقول «هاي آيريس» بصوت عادي.';
    } catch (e) {
      _note = '$e';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _refresh();
  }

  Future<void> _disarm() async {
    setState(() => _busy = true);
    await WakeWord.stop();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = 'السماع وقف.';
    });
    await _refresh();
  }

  Future<void> _askRole() async {
    setState(() => _busy = true);
    final ok = await WakeWord.requestAssistant();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = ok
          ? 'IRIS بقى المساعد الافتراضي: الضغط الطويل على زرار الهوم بيفتحه.'
          : 'لسه مش المساعد الافتراضي. تقدر تظبطه من إعدادات المساعد.';
    });
    await _refresh();
  }

  Future<void> _startMeasurement() async {
    final s = await WakeWord.stats();
    final sp = await SharedPreferences.getInstance();
    setState(() {
      _measuring = true;
      _measureStart = DateTime.now();
      _measureFrom = s;
      _report = null;
      _hitsAtStart = sp.getInt('iris_wake_hits') ?? 0;
    });
    if (!WakeWord.listening) await _arm();
    _note = 'القياس بدأ. اقفل الشاشة وسيب الموبايل 30 دقيقة.';
  }

  Future<void> _maybeFinishMeasurement() async {
    final start = _measureStart;
    final from = _measureFrom;
    if (start == null || from == null) return;
    final mins = DateTime.now().difference(start).inMinutes;
    if (mins < 30) {
      if (mounted) setState(() {});
      return;
    }
    final end = await WakeWord.stats();
    final sp = await SharedPreferences.getInstance();
    final hits = (sp.getInt('iris_wake_hits') ?? 0) - _hitsAtStart;
    final levelDrop = from.batteryPct >= 0 && end.batteryPct >= 0
        ? from.batteryPct - end.batteryPct
        : -1;
    final uah = (from.chargeUah >= 0 && end.chargeUah >= 0)
        ? from.chargeUah - end.chargeUah
        : -1;
    final restarts = end.starts - from.starts;
    final killed = !end.running && _measuring;
    final b = StringBuffer()
      ..writeln('IRIS wake word: 30 minute measurement')
      ..writeln('started: ${start.toIso8601String()}')
      ..writeln('ended:   ${DateTime.now().toIso8601String()}')
      ..writeln('engine:  ${WakeWord.engine.name}')
      ..writeln('battery level: ${from.batteryPct}% -> ${end.batteryPct}%'
          '${levelDrop >= 0 ? ' (drop $levelDrop points)' : ''}')
      ..writeln('charge counter: $uah uAh used'
          '${uah > 0 ? ' (~${(uah / 1000).toStringAsFixed(1)} mAh)' : ''}')
      ..writeln('rss: ${from.rssMb} MB -> ${end.rssMb} MB')
      ..writeln('service restarts during the run: $restarts')
      ..writeln('service still running at the end: ${end.running}')
      ..writeln('listener died during the run: $killed')
      ..writeln('wake word hits during the run: $hits');
    final text = b.toString();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/iris_wake_measure.txt');
      await f.writeAsString(text);
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() {
      _measuring = false;
      _report = text;
      _note = 'خلص القياس. التقرير اتنسخ للحافظة واتحفظ في ملف.';
    });
  }

  Future<void> _loadThreshold() async {
    final sp = await SharedPreferences.getInstance();
    final v = sp.getDouble('iris_wake_threshold') ?? WakeDetector.defaultThreshold;
    if (!mounted) return;
    setState(() {
      _threshold = v;
      _thr.text = v.toString();
    });
  }

  Future<void> _saveThreshold(String raw) async {
    final v = double.tryParse(raw.trim());
    if (v == null || v <= 0 || v >= 1) return;
    final sp = await SharedPreferences.getInstance();
    await sp.setDouble('iris_wake_threshold', v);
    final eng = WakeWord.engine;
    if (eng is OpenWakeWordEngine) eng.threshold = v;
    if (!mounted) return;
    setState(() => _threshold = v);
  }

  String _fmt(double v) => v.toStringAsFixed(3);

  /// بيشغّل الحزمة المرفقة (8 مقاطع) ويقارنها بالأرقام المعلنة للموديل.
  Future<void> _runPack() async {
    setState(() {
      _testing = true;
      _test = null;
    });
    try {
      final det = WakeDetector();
      final rows = await det.runTestPack();
      final b = StringBuffer();
      var pass = 0;
      for (final r in rows) {
        final ok = r.passes(_threshold);
        if (ok) pass++;
        b.writeln('${ok ? "✓" : "✗"} ${r.name}  '
            'score ${_fmt(r.score)}  (المعلن ${_fmt(r.expected)})');
      }
      b.writeln('');
      b.writeln('$pass من ${rows.length} صح على حد $_threshold');
      b.writeln(det.shapes);
      if (!mounted) return;
      setState(() {
        _test = WakeTestResult(
          maxScore: rows.fold(0.0, (m, r) => r.score > m ? r.score : m),
          windows: rows.length,
          shapes: b.toString(),
        );
        _testing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _test = WakeTestResult(
            maxScore: 0, windows: 0, shapes: '', error: '$e');
        _testing = false;
      });
    }
  }

  /// بيشغّل تسجيل wav من الملفات على نفس مسار الموديل.
  Future<void> _testWav() async {
    setState(() {
      _testing = true;
      _test = null;
    });
    try {
      final pick = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['wav'],
      );
      final path = pick?.files.single.path;
      if (path == null) {
        setState(() => _testing = false);
        return;
      }
      final bytes = await File(path).readAsBytes();
      final det = WakeDetector();
      await det.load();
      final pcm = det.pcmFromWav(bytes);
      if (pcm == null) {
        if (!mounted) return;
        setState(() {
          _test = WakeTestResult(
              maxScore: 0,
              windows: 0,
              shapes: det.shapes,
              error: 'الملف مش wav أحادي 16kHz 16-bit');
          _testing = false;
        });
        return;
      }
      final score = await det.scorePcm(pcm);
      if (!mounted) return;
      setState(() {
        _test = WakeTestResult(
          maxScore: score,
          windows: 1,
          shapes: '${score >= _threshold ? "اتلقطت" : "متلقطتش"} '
              '(الحد $_threshold)\n${det.shapes}',
        );
        _testing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _test = WakeTestResult(
            maxScore: 0, windows: 0, shapes: '', error: '$e');
        _testing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mins = _measureStart == null
        ? 0
        : DateTime.now().difference(_measureStart!).inMinutes;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: _accent,
        title: const Text('كلمة التنبيه'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card(title: 'اختبار الموديل', rows: [
            'بيشغّل نفس المسار اللي بيشتغل في الجهاز: ميل ثم embedding ثم موديل الكلمة.',
            'الحزمة 8 مقاطع: 3 فيها الكلمة و5 قريبة منها. المتوقع: الثلاثة يعدّوا الحد والخمسة لأ.',
            'الحد الافتراضي 0.5، وتقدر تغيّره هنا من غير تحديث التطبيق.',
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _thr,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(color: Color(0xFFD6E2EA), fontSize: 14),
                decoration: const InputDecoration(
                  labelText: 'الحد (threshold)',
                  labelStyle: TextStyle(color: Color(0xFF7E8C99)),
                  isDense: true,
                ),
                onSubmitted: _saveThreshold,
                onChanged: (v) => _saveThreshold(v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _btn(_testing ? 'بشتغل...' : 'اختبر الحزمة',
                  _testing ? null : _runPack, filled: true),
            ),
          ]),
          const SizedBox(height: 8),
          _btn(_testing ? 'بشتغل...' : 'جرّب ملف صوت', _testing ? null : _testWav),
          if (_test != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF14181C),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                _test!.error != null
                    ? 'فشل: ${_test!.error}'
                    : _test!.shapes,
                style: const TextStyle(
                    color: Color(0xFFD6E2EA), fontSize: 12, height: 1.5),
              ),
            ),
          ],
          _card(
            title: 'الحالة',
            rows: [
              'المحرك: ${WakeWord.engine.name}',
              'فتح الموديل: ${WakeDetector.openPath.isEmpty ? '—' : WakeDetector.openPath}',
              if (WakeWord.engine is OpenWakeWordEngine)
                (WakeWord.engine as OpenWakeWordEngine).stats.line,
              'الجهاز: ${_device.isEmpty ? '—' : _device}',
              'المساعد الافتراضي: ${_assistant ? 'IRIS' : 'مش IRIS'}',
              'السماع: ${_stats.running ? 'شغال' : 'واقف'}',
              'البطارية: ${_stats.batteryPct >= 0 ? '${_stats.batteryPct}%' : '—'}',
              'الرام: ${_stats.rssMb >= 0 ? '${_stats.rssMb} MB' : '—'}',
              'مرات تشغيل الخدمة: ${_stats.starts}',
            ],
          ),
          if (!_assistant)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1B2830),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF2E9E8F)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('خلّي IRIS المساعد الافتراضي',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  const Text(
                      'ده اللي بيخليها تفتح بمجرد ما تقول "هي آيريس" من أي شاشة. '
                      'الخطوة دي اختيارية.',
                      style: TextStyle(
                          color: Color(0xFFB9C7D2), fontSize: 12.5, height: 1.5)),
                  const SizedBox(height: 10),
                  _btn('اختار IRIS مساعد افتراضي', _askRole, filled: true),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _btn('خلّي IRIS المساعد', _askRole, filled: true),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _btn('إعدادات المساعد',
                    () => WakeWord.openAssistantSettings()),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _btn('امنع النظام من قتل IRIS في الخلفية',
              () => WakeWord.batteryExemption()),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _btn('شغّل السماع', _arm, filled: true, busy: _busy),
              ),
              const SizedBox(width: 8),
              Expanded(child: _btn('أوقف', _disarm)),
            ],
          ),
          const SizedBox(height: 16),
          _card(
            title: 'قياس 30 دقيقة',
            rows: [
              if (!_measuring)
                'دوس ابدأ، بعدين اقفل الشاشة وسيب الموبايل 30 دقيقة. في الآخر '
                    'هتلاقي: نسبة البطارية، عدّاد الشحن، الرام، وعدد مرات ما النظام '
                    'قتل الخدمة.'
              else
                'شغال... $mins من 30 دقيقة.',
              if (_report != null) 'التقرير جاهز تحت.',
            ],
          ),
          const SizedBox(height: 8),
          _btn(_measuring ? 'القياس شغال' : 'ابدأ القياس',
              _measuring ? null : _startMeasurement,
              filled: true),
          if (_report != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF14181C),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                _report!,
                style: const TextStyle(
                    color: Color(0xFFD6E2EA), fontSize: 12, height: 1.5),
              ),
            ),
          ],
          if (_note != null) ...[
            const SizedBox(height: 12),
            Text(_note!,
                style: const TextStyle(color: _accent, fontSize: 13)),
          ],
          const SizedBox(height: 16),
          const Text(
            'لو «Hey Google» شغال في تطبيق جوجل، الاتنين هيردّوا على نفس الجملة. '
            'اقفله من إعدادات جوجل لو مش عايزه يرد كمان.',
            style: TextStyle(color: Color(0xFF8A99A5), fontSize: 12, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _card({required String title, required List<String> rows}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF14181C),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1F262C)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  color: _accent, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(r,
                  style: const TextStyle(
                      color: Color(0xFFD6E2EA), fontSize: 13, height: 1.5)),
            ),
        ],
      ),
    );
  }

  Widget _btn(String label, Future<void> Function()? onTap,
      {bool filled = false, bool busy = false}) {
    return SizedBox(
      height: 44,
      child: filled
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: const Color(0xFF0A0C0E),
              ),
              onPressed: (onTap == null || busy) ? null : () => onTap(),
              child: Text(label, style: const TextStyle(fontSize: 13)),
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: _accent,
                side: const BorderSide(color: Color(0xFF2A343C)),
              ),
              onPressed: onTap == null ? null : () => onTap(),
              child: Text(label, style: const TextStyle(fontSize: 13)),
            ),
    );
  }
}

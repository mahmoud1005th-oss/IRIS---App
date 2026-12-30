import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:http/http.dart' as http;

import '../../core/services/phone_control.dart';
import '../../core/services/chat_service.dart' show kAppToken, kChatEndpoint;
import '../../core/services/live_intent.dart';
import '../../core/services/emotion.dart';
import '../../core/services/live_service.dart';
import '../../core/services/voice_service.dart';
import '../../core/services/live_token.dart';
import '../ui/iris_face_view.dart';
import 'pcm_player.dart';
import '../../l10n.dart';

const _bg = Color(0xFF0B141C);
const _card = Color(0xFF141F2A);
const _accent = Color(0xFF9DB9CE);

/// بحث جوجل بقى شغال جوه جلسة اللايف نفسها (tools: googleSearch)،
/// فجسر البحث بتاع الشات مقفول. لو وقف تاني نرجّعه بـ true.
const bool kLiveChatBridge = false;

/// وضع الكلام: المستخدم بيتكلم، آيريس بترد بصوتها في نفس اللحظة.
/// الصوت بيمشي من التطبيق لجوجل مباشرة بتوكن قصير العمر من سيرفرنا،
/// ومفتاح جوجل الحقيقي مبيسبش السيرفر أبداً.
class LivePage extends StatefulWidget {
  final String? appToken;
  final String? jwt;
  final LiveTokenService? tokenService;
  const LivePage({super.key, this.appToken, this.jwt, this.tokenService});
  @override
  State<LivePage> createState() => _LivePageState();
}

enum _Ui { connecting, listening, speaking, reconnecting, failed }

class _LivePageState extends State<LivePage> {
  late final LiveTokenService _tokens;
  LiveSession? _session;
  final _rec = AudioRecorder();
  final _player = PcmPlayer();
  StreamSubscription<Uint8List>? _mic;
  StreamSubscription<Uint8List>? _audioSub;
  StreamSubscription<LiveState>? _stateSub;
  StreamSubscription<String>? _userSub;
  StreamSubscription<String>? _irisSub;

  _Ui _ui = _Ui.connecting;
  String _hint = 'بجهز المايك…';
  String _userLine = '';
  String _irisLine = '';
  String? _error;
  Duration? _latency;
  double _level = 0;
  bool _muted = false;
  bool _speaking = false;
  DateTime? _lastLoud;
  bool _speechSeen = false;
  bool _closing = false;
  String? _lastClose;
  /// لغة الجلسة بتيجي من لغة التطبيق اللي اختارها، مش ثابتة على المصري.
  /// الرد نفسه بيتكيّف مع لغة اللي بيكلم (التعليمات في LiveConfig).
  String _liveLang() {
    switch (irisLang.value) {
      case 'en':
        return 'en-US';
      case 'fr':
        return 'fr-FR';
      case 'es':
        return 'es-ES';
      case 'tr':
        return 'tr-TR';
      default:
        return 'ar-EG';
    }
  }

  String? _voice;
  int _pcmCount = 0;
  DateTime _lastPcmAt = DateTime.now();
  Timer? _micWatch;
  int _micRestarts = 0;
  bool _recovering = false;
  String? _resume;
  Timer? _searchDebounce;
  String _lastSearch = '';
  bool _searching = false;
  DateTime? _speakingSince;

  @override
  void initState() {
    super.initState();
    // توكن التطبيق لازم يتبعت مع الطلب، وإلا السيرفر بيرد 401 wrong_token.
    // بناخده من الـ --dart-define زي ما الشات بيعمل بالظبط.
    final appTok = widget.appToken ?? (kAppToken.isEmpty ? null : kAppToken);
    _tokens = widget.tokenService ??
        LiveTokenService(appToken: appTok, jwt: widget.jwt);
    _start();
  }

  Future<void> _start() async {
    try {
      setState(() {
        _ui = _Ui.connecting;
        _hint = 'بجهز المايك…';
        _error = null;
      });
      // إذن المايك الأول: record بيسأل المستخدم فعلاً هنا لو مش ممنوح.
      // لازم قبل فتح الجلسة، عشان الجلسة متقعدش مفتوحة من غير صوت وهي بتستنى الإذن.
      final allowed = await _rec.hasPermission();
      if (!mounted) return;
      if (!allowed) {
        _fail('محتاج إذن المايك عشان نتكلم. الإعدادات ← التطبيقات ← I.R.I.S ← الأذونات ← المايك، وبعدها دوس جرّب تاني.');
        return;
      }
      setState(() => _hint = 'بفتح جلسة جديدة…');
      // الصوت بيتبع الجنس اللي اختاره في التسجيل (وبعد تعديل البروفايل)،
      // ولو اختار صوت معيّن بنفسه بنحترمه.
      if (_voice == null) {
        String gender = 'male';
        try {
          final sp = await SharedPreferences.getInstance();
          gender = sp.getString('iris_gender') ?? 'male';
        } catch (_) {}
        _voice = await VoiceService.selected(gender: gender);
      }
      final token = await _tokens.mint(voice: _voice);
      if (!mounted) return;
      final s = LiveSession(
        token: token.name,
        config: LiveConfig(voiceName: _voice, languageCode: _liveLang()),
        resumeHandle: _resume,
        onGoAway: _recover,
        onInterrupted: () {
          // المستخدم قاطعها: لازم الصوت المتخزن يتشال فورًا، وإلا بتفضل تتكلم فوقه.
          _player.clear();
        },
      );
      _session = s;
      _stateSub = s.states.listen(_onState);
      _audioSub = s.audio.listen((chunk) {
        _player.add(chunk);
      });
      _userSub = s.userText.listen((t) {
        setState(() => _userLine = t);
        _maybePhone(t);
        if (kLiveChatBridge) _maybeSearch(t);
      });
      _irisSub = s.irisText.listen((t) => setState(() => _irisLine = t));
      await s.start();
      await _startMic();
    } catch (e) {
      _fail('مش قادر أبدأ: $e');
    }
  }

  Future<void> _startMic() async {
    try {
      final stream = await _rec.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ));
      _mic = stream.listen(_onPcm);
    } catch (e) {
      _fail('مش قادر أفتح المايك: $e');
      return;
    }
    _startMicWatch();
  }

  /// مراقب المايك: لو الصوت وقف يوصل (أندرويد بيسحب جلسة الصوت وقت التشغيل)
  /// بنعيد تشغيل المسجل بدل ما المستخدم يفضل يتكلم ومحدش سامع.
  void _startMicWatch() {
    _micWatch?.cancel();
    _micWatch = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_closing || _muted || _recovering || _ui == _Ui.failed) return;
      final quiet = DateTime.now().difference(_lastPcmAt).inSeconds;
      if (quiet >= 3 && _micRestarts < 30) {
        _micRestarts++;
        _restartMic();
      }
    });
  }

  Future<void> _restartMic() async {
    try {
      await _mic?.cancel();
      await _rec.stop();
      final stream = await _rec.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ));
      _mic = stream.listen(_onPcm);
      _lastPcmAt = DateTime.now();
    } catch (_) {}
  }

  void _onPcm(Uint8List data) {
    final s = _session;
    if (s == null || _closing || _recovering) return;
    _pcmCount++;
    _lastPcmAt = DateTime.now();
    final rms = _rms(data);
    if (mounted) setState(() => _level = rms);
    // لو الحالة علّقت على «بتتكلم» ومفيش turnComplete وصل، منسيبش المايك مقفول.
    final since = _speakingSince;
    if (_speaking && !_player.busy) {
      // الصوت خلص طلوع من السماعة، نقدر نسمع تاني.
      _speaking = false;
      _speakingSince = null;
    } else if (_speaking && since != null && DateTime.now().difference(since).inSeconds > 12) {
      _speaking = false;
      _speakingSince = null;
    }
    // نص سمع بس لما آيريس بتتكلم: بنسكت المايك عشان ميتكلمش على نفسه.
    // بنسكت المايك طول ما هي بتتكلم أو طول ما في صوت لسه بيطلع من السماعة.
    if (_muted || _speaking || _player.busy) return;
    s.sendPcm(data);
    final now = DateTime.now();
    if (rms > 700) {
      _speechSeen = true;
      _lastLoud = now;
    } else if (_speechSeen && _lastLoud != null && now.difference(_lastLoud!).inMilliseconds > 700) {
      // المستخدم خلّص كلامه
      _speechSeen = false;
      _lastLoud = null;
      s.endSpeech();
      if (mounted) setState(() => _hint = 'بسمعك… بفكر');
    }
  }

  static double _rms(Uint8List pcm) {
    if (pcm.lengthInBytes < 4) return 0;
    final d = ByteData.sublistView(pcm);
    var sum = 0.0;
    final n = pcm.lengthInBytes ~/ 2;
    for (var i = 0; i < n; i++) {
      final v = d.getInt16(i * 2, Endian.little) / 32768.0;
      sum += v * v;
    }
    return math.sqrt(sum / n) * 32768;
  }

  void _onState(LiveState s) {
    if (!mounted) return;
    switch (s) {
      case LiveState.connecting:
        setState(() {
          _ui = _Ui.reconnecting;
          _hint = 'بستأنف الجلسة…';
        });
        break;
      case LiveState.ready:
        _speakingSince = null;
        setState(() {
          _ui = _Ui.listening;
          _hint = 'اتكلم عادي، أنا سامعك';
          _speaking = false;
        });
        break;
      case LiveState.speaking:
        _speakingSince ??= DateTime.now();
        setState(() {
          _ui = _Ui.speaking;
          _hint = 'بتكلم…';
          _speaking = true;
        });
        break;
      case LiveState.failed:
        final why = _session?.lastError;
        if (why != null && why.isNotEmpty) _lastClose = why;
        _recover();
        break;
      case LiveState.closed:
      case LiveState.idle:
        break;
    }
  }

  /// الاتصال بيقطع كل حوالي ١٠ دقايق. بنطلب توكن جديد (التوكن بيشتغل مرة واحدة)
  /// وبنستأنف بنفس الـ handle عشان الكلام اللي فات ميتنسيش.
  /// الاتصال بيقطع كل حوالي ١٠-١٥ دقيقة (جوجل بتبعت goAway الأول).
  /// بنطلب توكن جديد (التوكن بيشتغل مرة واحدة) وبنستأنف بنفس الـ handle
  /// عشان الكلام اللي فات ميتنسيش، وبنحافظ على نفس الصوت اللي اختاره.
  Future<void> _recover() async {
    if (_closing || _recovering) return;
    _recovering = true;
    final resume = _session?.resumeHandle ?? _resume;
    _resume = resume;
    if (mounted) {
      setState(() {
        _ui = _Ui.reconnecting;
        _hint = 'بستأنف الجلسة…';
      });
    }
    for (var attempt = 0; attempt < 3 && !_closing; attempt++) {
      await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      try {
        final token = await _tokens.mint(voice: _voice);
        final old = _session;
        final s = LiveSession(
          token: token.name,
          config: LiveConfig(voiceName: _voice, languageCode: _liveLang()),
          resumeHandle: resume,
          onGoAway: _recover,
          onInterrupted: () {
            _player.clear();
          },
        );
        _session = s;
        await _stateSub?.cancel();
        await _audioSub?.cancel();
        await _userSub?.cancel();
        await _irisSub?.cancel();
        await old?.close();
        _stateSub = s.states.listen(_onState);
        _audioSub = s.audio.listen(_player.add);
        _userSub = s.userText.listen((t) {
        setState(() => _userLine = t);
        _maybePhone(t);
        if (kLiveChatBridge) _maybeSearch(t);
      });
        _irisSub = s.irisText.listen((t) => setState(() => _irisLine = t));
        await s.start();
        _speaking = false;
        _speakingSince = null;
        await _player.clear();
        // المايك ممكن يكون اتقفل مع الجلسة القديمة — بنشغله تاني.
        await _mic?.cancel();
        try {
          await _rec.stop();
        } catch (_) {}
        await _startMic();
        _recovering = false;
        return;
      } catch (_) {
        continue;
      }
    }
    _recovering = false;
    _fail('مش قادر أرجع للجلسة. جرّب تخرج وتدخل تاني.');
  }

  /// بحث جوه اللايف: وضع الكلام في جوجل مش بيعرف يبحث، فالتطبيق بيسأل سيرفرنا
  /// (نفس مسار الشات) وبيبعت الإجابة للجلسة كنص، عشان آيريس تقولها بصوتها.
  void _maybeSearch(String raw) {
    if (_closing) return;
    final text = raw.trim();
    if (text.length < 6) return;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 700), () {
      _runSearch(text);
    });
  }

  /// أوامر الموبايل: «افتح يوتيوب وابحث عن ...» بتتنفذ هنا بدل ما تروح للموديل.
  Future<void> _maybePhone(String text) async {
    final r = await PhoneControl.handle(text);
    if (!r.handled || !mounted) return;
    setState(() => _irisLine = r.reply);
    _session?.sendText('قول للمستخدم بالحرف وبالمصري: ' + r.reply);
  }

  Future<void> _runSearch(String text) async {
    if (_closing || _searching || text == _lastSearch) return;
    final intent = liveIntent(text);
    if (intent == null) return;
    _lastSearch = text;
    _searching = true;
    try {
      final appTok = widget.appToken ?? (kAppToken.isEmpty ? null : kAppToken);
      final res = await http.post(
        Uri.parse(kChatEndpoint),
        headers: {
          'Content-Type': 'application/json',
          if (appTok != null) 'X-IRIS-Token': appTok,
        },
        body: jsonEncode({
          'messages': [
            {'role': 'user', 'content': intent.query}
          ],
          'tz': 'Africa/Cairo',
          'fmt': 2,
        }),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) return;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final answer = (j['text'] ?? '').toString().trim();
      if (answer.isEmpty) return;
      _session?.sendText(
        'دي إجابة بحث جاهزة عن سؤال المستخدم. قولها له باختصار وبصوتك وبالمصري، '
        'ولو فيها رقم قوله زي ما هو مع مصدره: ' +
            answer,
      );
      if (mounted) setState(() => _irisLine = answer);
    } catch (_) {
      // لو البحث فشل، الجلسة بتكمل عادي.
    } finally {
      _searching = false;
    }
  }

  void _fail(String m) {
    if (!mounted) return;
    final extra = (_lastClose == null || _lastClose!.isEmpty) ? '' : '\nالسبب من السيرفر: $_lastClose';
    setState(() {
      _ui = _Ui.failed;
      _error = '$m$extra';
      _hint = 'وقفت';
    });
  }

  Future<void> _restart() async {
    await _mic?.cancel();
    try {
      await _rec.stop();
    } catch (_) {}
    await _stateSub?.cancel();
    await _audioSub?.cancel();
    await _userSub?.cancel();
    await _irisSub?.cancel();
    await _session?.close();
    _session = null;
    _lastClose = null;
    _recovering = false;
    _resume = null;
    _speaking = false;
    _speakingSince = null;
    if (!mounted) return;
    await _start();
  }

  /// اختيار صوت آيريس من قايمة أصوات جوجل (اللي بتشتغل فعلاً على اللايف).
  Future<void> _pickVoice() async {
    final cur = _voice ?? await VoiceService.selected();
    if (!mounted) return;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF141F2A),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ListView(shrinkWrap: true, children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('صوت آيريس',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
            ),
            for (final v in kIrisVoices)
              ListTile(
                key: Key('voice_' + v.id),
                title: Text(v.label, style: const TextStyle(color: Colors.white)),
                subtitle: Text(v.desc, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                trailing: v.id == cur ? const Icon(Icons.check, color: _accent) : null,
                onTap: () => Navigator.pop(ctx, v.id),
              ),
          ]),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await VoiceService.select(chosen);
    setState(() => _voice = chosen);
    await _restart();
  }

  Future<void> _toggleMute() async {
    setState(() => _muted = !_muted);
  }

  Future<void> _close() async {
    _closing = true;
    _micWatch?.cancel();
    await _mic?.cancel();
    await _rec.stop();
    await _rec.dispose();
    await _audioSub?.cancel();
    await _stateSub?.cancel();
    await _userSub?.cancel();
    await _irisSub?.cancel();
    await _session?.close();
    await _player.dispose();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _closing = true;
    _micWatch?.cancel();
    _searchDebounce?.cancel();
    _mic?.cancel();
    _rec.dispose();
    _session?.close();
    _player.dispose();
    _tokens.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lat = _session?.firstAudioLatency;
    if (lat != null) _latency = lat;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Row(children: [
                IconButton(
                  key: const Key('live_back'),
                  icon: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 20),
                  onPressed: _close,
                ),
                const Spacer(),
                Column(children: [
                  const Text('وضع اللايف',
                      style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _ui == _Ui.failed
                            ? const Color(0xFFE05A5A)
                            : _ui == _Ui.reconnecting
                                ? const Color(0xFFE0B45A)
                                : const Color(0xFF6FCF97),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(_uiLabel(), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ]),
                ]),
                const Spacer(),
                const SizedBox(width: 40),
              ]),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: Center(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: Stack(alignment: Alignment.center, children: [
                      _ring(236, 0.10),
                      _ring(178, 0.06 + (_level / 32768) * 0.10),
                      _ring(124, 0.14 + (_level / 32768) * 0.16),
                      // وش آيرس (السحابة) في النص بدل أيقونة المايك.
                      // بيتحرك لما هو بيتكلم، عشان يحس إنها بتسمعه.
                      IrisFaceView(
                        key: const Key('live_face'),
                        size: 96 + (_level.clamp(0.0, 8000.0) / 8000.0) * 14,
                        talk: _ui == _Ui.speaking || (!_muted && _level > 600),
                        emotion: _ui == _Ui.speaking
                            ? IrisEmotion.happy
                            : (_muted ? IrisEmotion.neutral : IrisEmotion.happy),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  _wave(),
                  const SizedBox(height: 12),
                  Text(_hint,
                      key: const Key('live_hint'),
                      style: const TextStyle(color: Colors.white70, fontSize: 14)),
                  const SizedBox(height: 6),
                  Text('المايك: $_pcmCount · ${_level > 600 ? "بيسمع صوت" : "ساكت"}',
                      key: const Key('live_mic'),
                      style: const TextStyle(color: Colors.white30, fontSize: 10.5)),
                  if (_latency != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('آخر رد: ${_latency!.inMilliseconds} مللي ثانية',
                          key: const Key('live_latency'),
                          style: const TextStyle(color: Colors.white38, fontSize: 11)),
                    ),
                ]),
              ),
            ),
            if (_userLine.isNotEmpty || _irisLine.isNotEmpty)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_userLine.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: const Color(0xFF1E2B38), borderRadius: BorderRadius.circular(14)),
                        child: Text(_userLine,
                            key: const Key('live_user'),
                            style: const TextStyle(color: Colors.white, fontSize: 14)),
                      ),
                    ),
                  if (_irisLine.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: _accent.withOpacity(0.18), borderRadius: BorderRadius.circular(14)),
                        child: Text(_irisLine,
                            key: const Key('live_iris'),
                            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.5)),
                      ),
                    ),
                  ],
                ]),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                child: Column(children: [
                  Text(_error!,
                      key: const Key('live_error'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFFFB4A9), fontSize: 12.5, height: 1.5)),
                  TextButton(
                    key: const Key('live_retry'),
                    onPressed: _restart,
                    child: const Text('جرّب تاني', style: TextStyle(color: _accent, fontSize: 13)),
                  ),
                ]),
              ),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _round(Icons.mic_off_rounded, 'اسكتني', _toggleMute,
                  key: 'live_mute', active: _muted),
              _round(Icons.volume_up_rounded, 'الصوت', _pickVoice, key: 'live_vol'),
              _round(Icons.keyboard_alt_outlined, 'اكتب', () => Navigator.of(context).maybePop(),
                  key: 'live_type'),
              _round(Icons.call_end_rounded, 'اقفل', _close, key: 'live_end', danger: true),
            ]),
            const SizedBox(height: 10),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text('الصوت من Gemini Live · النسخة المجانية: جوجل ممكن تستخدم الكلام لتحسين خدماتها',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 10.5, height: 1.5)),
            ),
            const SizedBox(height: 10),
          ]),
        ),
      ),
    );
  }

  String _uiLabel() {
    switch (_ui) {
      case _Ui.connecting:
        return 'بجهز…';
      case _Ui.listening:
        return 'متصل · بيسمعك';
      case _Ui.speaking:
        return 'متصل · بيتكلم';
      case _Ui.reconnecting:
        return 'بيرجع…';
      case _Ui.failed:
        return 'وقف';
    }
  }

  Widget _ring(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: size > 200 ? Colors.transparent : _accent.withOpacity(alpha.clamp(0.0, 0.5)),
          border: size > 200 ? Border.all(color: _accent.withOpacity(0.10), width: 1.5) : null,
        ),
      );

  Widget _wave() {
    final lvl = (_level / 32768).clamp(0.0, 1.0);
    const base = [10.0, 18.0, 26.0, 34.0, 22.0, 40.0, 28.0, 16.0, 24.0, 12.0];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final h in base)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: 4,
            height: 6 + h * (0.35 + lvl),
            decoration: BoxDecoration(
                color: _accent.withOpacity(0.85), borderRadius: BorderRadius.circular(3)),
          ),
      ],
    );
  }

  Widget _round(IconData icon, String label, VoidCallback tap,
      {required String key, bool danger = false, bool active = false}) {
    final c = danger
        ? const Color(0xFFE05A5A)
        : active
            ? _accent
            : const Color(0xFF1E2B38);
    return Column(children: [
      InkWell(
        key: Key(key),
        onTap: tap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          child: Icon(icon, color: danger || active ? Colors.white : _accent, size: 24),
        ),
      ),
      const SizedBox(height: 6),
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
    ]);
  }
}

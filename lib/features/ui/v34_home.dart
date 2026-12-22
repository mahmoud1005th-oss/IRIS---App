import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:local_auth/local_auth.dart';
import '../../core/services/auth_service.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../../l10n.dart' show irisLang;
import 'suggestions.dart';
import 'iris_face_view.dart';
import 'iris_docs.dart';
import 'iris_map.dart';
import 'iris_update.dart';
import 'iris_sports.dart';
import '../../core/services/iris_mouth.dart';
import '../../core/services/emotion.dart';
import 'code_blocks.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'login_page.dart' show kIrisAccent, IrisLogo;
import '../../core/services/stt_service.dart';
import '../../core/services/chat_service.dart';
import 'package:iris_app/core/services/live_intent.dart';
import 'package:iris_app/features/live/live_page.dart';
import '../../core/services/voice_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'menu_preview.dart' show MenuList;
import 'menu_v5.dart' show MenuV5, v5PageFor, AccountAvatar;
import 'batch3_preview.dart' show reelCard;
import 'batch3b_preview.dart' show PayFrame;
import 'flows_preview.dart' show PhoneWatchPreview;
import 'live_view.dart';
import '../student/student_page.dart';
import '../student/student_api.dart' show StudentApi;
import 'attach_sheet.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';

const Color _bg = Color(0xFF05080C);
const Color _card = Color(0xFF111A24);
const Color _gold = Color(0xFFFFC857);
const Color _live = Color(0xFFFF5C7A);

const String kTestReply =
    'يا هلا يا محمود! التيست اشتغل تمام وأنا جنبك. جاهز أساعدك في الكتابة والصور والفيديوهات والمذاكرة ومراجعة مشاريعك. قولي نبدأ بإيه؟';

const String kVoiceDemoText =
    'اهلا يا آيرس، عايز أعرف أخبار الذكاء الاصطناعي النهاردة.';

const String kVoiceReply =
    'وصلتني رسالتك الصوتية. فهم الصوت الحقيقي لسه مش شغال في النسخة دي، هيشتغل لما نوصل السيرفر.';
const String kNoTranscript =
    'التفريغ النصي لسه مش متاح، محتاج خدمة تفريغ صوت على السيرفر.';
const String kThreadKey = 'iris_thread_v1';
// للاختبار بس: بيخلي التسجيل وهمي من غير مايك
bool kFakeRecordingForTests = false;

const String kWebReply =
    'خلصت يا محمود! جمعتلك الخلاصة بشكل بسيط. (ده عرض تجريبي للشكل بس، مفيش بحث حقيقي لسه)';

void _soon(BuildContext c, String what) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(
    content: Text('$what: قريباً (واجهة فقط في النسخة دي)',
        textDirection: TextDirection.rtl),
    duration: const Duration(seconds: 2),
  ));
}

class _Msg {
  final String text;
  final bool me;
  final int? voiceSec; // لو رسالة صوتية
  final String? path; // ملف التسجيل على التليفون
  bool showText = false; // نص الرسالة الصوتية ظاهر تحتها (CC)
  String? transcript; // التفريغ النصي من السيرفر (لسه مش متوصل)
  bool transcribing = false;
  bool? transcriptOk; // رأي المستخدم: التفريغ صح ولا لأ
  int status; // ٠ اتبعتت ✓ · ١ وصلت ✓✓ · ٢ اتقرت ✓✓ (أزرق)
  String? quote; // الرسالة اللي بيرد عليها (سحب للرد)
  String? react; // تفاعل بإيموجي النظام
  List<ChatSource> sources; // مصادر البحث
  bool limited; // حد البحث خلص
  bool liveMiss; // السؤال كان محتاج بحث والسيرفر مردش ببحث
  String? img; // مسار صورة مولّدة على التليفون
  String? overlay; // نص بيتكتب فوق الصورة (بيترسم في التطبيق)
  String? attachName; // اسم الملف المرفق
  String? attachPath; // مسار صورة مرفقة (للعرض)
  String? ctx; // النص اللي بيتبعت للموديل بدل النص الظاهر (محتوى المرفق)
  _Msg(this.text, this.me,
      {this.voiceSec,
      this.path,
      this.status = 0,
      this.quote,
      this.react,
      this.sources = const [],
      this.limited = false,
      this.liveMiss = false,
      this.img,
      this.overlay,
      this.attachName,
      this.attachPath});
  Map<String, dynamic> toJson() => {
        't': text,
        'me': me,
        'v': voiceSec,
        'p': path,
        if (quote != null) 'q': quote,
        if (react != null) 'r': react,
        if (sources.isNotEmpty)
          's': [
            for (final x in sources) {'t': x.title, 'u': x.url}
          ],
        if (limited) 'l': true,
        if (img != null) 'i': img,
        if (overlay != null && overlay!.isNotEmpty) 'o': overlay,
        if (attachName != null) 'an': attachName,
        if (attachPath != null) 'ap': attachPath,
      };
  static _Msg fromJson(Map<String, dynamic> j) {
    final srcs = <ChatSource>[];
    final rs = j['s'];
    if (rs is List) {
      for (final x in rs) {
        if (x is Map && x['u'] is String) {
          srcs.add(ChatSource('${x['t'] ?? ''}', x['u'] as String));
        }
      }
    }
    return _Msg(j['t'] as String? ?? '', j['me'] as bool? ?? false,
        voiceSec: j['v'] as int?,
        path: j['p'] as String?,
        status: 2,
        quote: j['q'] as String?,
        react: j['r'] as String?,
        sources: srcs,
        limited: j['l'] == true,
        img: j['i'] as String?,
        overlay: j['o'] as String?,
        attachName: j['an'] as String?,
        attachPath: j['ap'] as String?);
  }
}

enum IrisMode { auto, flashLite, flash, proLite }

const _modeInfo = <IrisMode, List<String>>{
  IrisMode.auto: ['Auto', 'تلقائي حسب نوع السؤال'],
  IrisMode.flashLite: ['Flash Lite', 'أسرع رد، للأسئلة الخفيفة'],
  IrisMode.flash: ['Flash', 'متوازن بين السرعة والجودة'],
  IrisMode.proLite: ['Pro Lite', 'أعمق تفكير، للأسئلة الصعبة'],
};

const List<String> kWebSteps = [
  'أنا بدوّر في موقع Wikipedia دلوقتي...',
  'أنا بدوّر في موقع BBC عربي دلوقتي...',
  'بقرا من موقع Reuters...',
  'بجمّع اللي لقيته وبرتّبه ليك...',
];

// شعاع ليزر بيمسح السطر القديم ويكتب الجديد في نفس المكان (واجهة فقط)
class LaserSwapLine extends StatefulWidget {
  final List<String> lines;
  final Duration step;
  final double? freezeAt; // للصور الثابتة: نقطة زمنية بالثواني
  const LaserSwapLine(
      {super.key,
      required this.lines,
      this.step = const Duration(milliseconds: 1900),
      this.freezeAt});
  @override
  State<LaserSwapLine> createState() => _LaserSwapLineState();
}

class _LaserSwapLineState extends State<LaserSwapLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: widget.step * widget.lines.length);

  @override
  void initState() {
    super.initState();
    if (widget.freezeAt != null) {
      _c.value = (widget.freezeAt! * 1000 / _c.duration!.inMilliseconds)
          .clamp(0.0, 1.0);
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final n = widget.lines.length;
        final pos = (_c.value * n).clamp(0.0, n - 0.0001);
        final i = pos.floor();
        final f = pos - i;
        // أول ٣٠٪ كتابة، ٥٠٪ ثابت، آخر ٢٠٪ مسح (إلا السطر الأخير يفضل)
        final last = i == n - 1;
        double from = 0, to = 1; // نطاق الظهور
        bool writing = false, erasing = false;
        if (f < 0.3) {
          writing = true;
          to = f / 0.3;
        } else if (f > 0.8 && !last) {
          erasing = true;
          from = (f - 0.8) / 0.2;
        }
        return SizedBox(
          height: 22,
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            final tp = TextPainter(
                text: TextSpan(
                    text: widget.lines[i],
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600)),
                textDirection: TextDirection.rtl)
              ..layout();
            final tw = math.min(tp.width + 4, w);
            // RTL: الشعاع بيمشي من اليمين للشمال على عرض النص نفسه
            final laserX =
                writing ? w - tw * to : (erasing ? w - tw * from : -10.0);
            return Stack(children: [
              ClipRect(
                clipper: _SpanClipper(
                    writing ? w - tw * to : 0.0, erasing ? w - tw * from : w),
                child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(widget.lines[i],
                        style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600))),
              ),
              if (writing || erasing)
                Positioned(
                  left: laserX - 1,
                  top: 2,
                  bottom: 2,
                  child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                          color: const Color(0xFFEAF4FB),
                          boxShadow: [
                            BoxShadow(
                                color: kIrisAccent.withOpacity(.9),
                                blurRadius: 10,
                                spreadRadius: 1)
                          ])),
                ),
            ]);
          }),
        );
      },
    );
  }
}

class _SpanClipper extends CustomClipper<Rect> {
  final double a, b; // إحداثيات بالبكسل
  _SpanClipper(this.a, this.b);
  @override
  Rect getClip(Size s) => Rect.fromLTRB(a, 0, b, s.height);
  @override
  bool shouldReclip(_SpanClipper o) => o.a != a || o.b != b;
}

// علامات الرسالة زي واتساب
class Ticks extends StatelessWidget {
  final int status;
  const Ticks(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final col = status >= 2 ? const Color(0xFF53BDEB) : Colors.white54;
    return Icon(status == 0 ? Icons.check : Icons.done_all,
        size: 16, color: col);
  }
}

// مؤشر "بفكر": لوجو صغير بيلف مع نقط
class ThinkingChip extends StatelessWidget {
  final Animation<double> anim;
  final Widget? below;
  const ThinkingChip({super.key, required this.anim, this.below});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: anim,
      builder: (_, __) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Transform.rotate(
              angle: anim.value * 2 * math.pi, child: const IrisLogo(size: 22)),
          const SizedBox(width: 9),
          for (var i = 0; i < 3; i++)
            Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kIrisAccent.withOpacity(.25 +
                        .75 *
                            (0.5 +
                                0.5 *
                                    math.sin(anim.value * 2 * math.pi * 2 -
                                        i * 1.0))))),
          const SizedBox(width: 6),
          const Text('بفكر',
              style: TextStyle(color: Colors.white54, fontSize: 12.5)),
        ]),
      ),
    );
  }
}

// مؤشر "بيبحث": نفس شكل "بفكر" بس بنص البحث. مواقع المصادر بتظهر تحت الرد بعد ما يخلص.
class SearchingChip extends StatelessWidget {
  final Animation<double> anim;
  const SearchingChip({super.key, required this.anim});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: anim,
      builder: (_, __) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kIrisAccent.withOpacity(.3))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Transform.rotate(
              angle: anim.value * 2 * math.pi, child: const IrisLogo(size: 22)),
          const SizedBox(width: 9),
          for (var i = 0; i < 3; i++)
            Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kIrisAccent.withOpacity(.25 +
                        .75 *
                            (0.5 +
                                0.5 *
                                    math.sin(anim.value * 2 * math.pi * 2 -
                                        i * 1.0))))),
          const SizedBox(width: 6),
          const Text('بيبحث في الإنترنت',
              style: TextStyle(color: Colors.white70, fontSize: 12.5)),
        ]),
      ),
    );
  }
}

// الشاشة الرئيسية: شات + قائمة جانبية + زر Live
class IrisHome extends StatefulWidget {
  final String? gender;
  final String? language;
  final String? country;
  final String? name;
  const IrisHome(
      {super.key, this.gender, this.language, this.country, this.name});
  @override
  State<IrisHome> createState() => _IrisHomeState();
}

class _IrisHomeState extends State<IrisHome> with TickerProviderStateMixin {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final _msgs = <_Msg>[];
  String _phase = ''; // '' | thinking | web
  int _waitTok = 0;
  int _speechSession = 0;
  IrisEmotion _emo = IrisEmotion.neutral;
  int _emoTok = 0;
  void _setEmo(IrisEmotion e) {
    final tok = ++_emoTok;
    setState(() => _emo = e);
    if (e != IrisEmotion.neutral) {
      Future.delayed(const Duration(seconds: 9), () {
        if (mounted && tok == _emoTok) setState(() => _emo = IrisEmotion.neutral);
      });
    }
  }

  bool _liveOn = false;
  int _liveSec = 0;
  Timer? _liveTimer;
  bool _rec = false;
  int _recSec = 0;
  Timer? _recTimer;
  IrisMode _mode = IrisMode.auto;
  bool _deep = false; // Deep Search شغال: بحث أعمق، الرد نص بس
  bool _imgMode = false; // وضع إنشاء الصور
  int _imgUsed = 0; // الصور المستخدمة النهارده (محفوظة على الموبايل)
  static const int _imgCap = 5;
  Map<String, dynamic>? _att; // مرفق جاهز للإرسال: {name,path,img,text,state}
  IrisMode? _autoPick; // الموديل اللي Auto اختاره للرد الأخير
  bool _menuOpen = false;
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));
  late final AnimationController _menuC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 160));
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 28))
        ..repeat();
  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200))
    ..forward();
  late final AnimationController _think = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat();
  late final AnimationController _wave = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _recorder = AudioRecorder();
  AudioPlayer? _player;
  _Msg? _playing;
  final FlutterTts _tts = FlutterTts();
  _Msg? _speaking;
  _Msg? _replyTo; // سحب للرد
  Completer<void>? _speakDone;
  bool _fallbackTold = false;
  String _gender = 'male';
  bool _ttsReady = false;
  Future<void>? _ttsInit;
  String? _recPath;

  @override
  void initState() {
    super.initState();
    _loadImgUsed();
    _refreshChips();
    _loadThread();
    _loadAcctName();
    _ttsInit = _initTts();
    _checkFpOffer();
  }

  // اقتراح البصمة: مرة واحدة بس بعد الدخول، لو البصمة مش مفعّلة
  bool _fpOffer = false;
  Future<void> _checkFpOffer() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.getBool('fingerprint_enabled') == true) return;
      if (sp.getBool('fp_offer_shown') == true) return;
      await sp.setBool('fp_offer_shown', true);
      await Future.delayed(const Duration(milliseconds: 1200));
      if (mounted) setState(() => _fpOffer = true);
    } catch (_) {}
  }

  Future<void> _enableFp() async {
    try {
      final bio = LocalAuthentication();
      if (!await bio.canCheckBiometrics) {
        if (mounted) {
          setState(() => _fpOffer = false);
          _soon(context, 'سجّل بصمة في إعدادات الموبايل الأول');
        }
        return;
      }
      final ok = await bio.authenticate(
          localizedReason: 'فعّل البصمة لحماية حسابك في آيرس',
          options: const AuthenticationOptions(biometricOnly: true));
      if (ok) {
        final sp = await SharedPreferences.getInstance();
        await sp.setBool('fingerprint_enabled', true);
        if (mounted) setState(() => _fpOffer = false);
      }
    } catch (_) {}
  }

  Widget _fpOfferCard() => Positioned(
        top: 8,
        left: 14,
        right: 14,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kIrisAccent.withOpacity(.4))),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Row(children: [
                  Icon(Icons.fingerprint, color: kIrisAccent, size: 22),
                  SizedBox(width: 8),
                  Text('حماية إضافية',
                      style: TextStyle(
                          color: kIrisAccent,
                          fontWeight: FontWeight.w800,
                          fontSize: 14)),
                ]),
                const SizedBox(height: 6),
                const Text(
                    'تحب تفعّل البصمة؟ هتحمي حسابك ومحادثاتك وتدخل أسرع المرة الجاية.',
                    style: TextStyle(
                        color: Colors.white, fontSize: 14, height: 1.5)),
                const SizedBox(height: 10),
                Row(children: [
                  GestureDetector(
                      onTap: _enableFp,
                      child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                              color: kIrisAccent,
                              borderRadius: BorderRadius.circular(12)),
                          child: const Text('فعّل البصمة',
                              style: TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.w800)))),
                  const SizedBox(width: 14),
                  GestureDetector(
                      onTap: () => setState(() => _fpOffer = false),
                      child: const Text('مش دلوقتي',
                          style: TextStyle(color: Colors.white54))),
                ]),
              ]),
        ),
      );

  // صوت آيرس: على التليفون نفسه (من غير إنترنت ومن غير حجم زيادة). الذكر/الأنثى حسب اختيار الدخول
  Future<void> _initTts() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (widget.gender != null) {
        await sp.setString('iris_gender', widget.gender!);
      }
      _gender = widget.gender ?? sp.getString('iris_gender') ?? 'male';
      await _tts.awaitSpeakCompletion(true);
      _tts.setProgressHandler((String t, int st, int en, String w) => IrisMouth.pulse());
      _tts.setErrorHandler((_) {
        if (mounted && _speaking != null) setState(() => _speaking = null);
      });
      var ok = false;
      for (final l in ['ar-EG', 'ar-SA', 'ar']) {
        final r = await _tts.isLanguageAvailable(l);
        if (r == true || r == 1) {
          await _tts.setLanguage(l);
          ok = true;
          break;
        }
      }
      try {
        final vs = (await _tts.getVoices as List?) ?? [];
        final ar = vs
            .where((v) => '${v['locale']}'.toLowerCase().startsWith('ar'))
            .map((v) => Map<String, String>.from(v as Map))
            .toList()
          ..sort((a, b) => a['name']!.compareTo(b['name']!));
        Map<String, String>? pick;
        final wantMale = _gender != 'female';
        // أصوات جوجل العربي: الرجالي غالباً ar-xa-x-ard / arc / ard-network، والنسائي ara / arb
        bool hit(String n, List<String> hs) => hs.any((h) => n.contains(h));
        int score(Map<String, String> v) {
          final n = v['name']!.toLowerCase();
          final isF = n.contains('female') || hit(n, ['ara', 'arb']);
          final isM = !n.contains('female') && hit(n, ['ard', 'arc', 'male']);
          var sc = 0;
          if (wantMale ? isM : isF) sc += 10;
          if (wantMale ? isF : isM) sc -= 10;
          if (v['locale']!.toLowerCase().replaceAll('_', '-') == 'ar-eg') sc += 3;
          if (!n.contains('network') || n.contains('local')) sc += 1;
          if (v['name']!.toLowerCase().contains('network')) sc += 1;
          return sc;
        }
        if (ar.isNotEmpty) {
          ar.sort((a, b) => score(b).compareTo(score(a)));
          pick = score(ar.first) > 0 ? ar.first : null;
        }
        if (pick == null && ar.isNotEmpty) pick = wantMale ? ar.first : ar.last;
        _voiceNote = pick == null
            ? 'no-ar'
            : (score(pick) >= 10 ? 'ok' : 'no-gender');
        if (pick != null) await _tts.setVoice(pick);
      } catch (_) {}
      await _tts.setPitch(_gender == 'female' ? 1.15 : 0.8);
      await _tts.setSpeechRate(0.45);
      _ttsReady = ok;
    } catch (_) {}
  }

  List<String> _chips = [];
  void _refreshChips() {
    final texts = <String>[
      for (final m in _msgs)
        if (m.me && m.text.trim().isNotEmpty) m.text
    ];
    _chips = irisSuggestions(texts, arabic: irisLang.value == 'ar');
  }

  bool _autoReadNext = false;
  String _voiceNote = '';
  bool _voiceTold = false;
  final SttService _stt = makeSttService();
  final ChatService _chat = makeChatService();
  Future<void> _transcribe(_Msg m) async {
    if (m.transcript != null || m.transcribing || m.path == null) return;
    setState(() => m.transcribing = true);
    final r = await _stt.transcribe(m.path!);
    if (!mounted) return;
    setState(() {
      m.transcribing = false;
      if (r.ok) m.transcript = r.text; // لو مش متوصل بيفضل kNoTranscript
    });
  }

  void _snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s, textDirection: TextDirection.rtl)));
  }

  Future<void> _stopAllSpeech() async {
    IrisMouth.stop();
    final d = _speakDone;
    if (d != null && !d.isCompleted) d.complete();
    try {
      await _tts.stop();
    } catch (_) {}
    try {
      await _player?.stop();
    } catch (_) {}
  }

  // 0 = خلص أو اتلغى (مفيش رجوع لصوت الموبايل) · 2 = فشل قبل ما الصوت يبدأ
  Future<int> _speakNeural(_Msg m, int my) async {
    var started = false;
    try {
      if (hasCodeFence(m.text)) return 2;
      final prep = VoiceService.prepare(m.text);
      if (prep.text.isEmpty) return 2;
      setState(() => _speaking = m);
      final path = await VoiceService.synth(prep.text,
          gender: _gender, raw: true, emotion: irisEmotionFor(m.text));
      if (!mounted || my != _speechSession) return 0; // اتلغت أو اتبدلت برسالة تانية
      if (path == null) return 2;
      _player ??= AudioPlayer();
      await _player!.stop();
      if (my != _speechSession) return 0;
      final env = await VoiceService.envelope(path);
      if (my != _speechSession) return 0;
      final done = Completer<void>();
      _speakDone = done;
      final sub = _player!.onPlayerComplete.listen((_) {
        if (!done.isCompleted) done.complete();
      });
      started = true;
      IrisMouth.begin(env);
      final posSub = _player!.onPositionChanged.listen((p) => IrisMouth.setPos(p.inMilliseconds));
      await _player!.play(DeviceFileSource(path));
      if (prep.cut && mounted && my == _speechSession) {
        _snack('قرأت أول جزء بس من الرد (الصوت العصبي المجاني محدود)');
      }
      await done.future.timeout(const Duration(minutes: 4), onTimeout: () {});
      await sub.cancel();
      await posSub.cancel();
      IrisMouth.stop();
      if (mounted && my == _speechSession && _speaking == m) {
        setState(() => _speaking = null);
      }
      return 0;
    } catch (_) {
      IrisMouth.stop();
      // لو الصوت بدأ فعلاً ما نرجعش لصوت الموبايل (ده كان سبب التداخل)
      return started ? 0 : 2;
    }
  }

  Future<void> _speak(_Msg m) async {
    if (_speaking == m) {
      _speechSession++;
      await _stopAllSpeech();
      if (mounted) setState(() => _speaking = null);
      return;
    }
    final my = ++_speechSession;
    await _stopAllSpeech();
    if (my != _speechSession) return;
    final r = await _speakNeural(m, my);
    if (r == 0 || !mounted || my != _speechSession) return;
    setState(() => _speaking = null);
    if (!_fallbackTold && !hasCodeFence(m.text)) {
      _fallbackTold = true;
      _snack('الصوت العصبي مش متاح دلوقتي، هقرا بصوت الموبايل');
    }
    await _speakDevice(m, my);
  }

  Future<void> _speakDevice(_Msg m, int my) async {
    try {
      await _ttsInit;
      if (_gender != 'female' && _voiceNote != 'ok' && !_voiceTold) {
        _voiceTold = true;
        _snack(_voiceNote == 'no-ar'
            ? 'مفيش صوت عربي متسطّب. نزّل صوت عربي رجالي من إعدادات الموبايل > تحويل النص إلى كلام > محرك جوجل > تثبيت بيانات الصوت'
            : 'مفيش صوت عربي رجالي متسطّب. نزّل واحد من إعدادات الموبايل > تحويل النص إلى كلام > محرك جوجل > تثبيت بيانات الصوت');
      }
      if (my != _speechSession) return;
      await _tts.stop();
      await _ttsInit; // استنى التجهيز لو لسه ما خلصش
      if (my != _speechSession) return;
      if (!_ttsReady) {
        // ممكن اللغة اتحملت بعد التجهيز: جرّب تاني قبل ما نقول إنه مفيش صوت عربي
        for (final l in ['ar-EG', 'ar-SA', 'ar']) {
          final r = await _tts.isLanguageAvailable(l);
          if (r == true || r == 1) {
            await _tts.setLanguage(l);
            _ttsReady = true;
            break;
          }
        }
      }
      if (!_ttsReady) {
        _snack('مفيش صوت عربي على موبايلك. نزّله من إعدادات الموبايل: الكلام (Text-to-speech) ثم Google وحمّل العربي');
        return;
      }
      if (my != _speechSession) return;
      setState(() => _speaking = m);
      await _tts.setVolume(1.0);
      final ev = kEmotionVoice[irisEmotionFor(m.text)]!;
      final bp = _gender == 'female' ? 1.15 : 0.8;
      await _tts.setPitch((bp + ev.pitchDelta).clamp(0.5, 2.0));
      await _tts.setSpeechRate((0.45 + ev.rateDelta).clamp(0.2, 1.0));
      var say = VoiceService.plain(m.text);
      if (say.length > 3500) say = say.substring(0, 3500);
      if (say.isEmpty || my != _speechSession) return;
      IrisMouth.startDevice();
      final r = await _tts.speak(say);
      IrisMouth.stop();
      if (r != 1 && r != true) _snack('الصوت مش شغال دلوقتي. اتأكد إن صوت الوسائط مش مكتوم');
      if (mounted && _speaking == m) setState(() => _speaking = null);
    } catch (_) {
      if (mounted) {
        setState(() => _speaking = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('الصوت مش متاح على الموبايل ده',
                textDirection: TextDirection.rtl)));
      }
    }
  }

  // محادثة واحدة مستمرة: بتتحفظ على التليفون وبترجع كل مرة تفتح التطبيق
  Future<void> _loadThread() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(kThreadKey);
      if (raw == null || !mounted) return;
      final list = (jsonDecode(raw) as List)
          .map((e) => _Msg.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      setState(() {
        _msgs.insertAll(0, list);
        _refreshChips();
      });
      Future.delayed(const Duration(milliseconds: 150), () {
        if (_scroll.hasClients)
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    } catch (_) {}
  }

  Future<void> _saveThread() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
          kThreadKey, jsonEncode(_msgs.map((m) => m.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _togglePlay(_Msg m) async {
    if (m.path == null) return;
    try {
      _player ??= AudioPlayer();
      if (_playing == m) {
        await _player!.stop();
        setState(() => _playing = null);
        return;
      }
      await _player!.stop();
      setState(() => _playing = m);
      _player!.onPlayerComplete.first.then((_) {
        if (mounted && _playing == m) setState(() => _playing = null);
      });
      await _player!.play(DeviceFileSource(m.path!));
    } catch (_) {
      if (mounted) setState(() => _playing = null);
    }
  }

  String get _country {
    if (widget.country != null) return widget.country!;
    return WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '';
  }

  String? _acctName; // اسم الحساب الحقيقي (من التسجيل أو حساب جيت هاب/جوجل)
  String get _name => widget.name ?? _acctName ?? 'صاحبي';

  // الاسم اللي بيتبعت للسيرفر: اسم الحساب بس، سطر واحد، من غير رموز تحكم
  String? get _nameForChat {
    final n = (widget.name ?? _acctName)
        ?.replaceAll(RegExp(r'[\r\n\t]+'), ' ')
        .trim();
    if (n == null || n.isEmpty) return null;
    return n.length > 30 ? n.substring(0, 30) : n;
  }

  Future<void> _loadAcctName() async {
    try {
      final au = AuthService();
      var n = au.displayName;
      if (n == null || n.trim().isEmpty) {
        final sp = await SharedPreferences.getInstance();
        n = sp.getString('iris_user_name');
      }
      if (n == null || n.trim().isEmpty) {
        final e = au.currentEmail;
        if (e != null && e.contains('@')) n = e.split('@').first;
      }
      if (n != null && n.trim().isNotEmpty && mounted) {
        setState(() => _acctName = n!.trim());
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    _pulse.dispose();
    _menuC.dispose();
    _spin.dispose();
    _enter.dispose();
    _think.dispose();
    _wave.dispose();
    _liveTimer?.cancel();
    _recTimer?.cancel();
    _tts.stop();
    _player?.dispose();
    _recorder.dispose();
    super.dispose();
  }

  void _toggleMenu() {
    setState(() => _menuOpen = !_menuOpen);
    _menuOpen ? _menuC.forward() : _menuC.reverse();
  }

  bool _isWebQ(String t) =>
      RegExp(r'ابحث|دور|اخبار|أخبار|سعر|الطقس|search|news',
              caseSensitive: false)
          .hasMatch(t);

  // رسائل الخطأ بتبدأ بعلامة، وما بتتبعتش للذكاء كأنها كلام سابق
  static const String kErrMark = '⚠️ ';

  /// أسئلة محتاجة معلومة لحظية (سعر، جو، أخبار، مباريات).
  String _errText(String? e) {
    switch (e) {
      case 'offline':
        return kErrMark + 'مفيش إنترنت عندك دلوقتي. اتأكد من النت وجرّب تاني.';
      case 'server_blocked':
        return kErrMark + 'مش قادر أوصل لسيرفر آيرس من الشبكة دي، يمكن الشبكة حاجبة العنوان. جرّب شبكة تانية أو VPN، والرسالة رجعت لصندوق الكتابة.';
      case 'http_401':
        return kErrMark + 'كلمة السر بين التطبيق والسيرفر مش متطابقة (401). لازم المطوّر يظبطها.';
      case 'timeout':
        return kErrMark + 'الرد اتأخر أوي. جرّب تاني.';
      case 'http_502':
      case 'http_503':
      case 'http_429':
      case 'empty':
        return kErrMark + 'الذكاء مشغول دلوقتي (النماذج المجانية زحمة). جرّب كمان شوية.';
      default:
        return kErrMark + 'حصلت مشكلة وأنا بكلم السيرفر (${e ?? 'error'}). جرّب تاني.';
    }
  }

  Future<void> _deliver(_Msg m,
      {bool web = false, bool forceImage = false, bool noImageIntent = false}) async {
    if (forceImage || (!noImageIntent && m.voiceSec == null && isImageRequest(m.text))) {
      await _imageFromChat(m);
      return;
    }
    setState(() {
      _msgs.add(m);
      _refreshChips();
    });
    _saveThread();
    _toBottom();
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    setState(() => m.status = 1);
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() {
      m.status = 2;
      // لما الذكاء متوصل: مفيش مؤشر للأسئلة السريعة. لو الرد اتأخر شوية يظهر "بفكر".
      // مؤشر "بحثت في" والمصادر بيظهروا تحت الرد بس لو السيرفر فعلاً بحث.
      _phase = _chat.connected ? '' : (web ? 'web' : 'thinking');
    });
    final waitTok = ++_waitTok;
    if (_chat.connected) {
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (mounted && waitTok == _waitTok && _phase == '') {
          setState(() => _phase = 'thinking');
          _toBottom();
        }
      });
    }
    _toBottom();
    String? aiText;
    List<ChatSource> aiSources = const [];
    bool aiLimited = false;
    bool searchedOut = false;
    String? aiTier;
    if (_chat.connected) {
      // الذكاء متوصل: الرد الحقيقي من السيرفر (الرسائل الصوتية بتتبعت لما التفريغ يتوصل)
      final hist = [
        for (final x in _msgs)
          if (x.text.isNotEmpty && !x.text.startsWith(kErrMark) &&
              !x.text.startsWith('مقدرتش أوصل للسيرفر'))
            ChatTurn(
                x.me ? 'user' : 'assistant',
                (x.quote != null && x.quote!.isNotEmpty)
                    ? 'ردًا على الرسالة دي: "${x.quote}"\n${x.ctx ?? x.text}'
                    : (x.ctx ?? x.text))
      ];
      // أسلوب آيرس وطول الرد (من الإعدادات): بيتبعت كتوجيه في آخر رسالة بس، ومش بيتحفظ في المحادثة
      var styleHint = '';
      bool autoRead = false;
      try {
        final sp = await SharedPreferences.getInstance();
        final st = sp.getInt('pill_آيرس يكلمك بـ');
        final ln = sp.getInt('pill_الرد يكون');
        autoRead = sp.getBool('tog_يقرا الرد بصوت تلقائياً') ?? false;
        const stTxt = ['كن صريحاً وحازماً.', 'كن لطيفاً وهادئاً.', 'كن مختصراً وعملياً.'];
        const lnTxt = ['خلّ الرد قصيراً.', 'خلّ الرد متوسط الطول.', 'خلّ الرد مفصلاً.'];
        final parts = <String>[
          if (st != null && st >= 0 && st < stTxt.length) stTxt[st],
          if (ln != null && ln >= 0 && ln < lnTxt.length) lnTxt[ln],
        ];
        if (parts.isNotEmpty) styleHint = parts.join(' ');
      } catch (_) {}
      if (styleHint.isNotEmpty) {
        for (var i = hist.length - 1; i >= 0; i--) {
          if (hist[i].role == 'user') {
            hist[i] = ChatTurn('user', '${hist[i].text}\n\n(توجيه للرد، مش جزء من كلام المستخدم: $styleHint)');
            break;
          }
        }
      }
      _autoReadNext = autoRead;
      var r = await _chat.reply(hist,
          mode: _deep ? 'deep_search' : _mode.name, name: _nameForChat);
      // السؤال محتاج معلومة لحظية والسيرفر مردش ببحث: بنعيد مرة بصيغة بتشغّل البحث،
      // وبعدها لو لسه مفيش بحث بنقول للطالب إن الإجابة من معلومات آيريس مش من النت.
      searchedOut = r.searched;
      // نية السؤال بتتحدد مرة واحدة، ولو محتاجة معلومة لحظية بنعيد بصيغة بحث واضحة
      // (سعر/طقس/أخبار/نتيجة) بدل ما نلزق "سعر" قدام أي سؤال.
      final intent = liveIntent(m.text);
      if (r.text != null && !r.searched && intent != null) {
        final h2 = <ChatTurn>[...hist];
        for (var i = h2.length - 1; i >= 0; i--) {
          if (h2[i].role == 'user') {
            h2[i] = ChatTurn('user', intent.query);
            break;
          }
        }
        final r2 = await _chat.reply(h2,
            mode: _deep ? 'deep_search' : _mode.name, name: _nameForChat);
        if (r2.text != null && (r2.searched || r2.sources.isNotEmpty)) {
          r = r2;
          searchedOut = true;
        }
      }
      if (r.text == null &&
          m.voiceSec == null &&
          m.ctx == null &&
          m.attachName == null &&
          _ctrl.text.isEmpty) {
        // فشل الإرسال: رجّع الرسالة لصندوق الكتابة عشان المستخدم يعيد إرسالها بضغطة
        _ctrl.text = m.text;
      }
      aiText = r.text ?? _errText(r.error);
      aiSources = r.sources;
      aiLimited = r.searchLimited;
      aiTier = r.tier;
    } else {
      await Future.delayed(web
          ? Duration(milliseconds: 1900 * kWebSteps.length + 400)
          : const Duration(milliseconds: 1500));
    }
    if (!mounted) return;
    _waitTok++;
    setState(() {
      _phase = '';
      if (_mode == IrisMode.auto && !_deep && aiTier != null) {
        _autoPick = aiTier == 'lite'
            ? IrisMode.flashLite
            : aiTier == 'flash'
                ? IrisMode.flash
                : aiTier == 'pro'
                    ? IrisMode.proLite
                    : null;
      }
      _msgs.add(_Msg(
          aiText ??
              (m.voiceSec != null ? kVoiceReply : (web ? kWebReply : kTestReply)),
          false,
          sources: aiSources,
          liveMiss: aiText != null &&
              !aiText.startsWith(kErrMark) &&
              !searchedOut &&
              liveIntent(m.text) != null,
          limited: aiLimited));
    });
    if (aiText != null && !aiText.startsWith(kErrMark)) {
      _setEmo(irisEmotionFor(aiText));
      if (_autoReadNext && _msgs.isNotEmpty && _showSpeaker(_msgs.last)) {
        _autoReadNext = false;
        _speak(_msgs.last);
      }
    }
    _saveThread();
    _toBottom();
  }

  void _send() {
    var t = _ctrl.text.trim();
    final att = _att;
    if (att != null) {
      final st = att['state'];
      if (st == 'reading') {
        _snack('استنى لحظة، لسه بقرا الملف');
        return;
      }
      if (st != 'ready') {
        _snack(st == 'unsupported'
            ? 'النوع ده مش بيتقرا لسه. اشيله أو ارفع صورة أو PDF أو ملف نصي.'
            : 'مقدرتش أقرا الملف. جرّب صورة أوضح أو شيله.');
        return;
      }
      if (t.isEmpty) t = 'اشرح لي الملف ده';
      _ctrl.clear();
      final m = _newUserMsg(t);
      m.attachName = att['name'] as String;
      if (att['img'] == true) m.attachPath = att['path'] as String;
      m.ctx = 'المستخدم أرفق ملف "${att['name']}". ده اللي اتقرا منه آلياً (وصف أو نص مستخرج، ممكن فيه أخطاء، ومتدّعيش إنك شفت أكتر منه):\n"""\n${att['text']}\n"""\nطلبه: $t';
      setState(() => _att = null);
      _deliver(m, web: false, noImageIntent: true);
      return;
    }
    if (t.isEmpty) return;
    _ctrl.clear();
    _deliver(_newUserMsg(t), web: _isWebQ(t), forceImage: _imgMode);
  }

  _Msg _newUserMsg(String t) {
    final q = _replyTo;
    String? quote;
    if (q != null) {
      var s = q.voiceSec != null ? 'رسالة صوتية' : q.text.replaceAll('\n', ' ');
      if (s.length > 140) s = s.substring(0, 140) + '...';
      quote = s;
      _replyTo = null;
    }
    return _Msg(t, true, quote: quote);
  }

  // تفريغ الصوت على الموبايل نفسه (مايك + خدمة الكلام بتاعة أندرويد). بنتكلم، وبعدين بيتبعت النص
  final stt.SpeechToText _speech = stt.SpeechToText();
  String _heard = '';

  Future<String?> _pickLocale() async {
    try {
      final ls = await _speech.locales();
      for (final want in ['ar_EG', 'ar-EG', 'ar_SA', 'ar-SA']) {
        for (final l in ls) {
          if (l.localeId == want) return l.localeId;
        }
      }
      for (final l in ls) {
        if (l.localeId.toLowerCase().startsWith('ar')) return l.localeId;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _startRec() async {
    if (!kFakeRecordingForTests) {
      try {
        final ok = await _speech.initialize(
          onError: (e) {
            if (mounted && _rec) _snack('التفريغ الصوتي وقف: ${e.errorMsg}');
          },
        );
        if (!ok) {
          _snack('محتاج إذن المايك وخدمة الكلام من جوجل. فعّلهم من إعدادات الموبايل');
          return;
        }
        final loc = await _pickLocale();
        _heard = '';
        await _speech.listen(
          onResult: (r) => _heard = r.recognizedWords,
          localeId: loc,
          listenFor: const Duration(seconds: 90),
          pauseFor: const Duration(seconds: 12),
          listenOptions: stt.SpeechListenOptions(
            partialResults: true,
            cancelOnError: false,
            listenMode: stt.ListenMode.dictation,
          ),
        );
      } catch (_) {
        _snack('مقدرتش أشغل المايك');
        return;
      }
    }
    _recPath = null;
    setState(() {
      _rec = true;
      _recSec = 0;
    });
    _recTimer = Timer.periodic(
        const Duration(seconds: 1), (_) => setState(() => _recSec++));
  }

  Future<void> _stopRec({required bool send}) async {
    _recTimer?.cancel();
    setState(() => _rec = false);
    if (!kFakeRecordingForTests) {
      try {
        if (send) {
          await _speech.stop();
          await Future.delayed(const Duration(milliseconds: 600)); // آخر نتيجة
        } else {
          await _speech.cancel();
        }
      } catch (_) {}
    }
    if (!send) return;
    final t = _heard.trim();
    _heard = '';
    if (t.isEmpty) {
      _snack('مسمعتش حاجة. اقرب من المايك وجرّب تاني');
      return;
    }
    _deliver(_newUserMsg(t), web: _isWebQ(t));
  }

  void _toBottom() => Future.delayed(const Duration(milliseconds: 80), () {
        if (_scroll.hasClients &&
            _scroll.position.maxScrollExtent > _scroll.offset + 1)
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut);
      });

  bool _chipFilled(IrisMode m) =>
      m != IrisMode.auto &&
      (_mode == m || (_mode == IrisMode.auto && _autoPick == m));

  // أيقونة السماعة: مش بتظهر على ردود فيها كود، ولا على رسالة نهاية Live، ولا على الصور والأخطاء
  bool _showSpeaker(_Msg m) =>
      !(hasCodeFence(m.text) ||
          m.text.startsWith('انتهت المحادثة المباشرة') ||
          m.text.startsWith(kErrMark) ||
          m.img != null);

  void _note(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t, textDirection: TextDirection.rtl),
      duration: const Duration(seconds: 2),
    ));
  }

  Widget _deepPill() => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: () => setState(() => _deep = false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: kIrisAccent.withOpacity(.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kIrisAccent.withOpacity(.7))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.travel_explore, size: 15, color: kIrisAccent),
                const SizedBox(width: 6),
                const Text('Deep Search ON · الرد نص بس',
                    style: TextStyle(
                        color: kIrisAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
                const SizedBox(width: 6),
                const Icon(Icons.close, size: 14, color: kIrisAccent),
              ]),
            ),
          ),
        ),
      );

  Widget _imgView(_Msg m) {
    final f = File(m.img!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(children: [
            Image.file(f,
                width: 290,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                    width: 290,
                    height: 120,
                    alignment: Alignment.center,
                    color: Colors.black26,
                    child: const Text('الصورة اتمسحت من الموبايل',
                        style: TextStyle(color: Colors.white54)))),
            if ((m.overlay ?? '').isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 22, 12, 12),
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xCC000000)])),
                  child: Text(m.overlay!,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          height: 1.3)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        const Text('صورة مولّدة بالذكاء الاصطناعي',
            style: TextStyle(color: Colors.white38, fontSize: 11)),
      ]),
    );
  }

  int get _imgLeft => (_imgCap - _imgUsed).clamp(0, _imgCap);

  String _dayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  Future<void> _loadImgUsed() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.getString('iris_img_day') == _dayKey()) {
        if (mounted) setState(() => _imgUsed = sp.getInt('iris_img_used') ?? 0);
      }
    } catch (_) {}
  }

  Future<void> _setImgUsed(int n) async {
    if (mounted) setState(() => _imgUsed = n);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('iris_img_day', _dayKey());
      await sp.setInt('iris_img_used', n);
    } catch (_) {}
  }

  void _plusMenu() {
    showAttachSheet(
      context,
      AttachActions(
        deepOn: _deep,
        photos: _pickPhotos,
        camera: _pickCamera,
        files: _pickFiles,
        notes: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const DocsPage(
                    storeKey: kNotesKey,
                    title: 'الملاحظات',
                    emptyText: 'مفيش ملاحظات لسه. دوس + واكتب أول ملاحظة. بتتحفظ على موبايلك بس.'))),
        map: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const IrisMapPage())),
        deep: () => setState(() => _deep = !_deep),
        image: () => setState(() => _imgMode = true),
        student: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => StudentPage(name: _name))),
        canvas: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const DocsPage(
                    storeKey: kCanvasKey,
                    title: 'Canvas',
                    canvas: true,
                    emptyText: 'مفيش أوراق لسه. دوس + واكتب نص أو كود. بتتحفظ على موبايلك بس.'))),
        energy: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const SportsPage())),
      ),
    );
  }

  static const _imgExt = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'};
  static const _txtExt = {'txt', 'md', 'csv', 'json', 'log'};

  Future<void> _pickPhotos() async {
    try {
      final f = await ImagePicker().pickMedia();
      if (f != null) await _attach(f.path, f.name);
    } catch (_) {
      _snack('مقدرتش أفتح الصور. اتأكد من إذن الصور في إعدادات الموبايل.');
    }
  }

  Future<void> _pickCamera() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 85);
      if (f != null) await _attach(f.path, f.name);
    } catch (_) {
      _snack('مقدرتش أفتح الكاميرا. اتأكد من إذن الكاميرا في إعدادات الموبايل.');
    }
  }

  Future<void> _pickFiles() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any);
      final f = r?.files.single;
      if (f?.path != null) await _attach(f!.path!, f.name);
    } catch (_) {
      _snack('مقدرتش أفتح الملفات.');
    }
  }

  // بنقرا النص من الصورة/PDF (OCR) أو الملف النصي. الفيديو والأنواع التانية مش بتتقرا لسه.
  Future<void> _attach(String path, String name) async {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final isImg = _imgExt.contains(ext);
    final isPdf = ext == 'pdf';
    final isTxt = _txtExt.contains(ext);
    final att = <String, dynamic>{
      'name': name,
      'path': path,
      'img': isImg,
      'text': '',
      'state': (isImg || isPdf || isTxt) ? 'reading' : 'unsupported',
    };
    setState(() => _att = att);
    if (att['state'] == 'unsupported') return;
    try {
      final bytes = await File(path).readAsBytes();
      String? text;
      if (isTxt) {
        text = utf8.decode(bytes, allowMalformed: true);
      } else {
        final mime = isPdf ? 'application/pdf' : (ext == 'jpg' ? 'image/jpeg' : 'image/${ext == 'jpeg' ? 'jpeg' : ext}');
        if (isPdf) {
          final r = await StudentApi().extract(mime, bytes);
          if (r.ok) text = '${r.data!['text'] ?? ''}';
        } else {
          final api = StudentApi();
          final res = await Future.wait([
            api.extract(mime, bytes, mode: 'describe'),
            api.extract(mime, bytes),
          ]);
          final d = res[0].ok ? '${res[0].data!['text'] ?? ''}'.trim() : '';
          var o = res[1].ok ? '${res[1].data!['text'] ?? ''}'.trim() : '';
          if (RegExp(r'^(\[\[صفحة \d+\]\]\s*)?\[غير مقروء\]$').hasMatch(o)) o = '';
          final parts = <String>[];
          if (d.isNotEmpty) parts.add('[وصف آلي للصورة]\n$d');
          if (o.isNotEmpty) parts.add('[النص المكتوب في الصورة حرفياً]\n$o');
          if (parts.isNotEmpty) text = parts.join('\n\n');
          att['desc'] = d.isNotEmpty;
        }
      }
      if (!mounted || !identical(_att, att)) return;
      setState(() {
        if (text != null && text.trim().isNotEmpty) {
          att['text'] = text.length > 12000 ? text.substring(0, 12000) : text;
          att['state'] = 'ready';
        } else {
          att['state'] = 'failed';
        }
      });
    } catch (_) {
      if (mounted && identical(_att, att)) setState(() => att['state'] = 'failed');
    }
  }

  Widget _attachChip() {
    final a = _att!;
    final st = a['state'] as String;
    final msg = st == 'reading'
        ? 'بقرا الملف...'
        : st == 'ready'
            ? 'جاهز'
            : st == 'failed'
                ? 'مقدرتش أقرا النص'
                : 'النوع ده مش بيتقرا لسه';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
          decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: st == 'ready' ? kIrisAccent.withOpacity(.6) : Colors.white24)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (a['img'] == true)
              ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.file(File(a['path'] as String), width: 34, height: 34, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const IrisGlyph(G.photo, size: 24))),
            if (a['img'] != true) const IrisGlyph(G.file, size: 24),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(a['name'] as String,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                Text(msg, style: TextStyle(color: st == 'ready' ? kIrisAccent : Colors.white54, fontSize: 11)),
              ]),
            ),
            const SizedBox(width: 6),
            if (st == 'reading')
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            GestureDetector(
                onTap: () => setState(() => _att = null),
                child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close, size: 16, color: Colors.white70))),
          ]),
        ),
      ),
    );
  }

  Widget _imagePill() => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: () => setState(() => _imgMode = false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: kIrisAccent.withOpacity(.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kIrisAccent.withOpacity(.7))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const IrisGlyph(G.image, size: 16, color: kIrisAccent),
                const SizedBox(width: 6),
                const Text('إنشاء صورة',
                    style: TextStyle(color: kIrisAccent, fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                for (var i = 0; i < _imgCap; i++)
                  Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _imgLeft ? kIrisAccent : Colors.transparent,
                          border: Border.all(color: kIrisAccent.withOpacity(.7)))),
                const SizedBox(width: 6),
                Text('$_imgLeft/$_imgCap',
                    style: const TextStyle(color: kIrisAccent, fontSize: 11.5, fontWeight: FontWeight.w800)),
                const SizedBox(width: 6),
                const Icon(Icons.close, size: 14, color: kIrisAccent),
              ]),
            ),
          ),
        ),
      );

  Widget _imgLimitBar() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: Container(
          height: 50,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: Colors.white24)),
          child: const Text('خلصت صور النهارده، ارجع بكرة',
              style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
        ),
      );

  Future<void> _createImage() async {
    final pc = TextEditingController();
    final oc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF0B1118),
          title: const Text('إنشاء صورة',
              style: TextStyle(color: Colors.white, fontSize: 17)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: pc,
              autofocus: true,
              maxLines: 3,
              maxLength: 300,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                  hintText: 'اوصف الصورة (عربي أو إنجليزي)',
                  hintStyle: TextStyle(color: Colors.white38)),
            ),
            TextField(
              controller: oc,
              maxLength: 60,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                  hintText: 'نص يتكتب فوق الصورة (اختياري)',
                  hintStyle: TextStyle(color: Colors.white38)),
            ),
            const Text(
                'الكتابة جوه الصورة بتتحط من التطبيق عشان تطلع عربي مظبوط.',
                style: TextStyle(color: Colors.white38, fontSize: 11.5)),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء')),
            TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('اعمل الصورة',
                    style: TextStyle(color: kIrisAccent))),
          ],
        ),
      ),
    );
    final prompt = pc.text.trim();
    final over = oc.text.trim();
    pc.dispose();
    oc.dispose();
    if (ok != true || prompt.isEmpty || !mounted) return;
    setState(() {
      _msgs.add(_Msg('اعمل صورة: $prompt', true, status: 2));
      _phase = 'thinking';
    });
    _toBottom();
    final r = await generateImage(prompt);
    String? path;
    if (r.bytes != null) {
      try {
        final d = await getApplicationDocumentsDirectory();
        final f = File('${d.path}/iris_img_${DateTime.now().millisecondsSinceEpoch}.jpg');
        await f.writeAsBytes(r.bytes!);
        path = f.path;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _phase = '';
      if (path != null) {
        _msgs.add(_Msg('صورة: $prompt', false, img: path, overlay: over));
      } else {
        _msgs.add(_Msg(kErrMark + (r.error ?? 'مقدرتش أحفظ الصورة على الموبايل.'), false));
      }
    });
    _saveThread();
    _toBottom();
  }

  // طلب صورة جه في الشات العادي: بنبعته لمولّد الصور المجاني من غير ما نسأل الموديل النصي.
  Future<void> _imageFromChat(_Msg m) async {
    var prompt = m.text.trim();
    if (prompt.length > 300) prompt = prompt.substring(0, 300);
    setState(() {
      m.status = 2;
      _msgs.add(m);
      _phase = 'thinking';
    });
    _saveThread();
    _toBottom();
    if (_imgLeft <= 0) {
      setState(() {
        _phase = '';
        _msgs.add(_Msg('خلصت صور النهارده، ارجع بكرة.', false));
      });
      _saveThread();
      return;
    }
    final r = await generateImage(prompt);
    String? path;
    if (r.bytes != null) {
      try {
        final d = await getApplicationDocumentsDirectory();
        final f = File('${d.path}/iris_img_${DateTime.now().millisecondsSinceEpoch}.jpg');
        await f.writeAsBytes(r.bytes!);
        path = f.path;
      } catch (_) {}
      await _setImgUsed(_imgUsed + 1);
    } else if ((r.error ?? '').contains('الحد اليومي') || (r.error ?? '').contains('الصور خلصت')) {
      await _setImgUsed(_imgCap);
    }
    if (!mounted) return;
    setState(() {
      _phase = '';
      if (path != null) {
        _msgs.add(_Msg('صورة: $prompt', false, img: path));
      } else {
        _msgs.add(_Msg(kErrMark + (r.error ?? 'مقدرتش أحفظ الصورة على الموبايل.'), false));
      }
    });
    _saveThread();
    _toBottom();
  }

  // زرار المايك اللي في الشات بيفتح شاشة وضع الكلام الحقيقية.
  // قبل كده كان بيفتح LiveView، وده كان شكل بس وبيقول عن نفسه إنه مش متوصل.
  void _toggleLive() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const LivePage()));
  }

  void _onMenu(String t) {
    Navigator.pop(context);
    Widget? page = v5PageFor(t);
    if (t == 'ريلز فيديو') page = const ReelsPage();
    if (t.contains('Promo')) page = PromoPage(country: _country);
    if (t == 'تركيز الطاقة') page = const SportsPage();
    if (t == 'وضع الطالب') page = StudentPage(name: _name);
    if (t == 'وضع الكلام' || t == 'وضع اللايف') page = const LivePage();
    if (page != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => page!));
    } else {
      _soon(context, t);
    }
  }

  Widget _voiceBars(int sec,
          {Color? col, bool playing = false, VoidCallback? onPlay}) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPlay,
            child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: col ?? Colors.white,
                size: 26)),
        for (var i = 0; i < 16; i++)
          Container(
              width: 3,
              height: 5 + 12 * (0.5 + 0.5 * math.sin(i * 1.3 + sec)).abs(),
              margin: const EdgeInsets.symmetric(horizontal: 1.2),
              decoration: BoxDecoration(
                  color: (col ?? Colors.white).withOpacity(.75),
                  borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Text('${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}',
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ]);

  // ظهور الفقاعة: تطلع من تحت بنعومة وتظهر تدريجي
  Widget _bubble(_Msg m) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() > 350) setState(() => _replyTo = m);
          },
          onLongPress: () => _reactSheet(m),
          child: _bubbleRaw(m),
        ),
      );

  static const _emojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

  void _reactSheet(_Msg m) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (c) => SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final e in _emojis)
                GestureDetector(
                  onTap: () {
                    Navigator.of(c).pop();
                    setState(() => m.react = (m.react == e) ? null : e);
                    _saveThread();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: m.react == e
                            ? kIrisAccent.withOpacity(.25)
                            : Colors.transparent),
                    child: Text(e, style: const TextStyle(fontSize: 30)),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.reply_rounded, color: kIrisAccent),
              title: const Text('رد', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(c).pop();
                setState(() => _replyTo = m);
              },
            ),
            if (m.voiceSec == null)
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: kIrisAccent),
                title: const Text('نسخ', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(c).pop();
                  Clipboard.setData(ClipboardData(text: m.text));
                },
              ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    try {
      final ok =
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (ok) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: url));
    _snack('مقدرتش أفتح الرابط، نسخته ليك');
  }

  Widget _sourcesRow(_Msg m) {
    final seen = <String>{};
    final list = [
      for (final x in m.sources)
        if (seen.add(x.host)) x
    ].take(5).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(height: 1, color: Colors.white12),
        const SizedBox(height: 6),
        const Text('بحثت في',
            style: TextStyle(color: Colors.white38, fontSize: 11.5)),
        const SizedBox(height: 4),
        Wrap(textDirection: TextDirection.ltr, spacing: 6, runSpacing: 6, children: [
          for (final x in list)
            GestureDetector(
              onTap: () => _openUrl(x.url),
              child: Container(
                padding: const EdgeInsets.fromLTRB(5, 4, 9, 4),
                decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.06),
                    borderRadius: BorderRadius.circular(14)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  ClipOval(
                    child: Container(
                      width: 18,
                      height: 18,
                      color: Colors.white,
                      child: Image.network(
                        'https://www.google.com/s2/favicons?domain=${x.host}&sz=64',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Center(
                            child: Text(
                                x.host.isEmpty ? '?' : x.host[0].toUpperCase(),
                                style: const TextStyle(
                                    color: Colors.black,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold))),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(x.host,
                      style: const TextStyle(
                          color: kIrisAccent, fontSize: 12, height: 1.2)),
                  const SizedBox(width: 3),
                  const Icon(Icons.north_east, size: 11, color: kIrisAccent),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }

  Widget _replyBar() {
    final q = _replyTo!;
    var t = q.voiceSec != null ? 'رسالة صوتية' : q.text.replaceAll('\n', ' ');
    if (t.length > 90) t = t.substring(0, 90) + '...';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border(
                right: BorderSide(color: kIrisAccent, width: 3.5),
                top: const BorderSide(color: Colors.white10),
                bottom: const BorderSide(color: Colors.white10),
                left: const BorderSide(color: Colors.white10))),
        child: Row(children: [
          Expanded(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(q.me ? 'الرد على رسالتك' : 'الرد على IRIS',
                        style: const TextStyle(
                            color: kIrisAccent,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(t,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white60, fontSize: 12.5)),
                  ]),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _replyTo = null),
            child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(Icons.close, size: 18, color: Colors.white54)),
          ),
        ]),
      ),
    );
  }

  Widget _bubbleRaw(_Msg m) {
    if (m.voiceSec != null) return _voiceBubble(m);
    final bub = Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 7),
      constraints: BoxConstraints(
          maxWidth: (!m.me && (hasCodeFence(m.text) || hasTable(m.text))) ? 345 : 320),
      decoration: BoxDecoration(
          color: m.me ? kIrisAccent.withOpacity(.22) : _card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: m.me ? kIrisAccent.withOpacity(.5) : Colors.white12)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (m.quote != null && m.quote!.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                decoration: BoxDecoration(
                    color: Colors.black.withOpacity(.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border(
                        right: BorderSide(color: kIrisAccent, width: 3))),
                child: Text(m.quote!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: Colors.white60, fontSize: 12.5)),
              ),
            if (m.attachName != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: Colors.black.withOpacity(.2), borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (m.attachPath != null && File(m.attachPath!).existsSync())
                    ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.file(File(m.attachPath!), width: 44, height: 44, fit: BoxFit.cover))
                  else
                    const IrisGlyph(G.file, size: 24),
                  const SizedBox(width: 8),
                  Flexible(
                      child: Text(m.attachName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 12))),
                ]),
              ),
            if (m.img != null) _imgView(m),
            if (!m.me && m.img == null)
              RichReply(m.text)
            else if (m.me)
              Text(m.text,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 15, height: 1.6)),
            if (!m.me && m.sources.isNotEmpty) _sourcesRow(m),
            if (!m.me && m.liveMiss)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: const Color(0xFF2A2416),
                    borderRadius: BorderRadius.circular(10)),
                child: const Text(
                    'الإجابة دي من معلومات آيريس نفسها، مش من بحث لحظي في النت. لو محتاج سعر أو حالة النهارده، اسأل تاني بصيغة فيها "سعر".',
                    key: Key('live_miss'),
                    style: TextStyle(color: Color(0xFFE6C77A), fontSize: 12.5)),
              ),
            if (!m.me && m.limited)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: const Color(0xFF2A2416),
                    borderRadius: BorderRadius.circular(10)),
                child: const Text(
                    'حد البحث اليومي خلص، فالمعلومة دي ممكن تكون قديمة. جرّب بكرة.',
                    style: TextStyle(color: Color(0xFFE6C77A), fontSize: 12.5)),
              ),
            if (m.me)
              Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Ticks(m.status)),
          ]),
    );
    final bubR = m.react == null
        ? bub
        : Stack(clipBehavior: Clip.none, children: [
            bub,
            Positioned(
              bottom: -2,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12)),
                child: Text(m.react!, style: const TextStyle(fontSize: 14)),
              ),
            ),
          ]);
    if (m.me) return Align(alignment: Alignment.centerRight, child: bubR);
    // رد آيرس: أيقونة سماعة جنب الفقاعة في الناحية الفاضية، بتقرا الرد بصوت عالي
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            Flexible(child: bubR),
            if (_showSpeaker(m)) const SizedBox(width: 8),
            if (_showSpeaker(m))
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _deep
                  ? () => _note('الصوت متوقف وإنت في Deep Search، الرد نص بس')
                  : () => _speak(m),
              child: Opacity(
                opacity: _deep ? .35 : 1,
                child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _speaking == m
                        ? kIrisAccent.withOpacity(.18)
                        : Colors.transparent,
                    border: Border.all(
                        color: _speaking == m ? kIrisAccent : Colors.white38,
                        width: 1.2)),
                child: Icon(
                    _speaking == m
                        ? Icons.stop_rounded
                        : Icons.volume_up_rounded,
                    size: 16,
                    color: _speaking == m ? kIrisAccent : Colors.white60),
              )),
            ),
          ]),
    );
  }

  // رسالة صوتية: فقاعة صغيرة، وزرار CC جنبها في الناحية الفاضية، والنص بيظهر تحتها
  Widget _voiceBubble(_Msg m) {
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                GestureDetector(
                  onTap: () {
                    setState(() => m.showText = !m.showText);
                    if (m.showText) _transcribe(m);
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: m.showText
                            ? kIrisAccent.withOpacity(.18)
                            : Colors.transparent,
                        border: Border.all(
                            color: m.showText ? kIrisAccent : Colors.white38,
                            width: 1.2)),
                    child: Text('CC',
                        style: TextStyle(
                            color: m.showText ? kIrisAccent : Colors.white60,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            height: 1.1)),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 5, 12, 4),
                  decoration: BoxDecoration(
                      color: kIrisAccent.withOpacity(.22),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kIrisAccent.withOpacity(.5))),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _voiceBars(m.voiceSec!,
                            playing: _playing == m,
                            onPlay: () => _togglePlay(m)),
                        Ticks(m.status),
                      ]),
                ),
              ]),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topRight,
                child: m.showText
                    ? Container(
                        margin: const EdgeInsets.only(top: 6),
                        constraints: const BoxConstraints(maxWidth: 280),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: _card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white12)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                  m.transcribing
                                      ? 'بحوّل الكلام لنص...'
                                      : (m.transcript ?? kNoTranscript),
                                  style: TextStyle(
                                      color: m.transcript != null
                                          ? Colors.white
                                          : Colors.white60,
                                      fontSize: 13,
                                      height: 1.5)),
                              if (m.transcript != null) ...[
                                const SizedBox(height: 8),
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Text('التفريغ صح؟',
                                      style: TextStyle(
                                          color: Colors.white38, fontSize: 11)),
                                  const SizedBox(width: 8),
                                  for (final o in const [
                                    [true, 'صح'],
                                    [false, 'فيه غلط']
                                  ])
                                    GestureDetector(
                                      onTap: () => setState(
                                          () => m.transcriptOk = o[0] as bool),
                                      child: Container(
                                        margin: const EdgeInsets.only(left: 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                                color: m.transcriptOk == o[0]
                                                    ? kIrisAccent
                                                    : Colors.white24)),
                                        child: Text(o[1] as String,
                                            style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 11.5)),
                                      ),
                                    ),
                                ]),
                              ],
                            ]),
                      )
                    : const SizedBox.shrink(),
              ),
            ]),
      ),
    );
  }

  Widget _liveBody() {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, __) {
        final t = _pulse.value;
        return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 190 + 14 * math.sin(t * 2 * math.pi),
            height: 190 + 14 * math.sin(t * 2 * math.pi),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  kIrisAccent.withOpacity(.35),
                  kIrisAccent.withOpacity(.05),
                  Colors.transparent
                ]),
                border: Border.all(color: kIrisAccent.withOpacity(.25))),
            child: Container(
                width: 120,
                height: 120,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _card,
                    border: Border.all(color: kIrisAccent, width: 2),
                    boxShadow: [
                      BoxShadow(
                          color: kIrisAccent.withOpacity(.5), blurRadius: 30)
                    ]),
                child: const IrisLogo(size: 72)),
          ),
          const SizedBox(height: 26),
          SizedBox(
            height: 80,
            child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (var i = 0; i < 14; i++)
                    Container(
                        width: 6,
                        height: 14 +
                            52 *
                                (0.5 + 0.5 * math.sin(t * 2 * math.pi + i * .8))
                                    .abs(),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                            color: Color.lerp(
                                kIrisAccent, const Color(0xFFB57BEE), i / 14),
                            borderRadius: BorderRadius.circular(3))),
                ]),
          ),
          const SizedBox(height: 18),
          Text('بسمعك يا $_name...',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('الوضع المباشر شكل فقط حالياً، السيرفر لسه متوصلش',
              style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          const SizedBox(height: 4),
          Text(
              '${_liveSec ~/ 60}:${(_liveSec % 60).toString().padLeft(2, '0')}',
              style:
                  const TextStyle(color: _live, fontWeight: FontWeight.w800)),
        ]);
      },
    );
  }

  // اللوجو في نص الشات: باهت جداً قبل أول رسالة وبيلف في الخلفية؛
  // أول ما التطبيق يفتح بيلف بسرعة وبيكبر شوية وبعدين يهدى
  Widget _bgLogo(bool dim) {
    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: Listenable.merge([_spin, _enter]),
          builder: (_, __) {
            final e = Curves.easeOutCubic.transform(_enter.value);
            final angle = 2 * math.pi * (_spin.value + 1.4 * (1 - e));
            final scale = 0.8 + 0.25 * e;
            return Opacity(
              opacity: (dim ? 0.13 : 0.06) + 0.0 * e,
              child: Transform.scale(
                  scale: scale,
                  child: Transform.rotate(
                      angle: angle, child: const IrisLogo(size: 230))),
            );
          },
        ),
      ),
    );
  }

  // شريط الموديلات في نص الشريط العلوي: اختيار مباشر
  Widget _modeBar() {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final m in IrisMode.values)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() {
                _mode = m;
                _autoPick = null;
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                    color: _chipFilled(m) ? kIrisAccent : Colors.transparent,
                    borderRadius: BorderRadius.circular(15),
                    border: (_mode == IrisMode.auto && m == IrisMode.auto)
                        ? Border.all(color: kIrisAccent, width: 1.4)
                        : null),
                child: Text(_modeInfo[m]![0],
                    style: TextStyle(
                        color: _chipFilled(m)
                            ? Colors.black
                            : ((_mode == IrisMode.auto && m == IrisMode.auto)
                                ? kIrisAccent
                                : Colors.white60),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _modeButton() {
    return GestureDetector(
      onTap: _toggleMenu,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kIrisAccent.withOpacity(.45))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('التخصيص',
              style: TextStyle(color: Colors.white54, fontSize: 11.5)),
          const SizedBox(width: 7),
          Text(_modeInfo[_mode]![0],
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800)),
          const SizedBox(width: 4),
          AnimatedBuilder(
            animation: _menuC,
            builder: (_, __) => Transform.rotate(
                angle: math.pi * Curves.easeInOutCubic.transform(_menuC.value),
                child: const Icon(Icons.keyboard_arrow_down_rounded,
                    color: kIrisAccent, size: 20)),
          ),
        ]),
      ),
    );
  }

  Widget _modeMenu() {
    return AnimatedBuilder(
      animation: _menuC,
      builder: (_, __) {
        final t = Curves.easeOutCubic.transform(_menuC.value);
        if (_menuC.value == 0) return const SizedBox.shrink();
        return Positioned(
          top: 56,
          left: 14,
          child: Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, -10 * (1 - t)),
              child: Transform.scale(
                scale: 0.94 + 0.06 * t,
                alignment: Alignment.topLeft,
                child: Container(
                  width: 250,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                      color: const Color(0xFF0E151D),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: kIrisAccent.withOpacity(.35)),
                      boxShadow: [
                        BoxShadow(
                            color: kIrisAccent.withOpacity(.14 * t),
                            blurRadius: 28)
                      ]),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < IrisMode.values.length; i++)
                      Opacity(
                        opacity: Interval(0.1 + i * 0.12, 0.6 + i * 0.12,
                                curve: Curves.easeOut)
                            .transform(_menuC.value),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() => _mode = IrisMode.values[i]);
                            _toggleMenu();
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                                color: _mode == IrisMode.values[i]
                                    ? kIrisAccent.withOpacity(.14)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12)),
                            child: Row(children: [
                              Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(_modeInfo[IrisMode.values[i]]![0],
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14)),
                                      const SizedBox(height: 2),
                                      Text(_modeInfo[IrisMode.values[i]]![1],
                                          style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 11.5)),
                                    ]),
                              ),
                              if (_mode == IrisMode.values[i])
                                const Icon(Icons.check_rounded,
                                    color: kIrisAccent, size: 20),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _inputRow() {
    if (_rec) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: Row(children: [
          GestureDetector(
              onTap: () => _stopRec(send: false),
              child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                      color: _card,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24)),
                  child:
                      const Icon(Icons.delete_outline, color: Colors.white70))),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(color: _live.withOpacity(.6))),
              child: AnimatedBuilder(
                animation: _wave,
                builder: (_, __) => Row(children: [
                  Icon(Icons.circle,
                      color: _live.withOpacity(.4 +
                          .6 *
                              (0.5 +
                                  0.5 * math.sin(_wave.value * 2 * math.pi))),
                      size: 11),
                  const SizedBox(width: 8),
                  Text(
                      '${_recSec ~/ 60}:${(_recSec % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (var i = 0; i < 26; i++)
                            Container(
                                width: 3,
                                height: 6 +
                                    20 *
                                        (0.5 +
                                                0.5 *
                                                    math.sin(_wave.value *
                                                            2 *
                                                            math.pi +
                                                        i * .7))
                                            .abs(),
                                decoration: BoxDecoration(
                                    color: kIrisAccent,
                                    borderRadius: BorderRadius.circular(2))),
                        ]),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
              onTap: () => _stopRec(send: true),
              child: Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(
                      color: kIrisAccent, shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_upward, color: Colors.black))),
        ]),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (_replyTo != null) _replyBar(),
      if (_deep) _deepPill(),
      if (_imgMode) _imagePill(),
      if (_att != null) _attachChip(),
      if (!_liveOn)
        SuggestionStrip(
            chips: _chips,
            onTap: (t) {
              _ctrl.text = t;
              _send();
            }),
      (_imgMode && _imgLeft <= 0) ? _imgLimitBar() : _inputBarRow(),
    ]);
  }

  Widget _inputBarRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      child: Row(children: [
        Expanded(
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(25),
                border: Border.all(
                    color: kIrisAccent.withOpacity(_liveOn ? .15 : .4))),
            child: Row(children: [
              GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _liveOn ? null : _plusMenu,
                  child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(Icons.add_circle_outline_rounded,
                          size: 26,
                          color: _liveOn ? Colors.white24 : kIrisAccent))),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  enabled: !_liveOn,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText:
                          _liveOn ? 'الكتابة متوقفة وقت Live' : 'اكتب هنا...',
                      hintStyle: const TextStyle(color: Colors.white38)),
                  onSubmitted: (_) => _send(),
                ),
              ),
              GestureDetector(
                  onTap: _liveOn ? null : _send,
                  child: Icon(Icons.arrow_upward,
                      color: _liveOn ? Colors.white24 : kIrisAccent)),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _liveOn ? null : _startRec,
          child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                  color: _card,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: kIrisAccent.withOpacity(_liveOn ? .15 : .6))),
              child: Icon(Icons.mic_none_rounded,
                  color: _liveOn ? Colors.white24 : kIrisAccent, size: 24)),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _toggleLive,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              gradient: _liveOn
                  ? const LinearGradient(
                      colors: [Color(0xFFFF5C7A), Color(0xFFFF9F4A)])
                  : null,
              color: _liveOn ? null : _card,
              borderRadius: BorderRadius.circular(25),
              border: Border.all(
                  color: _liveOn
                      ? Colors.transparent
                      : kIrisAccent.withOpacity(.6)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_liveOn ? Icons.stop_rounded : Icons.graphic_eq,
                  color: _liveOn ? Colors.white : kIrisAccent, size: 22),
              const SizedBox(width: 6),
              Text(_liveOn ? 'إنهاء' : 'Live',
                  style: TextStyle(
                      color: _liveOn ? Colors.white : kIrisAccent,
                      fontWeight: FontWeight.w900,
                      fontSize: 15)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _greeting() => const SizedBox.expand();

  @override
  Widget build(BuildContext context) {
    final empty = _msgs.isEmpty && !_liveOn;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: _bg,
        drawerEdgeDragWidth: 56,
        drawer: Drawer(
          backgroundColor: const Color(0xFF0B1118),
          width: 320,
          child: SafeArea(
              child: SingleChildScrollView(child: MenuV5(onSelect: _onMenu, admin: AuthService().isAdmin()))),
        ),
        body: SafeArea(
          child: Stack(children: [
            Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Row(children: [
                  StaggerIn(
                    index: 0,
                    fromTop: true,
                    stepMs: 90,
                    child: GestureDetector(
                        onTap: () => _scaffoldKey.currentState?.openDrawer(),
                        child: const Icon(Icons.menu, color: Colors.white70)),
                  ),
                  const SizedBox(width: 10),
                  const StaggerIn(
                    index: 1,
                    fromTop: true,
                    stepMs: 90,
                    child: Text('IRIS',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3)),
                  ),
                  const SizedBox(width: 6),
                  IrisFaceView(
                      size: 44,
                      useVoice: true,
                      emotion: _phase != ''
                          ? IrisEmotion.thinking
                          : (_speaking != null
                              ? irisEmotionFor(_speaking!.text)
                              : _emo)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: StaggerIn(
                      index: 2,
                      fromTop: true,
                      stepMs: 90,
                      child: Center(
                      child: _liveOn
                          ? Row(mainAxisSize: MainAxisSize.min, children: const [
                              Icon(Icons.circle, color: _live, size: 10),
                              SizedBox(width: 5),
                              Text('مباشر',
                                  style: TextStyle(
                                      color: _live,
                                      fontWeight: FontWeight.w800))
                            ])
                          : _modeBar(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StaggerIn(
                      index: 3,
                      fromTop: true,
                      stepMs: 90,
                      child: AccountAvatar(size: 34, name: widget.name)),
                ]),
              ),
              const Divider(color: Colors.white12),
              if (!_liveOn) const GoldCard(),
              Expanded(
                child: _liveOn
                    ? LiveView(onClose: _toggleLive, name: _name)
                    : Stack(children: [
                        _bgLogo(empty),
                        if (empty)
                          _greeting()
                        else
                          ListView(
                            controller: _scroll,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            children: [
                              for (final m in _msgs) _bubble(m),
                              if (_phase == 'thinking')
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: ThinkingChip(anim: _think)),
                              if (_phase == 'web')
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: SearchingChip(anim: _think)),
                            ],
                          ),
                        if (_fpOffer) _fpOfferCard(),
                        const Positioned(top: 8, left: 12, right: 12, child: UpdateCard()),
                      ]),
              ),
              _inputRow(),
              const Padding(
                padding: EdgeInsets.only(bottom: 4, top: 2),
                child: Text(
                  'تنويه: أيريس ذكاء اصطناعي، وممكن يغلط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 9.5),
                ),
              ),
            ]),
            if (_menuOpen)
              Positioned.fill(
                  child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleMenu)),
            _modeMenu(),
          ]),
        ),
      ),
    );
  }
}

// ريلز فيديو: ٣ صفوف مدمجة بأيقونات متحركة
class ReelsPage extends StatefulWidget {
  const ReelsPage({super.key});
  @override
  State<ReelsPage> createState() => _ReelsPageState();
}

class _ReelsPageState extends State<ReelsPage> with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward();
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..repeat();
  @override
  void dispose() {
    _enter.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(children: [
                GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.arrow_forward_ios,
                        color: Colors.white70, size: 20)),
                const SizedBox(width: 10),
                const Expanded(
                    child: Text('ريلز فيديو',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w800))),
                const IrisLogo(size: 32),
              ]),
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: Listenable.merge([_enter, _loop]),
                builder: (_, __) => ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      for (var i = 0; i < 3; i++)
                        GestureDetector(
                            onTap: () => _soon(context, 'توليد الفيديو'),
                            child: reelCard(i, _enter.value, _loop.value)),
                    ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ريلز إعلاني (مدفوع): واجهة فقط
class PromoPage extends StatefulWidget {
  final String country;
  const PromoPage({super.key, required this.country});
  @override
  State<PromoPage> createState() => _PromoPageState();
}

class _PromoPageState extends State<PromoPage> {
  int _mode = 0;
  int _images = 0;
  int _idx = 2;
  final _txt = TextEditingController();
  static const _secs = [5, 10, 15, 20, 25, 30];
  late final FixedExtentScrollController _wheel =
      FixedExtentScrollController(initialItem: 2);

  @override
  void dispose() {
    _txt.dispose();
    _wheel.dispose();
    super.dispose();
  }

  Widget _seg(String t, int m) {
    final sel = _mode == m;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _mode = m),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: sel ? kIrisAccent.withOpacity(.22) : _card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: sel ? kIrisAccent : Colors.white12,
                  width: sel ? 1.8 : 1)),
          child: Text(t,
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                  fontSize: 13.5)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ai = _mode == 1;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: ListView(children: [
              Row(children: [
                GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.arrow_forward_ios,
                        color: Colors.white70, size: 20)),
                const SizedBox(width: 10),
                const Text('ريلز إعلاني',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                        color: _gold.withOpacity(.16),
                        border: Border.all(color: _gold),
                        borderRadius: BorderRadius.circular(10)),
                    child: const Text('مدفوع',
                        style: TextStyle(
                            color: _gold,
                            fontSize: 12,
                            fontWeight: FontWeight.w800))),
                const Spacer(),
                const IrisLogo(size: 32),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                _seg('أكتب السكريبت بنفسي', 0),
                const SizedBox(width: 10),
                _seg('آيرس يكتبه من المنتج', 1)
              ]),
              const SizedBox(height: 14),
              Text(ai ? 'اسم المنتج ووصفه' : 'السكريبت',
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: kIrisAccent.withOpacity(.5))),
                child: TextField(
                  controller: _txt,
                  maxLines: 4,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14.5, height: 1.6),
                  decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: ai
                          ? 'مثال: عسل سدر طبيعي، عبوة ٥٠٠ جم'
                          : 'اكتب كلام الإعلان هنا...',
                      hintStyle: const TextStyle(color: Colors.white38)),
                ),
              ),
              if (ai)
                const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('آيرس هيكتب السكريبت ويعرضه عليك قبل التوليد',
                        style: TextStyle(color: Colors.white54, fontSize: 12))),
              const SizedBox(height: 10),
              Row(children: [
                GestureDetector(
                  onTap: () =>
                      setState(() => _images = (_images + 1).clamp(0, 4)),
                  child: Container(
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                        color: _card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kIrisAccent.withOpacity(.6))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                              color: kIrisAccent.withOpacity(.2),
                              borderRadius: BorderRadius.circular(9)),
                          child: const Icon(Icons.add_photo_alternate_outlined,
                              color: kIrisAccent, size: 20)),
                      const SizedBox(width: 10),
                      Text(ai ? 'أضف صورة المنتج' : 'أضف صورة',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
                const SizedBox(width: 10),
                for (var i = 0; i < _images; i++)
                  GestureDetector(
                    onTap: () => setState(() => _images--),
                    child: Container(
                        width: 54,
                        height: 54,
                        margin: const EdgeInsetsDirectional.only(end: 8),
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: LinearGradient(colors: [
                              i.isEven
                                  ? const Color(0xFFE08E45)
                                  : const Color(0xFF6FB1E4),
                              Colors.black26
                            ]),
                            border: Border.all(color: Colors.white24)),
                        child: const Align(
                            alignment: Alignment.topLeft,
                            child: Padding(
                                padding: EdgeInsets.all(3),
                                child: Icon(Icons.cancel,
                                    color: Colors.white70, size: 15)))),
                  ),
              ]),
              const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                      'رفع الصور شكل فقط حالياً (مفيش اختيار صورة حقيقي)',
                      style: TextStyle(color: Colors.white30, fontSize: 11))),
              const SizedBox(height: 10),
              const Text('مدة الفيديو',
                  style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Container(
                height: 132,
                decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12)),
                child: Stack(alignment: Alignment.center, children: [
                  Container(
                      height: 40,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                          color: kIrisAccent.withOpacity(.16),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: kIrisAccent.withOpacity(.6)))),
                  ListWheelScrollView.useDelegate(
                    controller: _wheel,
                    itemExtent: 40,
                    diameterRatio: 1.5,
                    perspective: .004,
                    physics: const FixedExtentScrollPhysics(),
                    onSelectedItemChanged: (i) => setState(() => _idx = i),
                    childDelegate: ListWheelChildListDelegate(children: [
                      for (var i = 0; i < _secs.length; i++)
                        Center(
                            child: Text('${_secs[i]} ثانية',
                                style: TextStyle(
                                    color: i == _idx
                                        ? Colors.white
                                        : Colors.white38,
                                    fontSize: i == _idx ? 22 : 17,
                                    fontWeight: i == _idx
                                        ? FontWeight.w800
                                        : FontWeight.w500))),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 22),
              GestureDetector(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => PayPage(country: widget.country))),
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(color: _gold, width: 1.5),
                      color: _gold.withOpacity(.12)),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.lock_outline, color: _gold, size: 18),
                        SizedBox(width: 8),
                        Text('ادفع لصناعة الاعلان الخاص بك',
                            style: TextStyle(
                                color: _gold,
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5))
                      ]),
                ),
              ),
              const SizedBox(height: 8),
              const Center(
                  child: Text('الإعلان بيتصنع بعد الدفع بس',
                      style: TextStyle(color: Colors.white30, fontSize: 11))),
            ]),
          ),
        ),
      ),
    );
  }
}

// الدفع: طرق الدفع حسب الدولة. واجهة فقط، مفيش دفع حقيقي
class PayPage extends StatefulWidget {
  final String country;
  const PayPage({super.key, required this.country});
  @override
  State<PayPage> createState() => _PayPageState();
}

class _PayPageState extends State<PayPage> {
  int _step = 0;
  @override
  Widget build(BuildContext context) {
    return PayFrame(
      step: _step,
      egypt: widget.country == 'EG',
      onBack: () =>
          _step == 0 ? Navigator.pop(context) : setState(() => _step--),
      onNext: () {
        if (_step < 2) {
          setState(() => _step++);
        } else {
          Navigator.of(context).popUntil((r) => r.isFirst);
        }
      },
    );
  }
}

// الساعة الذكية: واجهة فقط، بيانات تجريبية
class WatchFlowPage extends StatefulWidget {
  const WatchFlowPage({super.key});
  @override
  State<WatchFlowPage> createState() => _WatchFlowPageState();
}

class _WatchFlowPageState extends State<WatchFlowPage> {
  // الوضع الرياضي: شاشة "قريباً" بس في النسخة دي
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF05070D),
        body: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Image.asset('assets/logo.png', width: 84, height: 84),
                    const SizedBox(height: 28),
                    const Text('الوضع الرياضي',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w900)),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 8),
                      decoration: BoxDecoration(
                          border: Border.all(
                              color: const Color(0xFF9DB9CE), width: 1.5),
                          borderRadius: BorderRadius.circular(22)),
                      child: const Text('قريباً',
                          style: TextStyle(
                              color: Color(0xFF9DB9CE),
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 20),
                    const Text('تمارين ومتابعة وتغذية وجري ومدرب خاص. شغالين عليه.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white54, fontSize: 14, height: 1.7)),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}


/// كارت سعر الدهب في البيت: بياخد نفس بيانات الشات من غير أي مصدر جديد.
class GoldCard extends StatefulWidget {
  const GoldCard({super.key});
  @override
  State<GoldCard> createState() => _GoldCardState();
}

class _GoldCardState extends State<GoldCard> {
  String _text = '';
  String _date = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await http
          .post(
            Uri.parse('$kChatEndpoint/chat'),
            headers: {
              'Content-Type': 'application/json',
              if (kAppToken.isNotEmpty) 'X-IRIS-Token': kAppToken,
            },
            body: jsonEncode({
              'messages': [
                {'role': 'user', 'content': 'بكام جرام الدهب النهارده في مصر'}
              ],
              'tz': 'Africa/Cairo',
              'fmt': 2,
              'no_cache': true,
            }),
          )
          .timeout(const Duration(seconds: 30));
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final t = (j['text'] ?? '').toString().trim();
      final d = DateTime.now();
      if (!mounted) return;
      setState(() {
        _text = t;
        _date = '${d.day}/${d.month}/${d.year}';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _text = '';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _busy
        ? 'بيجيب السعر…'
        : (_text.isEmpty ? 'مش لاقي السعر دلوقتي' : _text);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1620),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFC857).withOpacity(.35)),
      ),
      child: Row(children: [
        GestureDetector(
          onTap: _load,
          child: const Icon(Icons.refresh, size: 18, color: Color(0xFFFFC857)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Text('سعر الدهب النهارده',
                    style: TextStyle(
                        color: Color(0xFFFFC857),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800)),
                if (_date.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(_date,
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 10)),
                ],
              ]),
              const SizedBox(height: 2),
              Text(
                body,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontSize: 12, height: 1.35),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

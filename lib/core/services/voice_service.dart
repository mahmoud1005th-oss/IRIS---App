import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'chat_service.dart' show kChatEndpoint, kAppToken;
import 'emotion.dart';

// أصوات آيرس العصبية (Gemini TTS عن طريق الـ Worker). لو السيرفر مشغول أو مفيش نت
// التطبيق بيرجع تلقائي لصوت الموبايل.
class IrisVoiceInfo {
  final String id; // اسم الصوت عند Gemini
  final String label; // الاسم بالعربي
  final bool female;
  final String desc;
  const IrisVoiceInfo(this.id, this.label, this.female, this.desc);
}

const List<IrisVoiceInfo> kIrisVoices = [
  IrisVoiceInfo('Charon', 'شارون', false, 'ذكر، هادي ومتزن'),
  IrisVoiceInfo('Orus', 'أوروس', false, 'ذكر، قوي وواثق'),
  IrisVoiceInfo('Fenrir', 'فينرير', false, 'ذكر، حماسي'),
  IrisVoiceInfo('Puck', 'باك', false, 'ذكر، خفيف ومرح'),
  IrisVoiceInfo('Achird', 'أكيرد', false, 'ذكر، ودود'),
  IrisVoiceInfo('Zubenelgenubi', 'زوبن', false, 'ذكر، عادي وطبيعي'),
  IrisVoiceInfo('Sulafat', 'سلافات', true, 'أنثى، دافئة'),
  IrisVoiceInfo('Aoede', 'أويدي', true, 'أنثى، رايقة'),
];

const String kVoicePrefKey = 'iris_voice';
const String _style = kBaseStyle;
const String kVoiceDemo =
    'أهلاً يا صاحبي، أنا IRIS، وده صوتي. قول لي أنا أساعدك في إيه النهارده.';

class VoiceService {
  static String? lastError;

  static Future<String> selected({String gender = 'male'}) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final v = sp.getString(kVoicePrefKey);
      if (v != null && kIrisVoices.any((x) => x.id == v)) return v;
    } catch (_) {}
    return gender == 'female' ? 'Sulafat' : 'Charon';
  }

  static Future<void> select(String id) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(kVoicePrefKey, id);
  }

  // نص عادي للنطق: من غير ماركداون ولا إيموجي ولا جداول
  static String plain(String t) {
    var s = t
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'https?://\S+'), ' ')
        .replaceAll(RegExp(r'^.*\|.*\|.*$', multiLine: true), ' ') // صفوف الجداول مش بتتقرا
        .replaceAll(RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?\s*$', multiLine: true), ' ')
        .replaceAll(RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$', multiLine: true), ' ')
        .replaceAll(RegExp(r'^\s*#{1,6}\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*•]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'[*#`_>~]+'), '')
        .replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]', unicode: true), '')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n\s*\n+'), '\n')
        .trim();
    // طبقة اللهجة: بتتطبق على اللي بيتقال بصوت بس
    return Dialect.toEgyptian(s);
  }

  static const int kMaxNeural = 450;

  // أول جزء من الرد بيتقطع عند آخر نهاية جملة أو سطر (مش في نص الكلمة)
  static ({String text, bool cut}) prepare(String t) {
    var s = plain(t).replaceAll('\n', '. ').replaceAll(RegExp(r'\.\s*\.'), '.').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length <= kMaxNeural) return (text: s, cut: false);
    var head = s.substring(0, kMaxNeural);
    var i = head.lastIndexOf(RegExp(r'[.!?؟]'));
    if (i < 80) i = head.lastIndexOf(RegExp(r'[،,؛;:]'));
    if (i < 80) i = head.lastIndexOf(' ');
    if (i < 80) i = kMaxNeural - 1;
    return (text: head.substring(0, i + 1).trim(), cut: true);
  }

  // مغلف الصوت: RMS كل 40 مللي ثانية (من 0 إلى 1) من ملف wav (16 بت). فاضي لو الصيغة غير مفهومة.
  static Future<List<double>> envelope(String path) async {
    try {
      final b = await File(path).readAsBytes();
      if (b.length < 48) return const [];
      final bd = ByteData.sublistView(b);
      if (String.fromCharCodes(b.sublist(0, 4)) != 'RIFF' || String.fromCharCodes(b.sublist(8, 12)) != 'WAVE') return const [];
      var pos = 12, ch = 1, rate = 24000, bits = 16, dataAt = -1, dataLen = 0;
      while (pos + 8 <= b.length) {
        final id = String.fromCharCodes(b.sublist(pos, pos + 4));
        var sz = bd.getUint32(pos + 4, Endian.little);
        if (id == 'fmt ') {
          ch = bd.getUint16(pos + 10, Endian.little);
          rate = bd.getUint32(pos + 12, Endian.little);
          bits = bd.getUint16(pos + 22, Endian.little);
        } else if (id == 'data') {
          dataAt = pos + 8;
          dataLen = math.min(sz, b.length - dataAt);
          break;
        }
        pos += 8 + sz + (sz & 1);
      }
      if (dataAt < 0 || bits != 16 || ch < 1) return const [];
      final frame = ch * 2;
      final win = (rate * 0.04).round() * frame;
      final out = <double>[];
      for (var o = 0; o + win <= dataLen; o += win) {
        var sum = 0.0;
        var n = 0;
        for (var k = 0; k < win; k += frame * 4) {
          final v = bd.getInt16(dataAt + o + k, Endian.little) / 32768.0;
          sum += v * v;
          n++;
        }
        out.add(n == 0 ? 0.0 : math.sqrt(sum / n));
      }
      if (out.isEmpty) return const [];
      final sorted = [...out]..sort();
      final ref = sorted[(sorted.length * 0.95).floor().clamp(0, sorted.length - 1)];
      if (ref < 0.005) return const [];
      final res = <double>[];
      var prev = 0.0;
      for (final v in out) {
        var x = (v / ref).clamp(0.0, 1.0);
        if (x < 0.10) x = 0;
        x = prev * 0.35 + x * 0.65;
        prev = x;
        res.add(x);
      }
      return res;
    } catch (_) {
      return const [];
    }
  }

  // بيرجع مسار ملف wav، أو null لو فشل (والسبب في lastError)
  static Future<String?> synth(String text,
      {String gender = 'male',
      String? voice,
      bool raw = false,
      IrisEmotion emotion = IrisEmotion.neutral}) async {
    lastError = null;
    try {
      final v = voice ?? await selected(gender: gender);
      final clean = raw ? text : prepare(text).text;
      if (clean.isEmpty) {
        lastError = 'empty';
        return null;
      }
      final dir = await getTemporaryDirectory();
      final style = kEmotionVoice[emotion]!.style;
      final key = (v + style + clean).hashCode.toUnsigned(32).toRadixString(16);
      final f = File('${dir.path}/iris_voice_${v}_$key.wav');
      if (await f.exists() && await f.length() > 2000) return f.path;
      final body = jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'x'}
        ],
        'speak': {'text': clean, 'voice': v, 'style': style},
      });
      http.Response? res;
      for (final useJwt in [true, false]) {
        String? jwt;
        if (useJwt) {
          try {
            jwt = Supabase.instance.client.auth.currentSession?.accessToken;
          } catch (_) {}
          if (jwt == null) continue;
        }
        final headers = {'Content-Type': 'application/json'};
        if (jwt != null) {
          headers['Authorization'] = 'Bearer $jwt';
        } else if (kAppToken.isNotEmpty) {
          headers['X-IRIS-Token'] = kAppToken;
        }
        res = await http
            .post(Uri.parse(kChatEndpoint), headers: headers, body: body)
            .timeout(const Duration(seconds: 50));
        if (res.statusCode != 401) break;
      }
      if (res == null || res.statusCode != 200) {
        lastError = 'http_${res?.statusCode}';
        return null;
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
      final b64 = j['b64'];
      if (b64 is! String || b64.isEmpty) {
        lastError = 'busy';
        return null;
      }
      await f.writeAsBytes(base64Decode(b64));
      return f.path;
    } on SocketException {
      lastError = 'offline';
      return null;
    } catch (_) {
      lastError = 'error';
      return null;
    }
  }
}

/// طبقة اللهجة: بتحوّل الكلمات الفصحى اللي بتفلت من الموديل لمصري قبل ما تتقال بصوت.
/// مش بتحاول تكتب لهجة من أول وجديد، بس بتصلّح اللي الصوت بينطقه غلط أو بيبان فصحى،
/// وبتحط گ مكان ق في الكلمات اللي هو بينطقها كده فعلاً.
class Dialect {
  /// كلمات فصحى بتتقال في مصر بشكل تاني. القايمة مقصورة على اللي معناه مايتغيرش.
  static const Map<String, String> words = {
    'ماذا': 'إيه',
    'لماذا': 'ليه',
    'كيف': 'إزاي',
    'أين': 'فين',
    'متى': 'إمتى',
    'هذا': 'ده',
    'هذه': 'دي',
    'هؤلاء': 'دول',
    'ذلك': 'ده',
    'تلك': 'دي',
    'الآن': 'دلوقتي',
    'أيضا': 'كمان',
    'لكن': 'بس',
    'لكنه': 'بس',
    'لكنها': 'بس',
    'لكنهم': 'بس',
    'فقط': 'بس',
    'جدا': 'خالص',
    'كثيرا': 'كتير',
    'قليلا': 'شوية',
    'شيء': 'حاجة',
    'أشياء': 'حاجات',
    'ليس': 'مش',
    'ليست': 'مش',
    'نحن': 'إحنا',
    'أنت': 'إنت',
    'الذي': 'اللي',
    'التي': 'اللي',
    'الذين': 'اللي',
    'عندما': 'لما',
    'يجب': 'لازم',
    'يوجد': 'فيه',
    'ثم': 'بعدين',
    'قال': 'گال',
    'قالت': 'گالت',
    'قلت': 'گلت',
    'أقول': 'أگول',
    'نقول': 'نگول',
    'تقل': 'تگل',
    'يقل': 'يگل',
    'قلب': 'گلب',
    'قوي': 'گوي',
    'قوية': 'گوية',
    'قدام': 'گدام',
    'قبل': 'گبل',
  };

  static bool _isArabic(String ch) {
    final c = ch.codeUnitAt(0);
    return c >= 0x0600 && c <= 0x06FF;
  }

  /// بتمشي كلمة كلمة: أي كلمة في القايمة بتتبدل، وأي كلمة تانية بتفضل زي ما هي.
  static String toEgyptian(String s) {
    if (s.isEmpty) return s;
    final out = StringBuffer();
    final word = StringBuffer();
    String conv(String w) {
      final direct = words[w];
      if (direct != null) return direct;
      // و + كلمة في القايمة: "وهذا" -> "وده"
      if (w.length > 2 && w.startsWith('و')) {
        final rest = words[w.substring(1)];
        if (rest != null) return 'و$rest';
      }
      return w;
    }

    void flush() {
      if (word.isEmpty) return;
      out.write(conv(word.toString()));
      word.clear();
    }

    for (final ch in s.split('')) {
      if (_isArabic(ch)) {
        word.write(ch);
      } else {
        flush();
        out.write(ch);
      }
    }
    flush();
    return out.toString();
  }
}

import 'dart:convert';
import 'dart:io';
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
    return s;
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

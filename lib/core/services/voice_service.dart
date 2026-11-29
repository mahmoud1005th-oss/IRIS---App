import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'chat_service.dart' show kChatEndpoint, kAppToken;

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
const String _style =
    'بلهجة مصرية عامية طبيعية، بصوت دافئ وودود وهادي، زي صاحب بيتكلم مع صاحبه، مش بنبرة أخبار ولا فصحى';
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

  static String _clean(String t) {
    var s = t
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'https?://\S+'), ' ')
        .replaceAll(RegExp(r'[*#`_>|~]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.length > 450) {
      s = s.substring(0, 450);
      final i = s.lastIndexOf(RegExp(r'[.!?؟،\n]'));
      if (i > 200) s = s.substring(0, i + 1);
    }
    return s;
  }

  // بيرجع مسار ملف wav، أو null لو فشل (والسبب في lastError)
  static Future<String?> synth(String text,
      {String gender = 'male', String? voice, bool raw = false}) async {
    lastError = null;
    try {
      final v = voice ?? await selected(gender: gender);
      final clean = raw ? text : _clean(text);
      if (clean.isEmpty) {
        lastError = 'empty';
        return null;
      }
      final dir = await getTemporaryDirectory();
      final key = (v + clean).hashCode.toUnsigned(32).toRadixString(16);
      final f = File('${dir.path}/iris_voice_${v}_$key.wav');
      if (await f.exists() && await f.length() > 2000) return f.path;
      final body = jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'x'}
        ],
        'speak': {'text': clean, 'voice': v, 'style': _style},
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

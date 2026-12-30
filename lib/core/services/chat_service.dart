import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';
import 'live_intent.dart';
import 'phone_control.dart';

// ذكاء آيرس (الرد على الرسائل). نقطة التوصيل للـ Cloudflare Worker.
// لما محمود ينشر الـ Worker: حط رابطه في kChatEndpoint وكلمة السر المشتركة في kAppToken.
// السيرفر يستقبل POST JSON:
// {"messages":[{"role":"user|assistant","content":"..."}], "mode":"auto|flashLite|flash|proLite", "lang":"ar"}
// ويرد JSON: {"text":"..."}
const String kChatEndpoint = 'https://iris-brain.mahmoud1005th.workers.dev'; // فاضي = الذكاء مش متوصل، والتطبيق بيعرض ردود تجريبية
// كلمة سر التطبيق مع السيرفر: بتتحط وقت البناء من سر المستودع IRIS_APP_TOKEN (مش مكتوبة في الكود). فاضي = من غير
const String kAppToken = String.fromEnvironment('IRIS_APP_TOKEN');
// عنوان احتياطي (Supabase Edge Function) لو الشبكة حاجبة workers.dev: التطبيق بيجربه تلقائياً
const String kChatEndpointFallback = 'https://dqvmuemvfngpfjkptvjr.supabase.co/functions/v1/iris-chat'; // فاضي = مفيش احتياطي

class ChatTurn {
  final String role; // user | assistant
  final String text;
  const ChatTurn(this.role, this.text);
}

class ChatSource {
  final String title;
  final String url;
  const ChatSource(this.title, this.url);
  String get host {
    try {
      var h = Uri.parse(url).host;
      if (h.startsWith('www.')) h = h.substring(4);
      return h;
    } catch (_) {
      return url;
    }
  }
}

class ChatResult {
  final String? text;
  final String? error;
  final List<ChatSource> sources;
  final bool searchLimited;
  final bool searched; // السيرفر دوّر في النت فعلاً على السؤال ده
  final String? tier; // lite | flash | pro | deep (من السيرفر)
  const ChatResult.ok(String t,
      {this.sources = const [],
      this.searchLimited = false,
      this.searched = false,
      this.tier})
      : text = t,
        error = null;
  const ChatResult.fail(String e)
      : text = null,
        error = e,
        sources = const [],
        searchLimited = false,
        searched = false,
        tier = null;
  bool get ok => text != null;
}


/// رد جاي من مسار البحث المباشر: بيحمل تاريخ المصدر نفسه، مش تاريخ من دماغ الموديل.
class LiveAnswer {
  final String text;
  final List<ChatSource> sources;
  const LiveAnswer(this.text, this.sources);
}

const _arMonthsFull = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];

String _arDate(String? iso) {
  if (iso == null || iso.length < 10) return '';
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day} ${_arMonthsFull[d.month - 1]} ${d.year}';
}

String _thousands(num v) {
  final whole = v == v.roundToDouble();
  final s = whole ? v.toStringAsFixed(0) : v.toString();
  final parts = s.split('.');
  final digits = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return parts.length > 1 ? '${buf.toString()}.${parts[1]}' : buf.toString();
}

abstract class ChatService {
  bool get connected;
  Future<ChatResult> reply(List<ChatTurn> history,
      {String mode = 'auto', String lang = 'ar', String? name});
}

class PlaceholderChatService implements ChatService {
  const PlaceholderChatService();
  @override
  bool get connected => false;
  @override
  Future<ChatResult> reply(List<ChatTurn> history,
          {String mode = 'auto', String lang = 'ar', String? name}) async =>
      const ChatResult.fail('not_connected');
}

class HttpChatService implements ChatService {
  final String endpoint;
  final String fallbackEndpoint;
  const HttpChatService(this.endpoint, {this.fallbackEndpoint = ''});
  @override
  bool get connected => true;


  /// مسار البحث المباشر: بيرجع السعر بتاع النهارده مع تاريخ المصدر،
  /// أو رفض صريح بدل رقم قديم. بيرجع null لو الشبكة نفسها وقعت.
  Future<LiveAnswer?> _livePrice(String q) async {
    try {
      final headers = {'Content-Type': 'application/json'};
      if (kAppToken.isNotEmpty) headers['X-IRIS-Token'] = kAppToken;
      final res = await http
          .post(Uri.parse('$endpoint/live'),
              headers: headers,
              body: jsonEncode({'q': q, 'kind': 'price'}))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
      final src = j['source'];
      final sources = <ChatSource>[];
      if (src is Map && src['url'] is String) {
        sources.add(ChatSource('${src['name'] ?? ''}', src['url'] as String));
      }
      if (j['ok'] != true) {
        return LiveAnswer(
            'مش لاقي سعر النهارده من مصدر موثوق، ومش هحط رقم من غير تاريخ. '
            'جرّب تاني بعد شوية.',
            sources);
      }
      final label = '${j['label'] ?? ''}'.trim();
      final buy = j['buy'];
      final sell = j['sell'];
      final unit = '${j['unit'] ?? ''}'.trim();
      final asOf = _arDate(j['as_of'] as String?);
      final upd = '${j['source_updated'] ?? ''}'.trim();
      final srcName = '${src is Map ? (src['name'] ?? '') : ''}'.trim();
      final b = StringBuffer();
      b.write(label.isEmpty ? 'السعر' : label);
      b.write(': ');
      final bits = <String>[];
      if (buy is num) bits.add('شراء ${_thousands(buy)}');
      if (sell is num) bits.add('بيع ${_thousands(sell)}');
      b.write(bits.isEmpty ? '—' : bits.join(' · '));
      if (unit.isNotEmpty) b.write(' $unit');
      b.write('\n');
      b.write('بتاريخ $asOf');
      if (upd.isNotEmpty) b.write(' · آخر تحديث من المصدر $upd');
      if (srcName.isNotEmpty) b.write(' · المصدر $srcName');
      return LiveAnswer(b.toString(), sources);
    } catch (_) {
      return null;
    }
  }

  List<String> get _endpoints =>
      [endpoint, if (fallbackEndpoint.isNotEmpty) fallbackEndpoint];

  @override
  Future<ChatResult> reply(List<ChatTurn> history,
      {String mode = 'auto', String lang = 'ar', String? name}) async {
    // بنجرب العنوان الأساسي والاحتياطي بالتناوب، جولتين بفاصل قصير. النماذج المجانية
    // بتتزحم أحياناً، وبعض الشبكات بتحجب عنوان منهم ومش بتشل التاني.
    // سؤال سعر أو عملة: بنسأل مسار البحث المباشر الأول، والرقم لازم ييجي بتاريخه.
    if (history.isNotEmpty) {
      String lastUser = '';
      for (final t in history) {
        if (t.role == 'user') lastUser = t.text;
      }
      // أمر تحكم في الموبايل: «افتح يوتيوب وابحث عن ...» بيتنفذ على الجهاز.
      final phone = await PhoneControl.handle(lastUser);
      if (phone.handled) {
        return ChatResult.ok(phone.reply, sources: const [], searched: false, tier: 'device');
      }
      final li = liveIntent(lastUser);
      if (li != null && li.kind == LiveKind.price) {
        final live = await _livePrice(lastUser);
        if (live != null) {
          return ChatResult.ok(live.text, sources: live.sources, searched: true, tier: 'live');
        }
      }
    }
    String? lastErr;
    for (var round = 0; round < 2; round++) {
      if (round > 0) await Future.delayed(const Duration(seconds: 3));
      for (final ep in _endpoints) {
        final r = await _once(ep, history, mode, lang, name);
        if (r.ok) return r;
        lastErr = r.error;
        // أخطاء إعادة المحاولة مش بتنفع معاها (زي 401) نرجعها على طول
        if (!_retryable(r.error) && r.error != 'offline') return r;
      }
    }
    // كل المحاولات فشلت: فرّق بين "مفيش نت عند المستخدم" و"الشبكة حاجبة السيرفر"
    if (lastErr == 'offline') {
      final hasNet = await _hasInternet();
      return ChatResult.fail(hasNet ? 'server_blocked' : 'offline');
    }
    return ChatResult.fail(lastErr ?? 'error');
  }

  // فحص سريع: هل الجهاز عليه إنترنت أصلاً (نفس فحص أندرويد لأيقونة الواي فاي)
  Future<bool> _hasInternet() async {
    try {
      final res = await http
          .get(Uri.parse('https://www.gstatic.com/generate_204'))
          .timeout(const Duration(seconds: 6));
      return res.statusCode == 204 || res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  bool _retryable(String? e) =>
      e == 'http_502' ||
      e == 'http_503' ||
      e == 'http_429' ||
      e == 'timeout' ||
      e == 'empty';

  Future<ChatResult> _once(String ep, List<ChatTurn> history, String mode,
      String lang, String? name,
      {bool useJwt = true}) async {
    try {
      final headers = {'Content-Type': 'application/json'};
      String? jwt;
      if (useJwt) {
        try {
          jwt = Supabase.instance.client.auth.currentSession?.accessToken;
        } catch (_) {}
      }
      if (jwt != null) {
        headers['Authorization'] = 'Bearer $jwt';
      } else if (kAppToken.isNotEmpty) {
        headers['X-IRIS-Token'] = kAppToken;
      }
      // بوابة Supabase بتطلب مفتاح المشروع العام على العنوان الاحتياطي
      if (ep == kChatEndpointFallback && supabaseAnonKey.isNotEmpty) {
        headers['apikey'] = supabaseAnonKey;
      }
      final res = await http
          .post(Uri.parse(ep),
              headers: headers,
              body: jsonEncode({
                'messages': [
                  for (final t in history) {'role': t.role, 'content': t.text}
                ],
                'mode': mode,
                'fmt': 2, // الرد بتنسيق ماركداون جديد (جداول وعناوين)
                'lang': lang,
                if (name != null && name.trim().isNotEmpty) 'name': name,
              }))
          .timeout(const Duration(seconds: 70));
      if (res.statusCode == 401 && jwt != null) {
        return _once(ep, history, mode, lang, name, useJwt: false);
      }
      if (res.statusCode != 200) return ChatResult.fail('http_${res.statusCode}');
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
      final t = j['text'];
      if (t is! String || t.trim().isEmpty) return const ChatResult.fail('empty');
      final srcs = <ChatSource>[];
      final raw = j['sources'];
      if (raw is List) {
        for (final x in raw) {
          if (x is Map && x['url'] is String) {
            srcs.add(ChatSource('${x['title'] ?? ''}', x['url'] as String));
          }
        }
      }
      return ChatResult.ok(t.trim(),
          sources: srcs,
          searched: j['searched'] == true,
          searchLimited: j['search_limited'] == true,
          tier: j['tier'] is String ? j['tier'] as String : null);
    } on TimeoutException {
      return const ChatResult.fail('timeout');
    } on SocketException {
      return const ChatResult.fail('offline');
    } catch (_) {
      return const ChatResult.fail('error');
    }
  }
}

ChatService makeChatService() => kChatEndpoint.isEmpty
    ? const PlaceholderChatService()
    : const HttpChatService(kChatEndpoint,
        fallbackEndpoint: kChatEndpointFallback);

// توليد الصور (Cloudflare Workers AI عن طريق الـ Worker، مجاني وبحد يومي)
class ImageResult {
  final List<int>? bytes;
  final String? error; // رسالة جاهزة للعرض
  const ImageResult.ok(List<int> b)
      : bytes = b,
        error = null;
  const ImageResult.fail(String e)
      : bytes = null,
        error = e;
}

Future<ImageResult> generateImage(String prompt) async {
  if (kChatEndpoint.isEmpty) return const ImageResult.fail('مفيش اتصال بالسيرفر دلوقتي.');
  // جرّب الأساسي، ولو فشل بسبب الشبكة جرّب الاحتياطي
  var r = await _generateImageOn(kChatEndpoint, prompt);
  if ((r.error == '__timeout__' || r.error == '__offline__') &&
      kChatEndpointFallback.isNotEmpty) {
    r = await _generateImageOn(kChatEndpointFallback, prompt);
  }
  if (r.error == '__timeout__')
    return const ImageResult.fail('الصورة اتأخرت قوي، جرّب تاني.');
  if (r.error == '__offline__')
    return const ImageResult.fail('مفيش إنترنت دلوقتي، أو الشبكة حاجبة السيرفر.');
  if (r.error == '__error__')
    return const ImageResult.fail('مقدرتش أعمل الصورة دلوقتي، جرّب تاني بعد شوية.');
  return r;
}

Future<ImageResult> _generateImageOn(String ep, String prompt) async {
  Future<http.Response> go(bool useJwt) async {
    final headers = {'Content-Type': 'application/json'};
    String? jwt;
    if (useJwt) {
      try {
        jwt = Supabase.instance.client.auth.currentSession?.accessToken;
      } catch (_) {}
    }
    if (jwt != null) {
      headers['Authorization'] = 'Bearer $jwt';
    } else if (kAppToken.isNotEmpty) {
      headers['X-IRIS-Token'] = kAppToken;
    }
    if (ep == kChatEndpointFallback && supabaseAnonKey.isNotEmpty) {
      headers['apikey'] = supabaseAnonKey;
    }
    return http
        .post(Uri.parse(ep),
            headers: headers,
            body: jsonEncode({
              'image': {'prompt': prompt}
            }))
        .timeout(const Duration(seconds: 75));
  }

  try {
    var res = await go(true);
    if (res.statusCode == 401) res = await go(false);
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode == 200 && j is Map && j['b64'] is String) {
      return ImageResult.ok(base64Decode(j['b64'] as String));
    }
    if (j is Map && j['message'] is String) return ImageResult.fail(j['message'] as String);
    return const ImageResult.fail('__error__');
  } on TimeoutException {
    return const ImageResult.fail('__timeout__');
  } on SocketException {
    return const ImageResult.fail('__offline__');
  } catch (_) {
    return const ImageResult.fail('__error__');
  }
}

/// بيحدد لو رسالة المستخدم طلب صورة/رسمة (مش سؤال عن الرسم ولا شرح).
/// قاعدة محافظة: لازم فعل طلب + اسم صورة، أو فعل رسم + موضوع. الأسئلة "إزاي/how to" مستبعدة.
bool isImageRequest(String raw) {
  final t = raw.toLowerCase().replaceAll(RegExp(r'[\u064B-\u0652\u0640]'), '').trim();
  if (t.length < 6 || t.length > 400) return false;
  if (RegExp(r'(^|\s)(ازاي|إزاي|كيف|طريقة|ما هو|يعني ايه|يعني إيه|how (do|to|can)|what is|explain|اشرح)(\s|$)')
      .hasMatch(t)) {
    return false;
  }
  final noun = RegExp(
      r'(صورة|صوره|صور|رسمة|رسمه|لوحة|لوحه|شعار|لوجو|خلفية|خلفيه|image|picture|photo|drawing|illustration|logo|wallpaper|artwork|portrait)');
  final ask = RegExp(
      r'(اعمل|اعملي|اعملى|اعمللي|عملي|صمم|صمملي|صممي|ولد|هات|هاتلي|جيب|جيبلي|ادي|اديني|عايز|عاوز|عايزه|محتاج|ممكن|اصنع|انشئ|أنشئ|make|create|generate|show me|give me|i want|i need|can you|could you|draw|design|paint|render)');
  final draw = RegExp(r'(ارسم|ارسمي|ارسملي|رسملي|draw me|paint me|sketch)');
  if (draw.hasMatch(t)) return true;
  if (noun.hasMatch(t) && ask.hasMatch(t)) return true;
  // صيغة "صورة لـ ..." من غير فعل واضح (مثلاً الإملاء الصوتي بيغلط في الفعل): اسم صورة + لـ + موضوع
  final bare = RegExp(r'(^|\s)(صورة|صوره|رسمة|رسمه|لوحة|لوحه|image|picture|drawing)\s+(ل[\u0621-\u064A]+|of\s+\w+|for\s+\w+)');
  final q = RegExp(r'(\?|؟|(^|\s)(مين|ليه|لماذا|فين|امتى|هل)(\s|$)|(^|\s)(ل(مين|ماذا|ايه|إيه|يه))(\s|$))');
  return bare.hasMatch(t) && !q.hasMatch(t) && t.length <= 160;
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/chat_service.dart' show kChatEndpoint, kAppToken;

class ApiResult {
  final Map<String, dynamic>? data;
  final String? error; // رسالة جاهزة للعرض
  const ApiResult.ok(this.data) : error = null;
  const ApiResult.fail(this.error) : data = null;
  bool get ok => data != null;
}

/// اتصال وضع الطالب بالـ Worker (نفس العنوان ونفس التوثيق بتاع الشات).
class StudentApi {
  final http.Client client;
  final String endpoint;
  final Future<Map<String, String>> Function() headers;
  final Future<void> Function(Duration) sleep;
  StudentApi(
      {http.Client? client,
      String? endpoint,
      Future<Map<String, String>> Function()? headers,
      Future<void> Function(Duration)? sleep})
      : client = client ?? http.Client(),
        endpoint = endpoint ?? kChatEndpoint,
        headers = headers ?? _defaultHeaders,
        sleep = sleep ?? Future.delayed;

  static Future<Map<String, String>> _defaultHeaders() async {
    final h = {'Content-Type': 'application/json'};
    String? jwt;
    try {
      jwt = Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {}
    if (jwt != null) {
      h['Authorization'] = 'Bearer $jwt';
    } else if (kAppToken.isNotEmpty) {
      h['X-IRIS-Token'] = kAppToken;
    }
    return h;
  }

  /// مهمة سبورة: {task, text, ...}. بتعيد المحاولة على الزحمة (النماذج المجانية بتتحدد).
  Future<ApiResult> board(Map<String, dynamic> board,
      {int tries = 2, int timeoutSec = 70}) async {
    return _post({'board': board},
        tries: tries, timeoutSec: timeoutSec, needOk: true);
  }

  Future<ApiResult> library(Map<String, dynamic> request) =>
      _post({'library': request}, tries: 1, timeoutSec: 75, needOk: true);

  /// كتب الوزارة (نص مخزّن جوه السيرفر): {list:true} أو {subject, lesson}
  Future<ApiResult> ministry(Map<String, dynamic> request) =>
      _post({'ministry': request}, tries: 2, timeoutSec: 40, needOk: true);

  Future<ApiResult> extract(String mime, List<int> bytes,
      {String? pages, String? mode}) async {
    if (bytes.length > 14 * 1024 * 1024) {
      return const ApiResult.fail(
          'الملف كبير (أكتر من 14 ميجا). ابعت صفحات أقل أو صور.');
    }
    return _post({
      'extract': {
        'mime': mime,
        'b64': base64Encode(bytes),
        if (pages != null) 'pages': pages,
        if (mode != null) 'mode': mode
      }
    }, tries: 2, timeoutSec: 110, needOk: true);
  }

  Future<ApiResult> _post(Map<String, dynamic> body,
      {required int tries,
      required int timeoutSec,
      required bool needOk}) async {
    String last = 'مقدرتش أوصل للسيرفر دلوقتي، جرّب تاني.';
    if (endpoint.isEmpty) return const ApiResult.fail('مفيش اتصال بالسيرفر.');
    // ميزانية الطلب كله: أقصى حاجة محاولتين، عشان الشاشة متعلّقش دقايق.
    final deadline =
        DateTime.now().add(Duration(seconds: timeoutSec * 2 + 15));
    for (var i = 0; i < tries; i++) {
      final left = deadline.difference(DateTime.now()).inSeconds;
      if (left < 6) break;
      final per = Duration(seconds: left < timeoutSec ? left : timeoutSec);
      var retry = false;
      try {
        var h = await headers();
        var res = await client
            .post(Uri.parse(endpoint), headers: h, body: jsonEncode(body))
            .timeout(per);
        if (res.statusCode == 401 && h.containsKey('Authorization')) {
          h = {
            'Content-Type': 'application/json',
            if (kAppToken.isNotEmpty) 'X-IRIS-Token': kAppToken
          };
          res = await client
              .post(Uri.parse(endpoint), headers: h, body: jsonEncode(body))
              .timeout(per);
        }
        Map<String, dynamic>? j;
        try {
          final d = jsonDecode(utf8.decode(res.bodyBytes));
          if (d is Map) j = d.map((k, v) => MapEntry('$k', v));
        } catch (_) {}
        if (res.statusCode == 200 && j != null && (!needOk || j['ok'] == true))
          return ApiResult.ok(j);
        if (body.containsKey('library') && j != null) {
          const errors = {
            'rights_unverified':
                'حقوق استخدام النسخة دي مش مؤكدة، مش هنحمّلها للشرح.',
            'restricted_or_missing':
                'النسخة مقفولة للاستعارة أو مش موجودة. متحمّلتش.',
            'source_unavailable':
                'مصدر الكتاب مش متاح دلوقتي. جرّب بعدين أو اختار نتيجة تانية.',
            'no_text_layer':
                'النسخة دي مفيهاش نص قابل للتحميل. ممكن ترفع الصفحات المسموح لك تستخدمها.',
            'invalid_text':
                'المصدر رجّع صفحة خطأ بدل نص الكتاب. مش هنستخدمها في الشرح.',
            'text_too_large': 'نص المصدر كبير قوي للتحميل هنا.',
          };
          return ApiResult.fail(errors[j['error']] ??
              'المصدر مش متاح دلوقتي. جرّب نتيجة تانية أو ارفع نسختك.');
        }
        if (res.statusCode == 413)
          return ApiResult.fail(j?['message'] is String
              ? j!['message'] as String
              : 'الملف كبير.');
        if (res.statusCode == 429 ||
            res.statusCode >= 500 ||
            (j != null && j['ok'] == false)) {
          retry = true;
          last =
              'السيرفر زحمة دلوقتي (النماذج المجانية بتتحدد). جرّب تاني بعد شوية.';
        } else {
          return ApiResult.fail('حصلت مشكلة في الطلب (${res.statusCode}).');
        }
      } on TimeoutException {
        retry = true;
        last = 'الطلب اتأخر قوي. جرّب تاني.';
      } on SocketException {
        return const ApiResult.fail('مفيش إنترنت دلوقتي.');
      } catch (_) {
        retry = true;
      }
      if (retry && i < tries - 1) {
        final pause = Duration(seconds: 4 + 4 * i);
        if (DateTime.now().add(pause).isBefore(deadline)) await sleep(pause);
      }
    }
    return ApiResult.fail(last);
  }
}

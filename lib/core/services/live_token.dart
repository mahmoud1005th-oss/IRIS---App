import 'dart:convert';
import 'package:http/http.dart' as http;

/// توكن قصير العمر لوضع الكلام. بيتولد على السيرفر عشان مفتاح Gemini
/// ميسيبش السيرفر أبداً، والتطبيق بيشوف الاسم المؤقت بس.
class LiveToken {
  final String name;
  final DateTime fetchedAt;
  const LiveToken(this.name, this.fetchedAt);

  /// التوكن اللي جاي من جوجل شكله auth_tokens/<hex>
  bool get looksValid => name.startsWith('auth_tokens/') && name.length > 20;

  /// افتراضيًا التوكن بيعيش ٣٠ دقيقة، بنعتبره صالح ٢٥ للاحتياط.
  bool isFresh(DateTime now) => now.difference(fetchedAt).inMinutes < 25;
}

class LiveTokenError implements Exception {
  final String message;
  final int? status;
  const LiveTokenError(this.message, [this.status]);
  @override
  String toString() => 'LiveTokenError($status): $message';
}

class LiveTokenService {
  static final Uri defaultEndpoint =
      Uri.parse('https://iris-brain.mahmoud1005th.workers.dev/live-token');

  final Uri endpoint;
  final String? appToken; // X-IRIS-Token
  final String? jwt; // Authorization: Bearer (لو المستخدم مسجل دخول)
  final http.Client _client;

  LiveTokenService({
    Uri? endpoint,
    this.appToken,
    this.jwt,
    http.Client? client,
  })  : endpoint = endpoint ?? defaultEndpoint,
        _client = client ?? http.Client();

  Future<LiveToken> mint({Duration timeout = const Duration(seconds: 20), String? voice}) async {
    // الصوت بيتحدد وقت إصدار التوكن، لأن إعداد التوكن هو اللي بيحكم الجلسة.
    final url = (voice == null || voice.isEmpty)
        ? endpoint
        : endpoint.replace(queryParameters: <String, String>{...endpoint.queryParameters, 'voice': voice});
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (appToken != null) 'X-IRIS-Token': appToken!,
      if (jwt != null) 'Authorization': 'Bearer $jwt',
    };
    http.Response r;
    try {
      r = await _client.post(url, headers: headers, body: '{}').timeout(timeout);
    } catch (e) {
      throw LiveTokenError('network: $e');
    }
    if (r.statusCode != 200) {
      throw LiveTokenError(_short(r.body), r.statusCode);
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {
      throw LiveTokenError('bad_json');
    }
    final name = (j['name'] ?? '').toString();
    if (name.isEmpty) {
      throw LiveTokenError('no_name: ${_short(r.body)}');
    }
    return LiveToken(name, DateTime.now());
  }

  static String _short(String s) => s.length > 180 ? s.substring(0, 180) : s;

  void close() => _client.close();
}

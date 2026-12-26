import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

/// وضع الكلام (Live) — الاتصال المباشر بجوجل.
///
/// ملاحظة مهمة جدًا: التوكن اللي السيرفر بيطلّعه (ephemeral token) مبيشتغلش
/// على BidiGenerateContent العادي، لازم BidiGenerateContentConstrained.
/// لو حد "صلّح" الاسم ده لـ BidiGenerateContent، جوجل هترد
/// "Permission denied on the service" وده بيبان كأنه مشكلة صلاحيات للمشروع.
/// وكل توكن بيشتغل مرة واحدة (uses:1)، فبنطلب توكن جديد مع كل جلسة.
class LiveConfig {
  final String model;
  final String languageCode;
  final String systemInstruction;
  final bool transcribe;
  final String? voiceName;
  const LiveConfig({
    this.voiceName,
    this.model = 'models/gemini-4-live',
    this.languageCode = 'ar-EG',
    this.systemInstruction =
        'اتكلم بنفس لغة ولهجة اللي بيكلمك. لو كتب أو اتكلم مصري رد مصري، خليجي رد خليجي، '
        'فصحى رد فصحى، إنجليزي رد إنجليزي، فرنسي رد فرنسي، وأي لغة تانية رد بنفسها وبنفس لهجتها. '
        'متبدلش لغة الرد من عندك، ومتخلطش لغتين في نفس الجملة. '
        'لو مفيش أي إشارة للغة، الافتراضي مصري عامي. '
        'إنت أيريس (I.R.I.S)، مساعد محمود. متقولش جمل تعريف ثابتة ومتحفظهاش؛ '
        'لو سألك مين إنت جاوب من عندك في سطر، ولو سألك مين اللي عملك قول باختصار إن شاب مصري اسمه محمود هو اللي بيطورك، '
        'ولو سألك تقارن نفسك بجوجل أو شات جي بي تي اعمل مقارنة صريحة من غير مجاملة. '
        'مهم: إنت في وضع الكلام وبتقدر تبحث في الويب دلوقتي. '
        'أي سعر أو نتيجة أو موعد أو خبر بيتغير كل يوم لازم تبحث عنه قبل ما تجاوب، '
        'وقول الرقم ومعاه تاريخه ومصدره. لو ملقيتش حاجة بتاريخ النهارده قول إنك مش متأكد، ومتخترعش رقم. '
        'في أسئلة البيع والشراء قول السعرين مع بعض: سعر الشراء وسعر البيع، كل واحد مكتوب جنبه. '
        'لو المستخدم قال معلومة غلط قول له إنها غلط وليه، ومتقولش «معاك حق» على حاجة لسه متحققتهاش. ',
    this.transcribe = true,
  });

  static const String endpointV1beta =
      'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained';
  static const String endpointV1alpha =
      'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContentConstrained';

  Map<String, dynamic> setupMessage({String? resumeHandle}) => {
        'setup': {
          'model': model,
          'generationConfig': {
            'responseModalities': ['AUDIO'],
            'speechConfig': {
              'languageCode': languageCode,
              'voiceConfig': {
                'prebuiltVoiceConfig': {
                  'voiceName': (voiceName != null && voiceName!.isNotEmpty)
                      ? voiceName
                      : 'Kore'
                }
              },
            },
          },
          'systemInstruction': {
            'parts': [
              {'text': systemInstruction}
            ]
          },
          'sessionResumption': resumeHandle == null ? {} : {'handle': resumeHandle},
          // بحث جوجل جوه اللايف نفسه — من غيره آيريس بتقول إنها مش بتقدر تبحث.
          'tools': [
            {'googleSearch': {}}
          ],
          if (transcribe) 'inputAudioTranscription': const <String, dynamic>{},
          if (transcribe) 'outputAudioTranscription': const <String, dynamic>{},
        }
      };
}

/// وسيط النقل — بيتغطى في الاختبارات بنسخة وهمية، وفي التطبيق WebSocket حقيقي.
abstract class LiveTransport {
  Stream<String> get incoming;
  void send(String data);
  Future<void> close();

  /// كود وسبب قفل الاتصال — بنعرضهم للمستخدم عشان نعرف السبب بدل التخمين.
  String? get closeInfo => null;
}

class WebSocketTransport implements LiveTransport {
  final WebSocketChannel _ch;
  WebSocketTransport(this._ch);
  factory WebSocketTransport.connect(Uri uri) =>
      WebSocketTransport(WebSocketChannel.connect(uri));
  @override
  Stream<String> get incoming => _ch.stream.map((e) => e is String ? e : utf8.decode(e as List<int>));
  @override
  void send(String data) => _ch.sink.add(data);
  @override
  Future<void> close() => _ch.sink.close();

  @override
  String? get closeInfo {
    final c = _ch.closeCode;
    final r = _ch.closeReason;
    if (c == null && (r == null || r.isEmpty)) return null;
    final rs = (r == null || r.isEmpty) ? '' : ' reason=$r';
    return 'code=$c$rs';
  }
}

enum LiveState { idle, connecting, ready, speaking, closed, failed }

class LiveSession {
  final String token;
  final LiveConfig config;
  final LiveTransport Function(Uri uri) connect;
  final void Function(LiveState)? onState;

  LiveSession({
    required this.token,
    this.config = const LiveConfig(),
    LiveTransport Function(Uri uri)? connector,
    this.onState,
    String? resumeHandle,
    this.onGoAway,
    this.onInterrupted,
  })  : connect = connector ?? WebSocketTransport.connect,
        _resumeHandle = resumeHandle;

  /// بينده لما جوجل تقول إن الجلسة هتقفل قريب — لازم نعيد الاتصال فورًا.
  final void Function()? onGoAway;

  /// بينده لما المستخدم يقاطع آيريس وهي بتتكلم — لازم نوقف الصوت المتخزن.
  final void Function()? onInterrupted;

  LiveTransport? _t;
  StreamSubscription<String>? _sub;
  LiveState _state = LiveState.idle;
  String? _resumeHandle;
  String? get resumeHandle => _resumeHandle;
  DateTime? _speechEndedAt;
  String? _lastError;
  String? get lastError => _lastError;
  Duration? _firstAudioLatency;
  final List<Uint8List> _audio = [];
  final _audioCtrl = StreamController<Uint8List>.broadcast();
  final _userCtrl = StreamController<String>.broadcast();
  final _irisCtrl = StreamController<String>.broadcast();
  final _stateCtrl = StreamController<LiveState>.broadcast();

  LiveState get state => _state;
  Duration? get firstAudioLatency => _firstAudioLatency;
  Stream<Uint8List> get audio => _audioCtrl.stream;
  Stream<String> get userText => _userCtrl.stream;
  Stream<String> get irisText => _irisCtrl.stream;
  Stream<LiveState> get states => _stateCtrl.stream;
  List<Uint8List> get capturedAudio => List.unmodifiable(_audio);

  void _set(LiveState s) {
    _state = s;
    onState?.call(s);
    if (!_stateCtrl.isClosed) _stateCtrl.add(s);
  }

  Future<void> start({String version = 'v1beta'}) async {
    _set(LiveState.connecting);
    final base = version == 'v1alpha' ? LiveConfig.endpointV1alpha : LiveConfig.endpointV1beta;
    final uri = Uri.parse('$base?access_token=$token');
    try {
      final t = connect(uri);
      _t = t;
      _sub = t.incoming.listen(_onData, onError: (Object e) => _fail('$e'), onDone: () {
        if (_state != LiveState.closed) _fail('closed');
      });
      t.send(jsonEncode(config.setupMessage(resumeHandle: _resumeHandle)));
    } catch (e) {
      _fail('$e');
    }
  }

  /// إعادة الاتصال بنفس التوكن (الاستئناف مش بيعتبر استخدام جديد).
  Future<void> reconnect({String version = 'v1beta'}) async {
    await _sub?.cancel();
    await _t?.close();
    _t = null;
    await start(version: version);
  }

  void sendPcm(Uint8List pcm16) {
    if (_state == LiveState.closed || _state == LiveState.failed) return;
    try {
      _t?.send(jsonEncode({
        'realtimeInput': {
          'audio': {'data': base64Encode(pcm16), 'mimeType': 'audio/pcm;rate=16000'}
        }
      }));
    } catch (_) {
      // السوكيت ممكن يكون اتقفل في نص الإرسال — منكسرش الجلسة عشان كده.
    }
  }


  /// بنبعت نص للجلسة (مش صوت) — بنستخدمه لما نلاقي إجابة بحث جاهزة
  /// عشان آيريس تقولها بصوتها هي، بدل ما تقول إنها مش بتقدر تبحث.
  void sendText(String text) {
    if (_state == LiveState.closed || _state == LiveState.failed) return;
    try {
      _t?.send(jsonEncode({
        'clientContent': {
          'turns': [
            {
              'role': 'user',
              'parts': [
                {'text': text}
              ]
            }
          ],
          'turnComplete': true,
        }
      }));
    } catch (_) {}
  }

  /// المستخدم خلّص كلامه — من هنا بنقيس أول صوت راجع.
  void endSpeech() {
    _speechEndedAt = DateTime.now();
  }

  void _onData(String raw) {
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    if (msg.containsKey('setupComplete')) {
      _set(LiveState.ready);
      return;
    }
    final upd = msg['sessionResumptionUpdate'];
    if (upd is Map && upd['newHandle'] is String) {
      _resumeHandle = upd['newHandle'] as String;
    }
    final err = msg['error'];
    if (err != null) {
      final t = jsonEncode(err);
      _lastError = t.length > 300 ? t.substring(0, 300) : t;
    }
    final goAway = msg['goAway'];
    if (goAway is Map) {
      // الجلسة هتقفل قريب (جوجل بتبعت ده قبل القفل). لازم نعيد الاتصال فورًا
      // بالـ handle، وإلا الصوت بيقف والجلسة بتموت والمستخدم بيقعد يتكلم ومحدش سامعه.
      _set(LiveState.connecting);
      onGoAway?.call();
      return;
    }
    final sc = msg['serverContent'];
    if (sc is Map) {
      if (sc['interrupted'] == true) {
        _audio.clear();
        onInterrupted?.call();
      }
      final it = sc['inputTranscription'];
      if (it is Map && it['text'] is String && (it['text'] as String).trim().isNotEmpty) {
        if (!_userCtrl.isClosed) _userCtrl.add(it['text'] as String);
      }
      final ot = sc['outputTranscription'];
      if (ot is Map && ot['text'] is String && (ot['text'] as String).trim().isNotEmpty) {
        if (!_irisCtrl.isClosed) _irisCtrl.add(ot['text'] as String);
      }
      final turn = sc['modelTurn'];
      if (turn is Map) {
        final parts = turn['parts'];
        if (parts is List) {
          for (final p in parts) {
            final inline = (p is Map) ? p['inlineData'] : null;
            if (inline is Map && inline['data'] is String) {
              final bytes = base64Decode(inline['data'] as String);
              if (_firstAudioLatency == null && _speechEndedAt != null) {
                _firstAudioLatency = DateTime.now().difference(_speechEndedAt!);
              }
              _audio.add(bytes);
              if (!_audioCtrl.isClosed) _audioCtrl.add(bytes);
              _set(LiveState.speaking);
            }
          }
        }
      }
      if (sc['generationComplete'] == true || sc['turnComplete'] == true) _set(LiveState.ready);
    }
  }

  void _fail(String reason) {
    if (_state == LiveState.closed) return;
    final ci = _t?.closeInfo;
    _lastError = ci == null ? reason : '$reason ($ci)';
    _set(LiveState.failed);
  }

  Future<void> close() async {
    _set(LiveState.closed);
    await _sub?.cancel();
    await _t?.close();
    await _audioCtrl.close();
    await _stateCtrl.close();
    await _userCtrl.close();
    await _irisCtrl.close();
  }
}

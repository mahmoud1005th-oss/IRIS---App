import 'dart:async';

import 'package:flutter/services.dart';

/// أمر تحكم في الموبايل اتقرا من كلام المستخدم.
class PhoneCommand {
  final String app;
  final String? query;
  const PhoneCommand(this.app, this.query);

  static const List<String> _verbs = [
    'افتح',
    'تفتح',
    'شغل',
    'تشغل',
    'شغلي',
    'وديني على',
    'روح على',
    'روح علي',
    'خدني على',
    'open',
    'launch',
  ];

  static const List<String> _searchMarks = [
    'وابحث عن',
    'و ابحث عن',
    'ابحث عن',
    'وادور على',
    'ودور على',
    'و دور على',
    'دور على',
    'وبحث',
    'وبحث عن',
    'search for',
    'and search for',
  ];

  static const List<String> _leadIns = [
    'يا ايريس',
    'هي ايريس',
    'هاي ايريس',
    'ايريس',
    'لو سمحت',
    'ممكن',
    'عايز',
    'عاوز',
    'محتاج',
    'اريد',
    'يا ريت',
  ];

  static final List<String> _verbsN = _verbs.map(_norm).toList();
  static final List<String> _leadInsN = _leadIns.map(_norm).toList();
  static final List<String> _marksN = _searchMarks.map(_norm).toList()
    ..sort((a, b) => b.length.compareTo(a.length));

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll('ـ', '')
      .replaceAll(RegExp(r'[«»".,،؟!?:;]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// بيرجع null لو الكلام مش أمر تحكم.
  static PhoneCommand? parse(String raw) {
    var t = _norm(raw);
    var stripped = true;
    while (stripped) {
      stripped = false;
      for (final lead in _leadInsN) {
        if (t.startsWith('$lead ')) {
          t = t.substring(lead.length + 1).trim();
          stripped = true;
        }
      }
    }
    String? verb;
    for (final v in _verbsN) {
      if (t == v || t.startsWith('$v ')) {
        verb = v;
        break;
      }
    }
    if (verb == null) return null;
    var rest = t.substring(verb.length).trim();
    if (rest.isEmpty) return null;
    String? query;
    for (final m in _marksN) {
      final i = rest.indexOf(m);
      if (i > 0) {
        query = rest.substring(i + m.length).trim();
        rest = rest.substring(0, i).trim();
        break;
      }
    }
    // «شغل الفيديو» أو «افتح يوتيوب» - لازم اسم تطبيق مش جملة طويلة
    if (rest.isEmpty || rest.split(' ').length > 4) return null;
    if (query != null && query.isEmpty) query = null;
    return PhoneCommand(rest, query);
  }
}

class PhoneReply {
  final bool handled;
  final String reply;
  const PhoneReply(this.handled, this.reply);
  static const none = PhoneReply(false, '');
}

/// الجسر مع الجزء الأندرويدي: بيدوّر على التطبيق بالاسم ويفتحه،
/// ولو فيه كلمة بحث بيدور جواه.
class PhoneControl {
  static const MethodChannel _ch = MethodChannel('iris/phone');

  static Future<PhoneReply> handle(String text) async {
    final cmd = PhoneCommand.parse(text);
    if (cmd == null) return PhoneReply.none;
    return run(cmd);
  }

  static Future<PhoneReply> run(PhoneCommand cmd) async {
    try {
      final raw = await _ch.invokeMethod<String>('openApp', {
        'label': cmd.app,
        'query': cmd.query ?? '',
      });
      final r = raw ?? '';
      if (r.startsWith('ok:')) {
        final name = r.substring(3);
        if (cmd.query != null) {
          return PhoneReply(true, 'فتحت $name وبحثت عن «${cmd.query}».');
        }
        return PhoneReply(true, 'فتحت $name.');
      }
      if (r == 'notfound') {
        return PhoneReply(
            true, 'مش لاقي تطبيق اسمه «${cmd.app}» على الموبايل.');
      }
      return PhoneReply(true, 'حاولت أفتح ${cmd.app} بس مش عارف.');
    } catch (_) {
      return PhoneReply(true, 'مش قادر أوصل لتطبيقات الموبايل.');
    }
  }
}

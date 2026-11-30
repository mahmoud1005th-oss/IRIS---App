// نماذج وضع الطالب: كل التحليل هنا متسامح مع أي شكل غلط من الـ JSON (مفيش حاجة بترمي استثناء).
String sx(dynamic v, [String d = '']) {
  if (v == null) return d;
  if (v is String) return v;
  if (v is num || v is bool) return '$v';
  return d;
}

List<String> slist(dynamic v) {
  if (v is List) return [for (final e in v) if (sx(e).isNotEmpty) sx(e)];
  return const [];
}

int ix(dynamic v, [int d = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? d;
  return d;
}

Map<String, dynamic> mx(dynamic v) {
  if (v is Map) return v.map((k, x) => MapEntry('$k', x));
  return <String, dynamic>{};
}

/// عملية واحدة على السبورة
class BoardOp {
  final String op;
  final Map<String, dynamic> raw;
  const BoardOp(this.op, this.raw);
  factory BoardOp.fromJson(dynamic j) {
    final m = mx(j);
    return BoardOp(sx(m['op']).trim().toLowerCase(), m);
  }
  String get t => sx(raw['t']).isNotEmpty ? sx(raw['t']) : sx(raw['text']);
  String get at => sx(raw['at'], 'mid');
  String get color => sx(raw['color']);
  String get kind => sx(raw['kind'], 'circle');
  String get label => sx(raw['label']);
  String get tex => sx(raw['tex']).isNotEmpty ? sx(raw['tex']) : t;
  String get from => sx(raw['from']);
  String get to => sx(raw['to']);
  String get target => sx(raw['target'], 'all');
  List<String> get cols => slist(raw['cols']);
  List<List<String>> get rows {
    final r = raw['rows'];
    if (r is! List) return const [];
    return [
      for (final row in r)
        if (row is List) [for (final c in row) sx(c)] else [sx(row)]
    ];
  }

  List<String> get left => slist(raw['left']);
  List<String> get right => slist(raw['right']);
}

class BoardStep {
  final int id;
  final String say;
  final List<BoardOp> ops;
  final String? src;
  const BoardStep(this.id, this.say, this.ops, [this.src]);
  factory BoardStep.fromJson(dynamic j, int i) {
    final m = mx(j);
    final ops = <BoardOp>[];
    final r = m['ops'];
    if (r is List) {
      for (final o in r) {
        final b = BoardOp.fromJson(o);
        if (b.op.isNotEmpty) ops.add(b);
      }
    }
    final s = sx(m['src']);
    return BoardStep(i + 1, sx(m['say']), ops, s.isEmpty ? null : s);
  }
  bool get hasErase => ops.any((o) => o.op == 'erase');
  Map<String, dynamic> toJson() => {'id': id, 'say': say, 'ops': [for (final o in ops) o.raw], if (src != null) 'src': src};
}

List<BoardStep> parseSteps(dynamic v) {
  if (v is! List) return const [];
  final out = <BoardStep>[];
  for (var i = 0; i < v.length; i++) {
    final s = BoardStep.fromJson(v[i], out.length);
    if (s.say.isNotEmpty || s.ops.isNotEmpty) out.add(s);
  }
  return out;
}

class CheckQ {
  final String q;
  final String a;
  final bool verified;
  const CheckQ(this.q, this.a, this.verified);
}

class Lesson {
  final String title;
  final List<BoardStep> steps;
  final List<CheckQ> check;
  final bool general; // شرح عام من غير كتاب
  const Lesson(this.title, this.steps, this.check, {this.general = false});
  static Lesson? fromJson(Map<String, dynamic> j) {
    final steps = parseSteps(j['steps']);
    if (steps.isEmpty) return null;
    final ck = <CheckQ>[];
    final c = j['check'];
    if (c is List) {
      for (final x in c) {
        final m = mx(x);
        final q = sx(m['q']);
        final a = sx(m['a']).isNotEmpty ? sx(m['a']) : sx(m['answer']);
        if (q.isNotEmpty) ck.add(CheckQ(q, a, m['verified'] == true));
      }
    }
    return Lesson(sx(j['title']), steps, ck, general: sx(j['grounded']) == 'general');
  }
}

class TocPart {
  final int n;
  final String kind;
  final String title;
  final String pages;
  final String summary;
  const TocPart(this.n, this.kind, this.title, this.pages, this.summary);
  Map<String, dynamic> toJson() =>
      {'n': n, 'kind': kind, 'title': title, 'pages': pages, 'summary': summary};
  factory TocPart.fromJson(dynamic j, int i) {
    final m = mx(j);
    return TocPart(ix(m['n'], i + 1), sx(m['kind'], 'lesson'), sx(m['title']), sx(m['pages']), sx(m['summary']));
  }
}

class Toc {
  final String bookType;
  final String title;
  final List<TocPart> parts;
  final List<String> examFocus;
  final String readyPrompt;
  const Toc(this.bookType, this.title, this.parts, this.examFocus, this.readyPrompt);
  Map<String, dynamic> toJson() => {
        'book_type': bookType,
        'title': title,
        'parts': [for (final p in parts) p.toJson()],
        'exam_focus': [for (final e in examFocus) {'topic': e}],
        'ready_prompt': readyPrompt,
      };
  static Toc? fromJson(Map<String, dynamic> j) {
    final raw = j['parts'];
    if (raw is! List) return null;
    final parts = <TocPart>[];
    for (var i = 0; i < raw.length; i++) {
      final p = TocPart.fromJson(raw[i], i);
      if (p.title.isNotEmpty) parts.add(p);
    }
    if (parts.isEmpty) return null;
    final ef = <String>[];
    final e = j['exam_focus'];
    if (e is List) {
      for (final x in e) {
        final t = x is Map ? sx(x['topic']) : sx(x);
        if (t.isNotEmpty) ef.add(t);
      }
    }
    return Toc(sx(j['book_type'], 'other'), sx(j['title']), parts, ef, sx(j['ready_prompt']));
  }
}

class Question {
  final String q;
  final String type; // mcq | short
  final List<String> options;
  final String answer;
  final String topic;
  final String hint;
  final bool verified;
  const Question(this.q, this.type, this.options, this.answer, this.topic, this.hint, this.verified);
  bool get isMcq => type == 'mcq' && options.length >= 2;
  static List<Question> list(dynamic v) {
    if (v is! List) return const [];
    final out = <Question>[];
    for (final x in v) {
      final m = mx(x);
      final q = sx(m['q']);
      final a = sx(m['answer']);
      if (q.isEmpty || a.isEmpty) continue;
      out.add(Question(q, sx(m['type'], 'short'), slist(m['options']), a, sx(m['topic']), sx(m['hint']), m['verified'] == true));
    }
    return out;
  }
}

class WrongAnswer {
  final String q;
  final String correct;
  final String student;
  final String topic;
  const WrongAnswer(this.q, this.correct, this.student, this.topic);
  Map<String, dynamic> toJson() => {'q': q, 'correct': correct, 'student': student, 'topic': topic};
  factory WrongAnswer.fromJson(dynamic j) {
    final m = mx(j);
    return WrongAnswer(sx(m['q']), sx(m['correct']), sx(m['student']), sx(m['topic']));
  }
}

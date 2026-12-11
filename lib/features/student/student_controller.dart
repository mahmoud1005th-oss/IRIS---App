import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'student_api.dart';
import 'student_board.dart';
import 'student_models.dart';

class PickedFile {
  final String name;
  final Uint8List bytes;
  const PickedFile(this.name, this.bytes);
  String get mime {
    final n = name.toLowerCase();
    if (n.endsWith('.pdf')) return 'application/pdf';
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.heic')) return 'image/heic';
    return 'image/jpeg';
  }
}

enum StuStage { home, confirm, toc, lesson, quiz, results, plan }

class Player {
  final String title;
  final List<BoardStep> steps;
  final List<CheckQ> check;
  final bool general;
  final bool detour;
  final String sourceText; // النص اللي الشرح اتبنى عليه (للاختبار)
  final int? partIndex;
  final int textOffset;
  int idx = 0;
  Player(this.title, this.steps, this.check,
      {this.general = false,
      this.detour = false,
      this.sourceText = '',
      this.partIndex,
      this.textOffset = 0});
  bool get atEnd => idx >= steps.length - 1;
}

class PlanData {
  final List<Map<String, String>> doList;
  final List<Map<String, String>> skipList;
  final List<Map<String, dynamic>> days;
  final List<String> tips;
  const PlanData(this.doList, this.skipList, this.days, this.tips);
}

class StudentController extends ChangeNotifier {
  final StudentApi api;
  final SharedPreferences prefs;
  final String userName;
  final DateTime Function() now;
  StudentController(this.api, this.prefs,
      {this.userName = '', DateTime Function()? now})
      : now = now ?? DateTime.now {
    _restore();
    _computeGreeting();
  }

  // ---------- ذاكرة المدرّس: تحية يومية + آخر درس + آخر نتيجة ----------
  // ---------- كتب الوزارة (الثالث الإعدادي، الترم الأول) ----------
  Map<String, dynamic>? ministry; // {'subject': 'math', 'ids': [...]}
  final Map<String, String> _minText = {};
  bool get isMinistry => ministry != null;

  Future<void> loadMinistry() async {
    if (busy != null) return;
    final gen = ++_gen;
    _lastAction = loadMinistry;
    error = null;
    _busy('بفتح كتب الوزارة...');
    final r = await api.ministry({'list': true});
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أفتح كتب الوزارة دلوقتي.');
    final bks = r.data!['books'];
    if (bks is! List || bks.isEmpty) return fail('مفيش كتب متاحة لسه.');
    final b = mx(bks.first);
    final ls = b['lessons'] is List ? b['lessons'] as List : const [];
    final parts = <TocPart>[];
    final ids = <String>[];
    for (var i = 0; i < ls.length; i++) {
      final l = mx(ls[i]);
      final pg = l['pages'] is List ? l['pages'] as List : const [];
      ids.add(sx(l['id']));
      parts.add(TocPart(i + 1, 'lesson', 'الدرس ${sx(l['id'])}: ${sx(l['title'])}',
          pg.length == 2 ? 'ص ${pg[0]}-${pg[1]}' : '', ''));
    }
    if (parts.isEmpty) return fail('الكتاب فاضي. جرّب تاني.');
    bookTitle =
        'كتاب ${sx(b['subject_ar'])} ${sx(b['stage_ar'])} - الترم ${sx(b['term'])} (كتاب الوزارة، نص مقروء آلياً)';
    toc = Toc('textbook', bookTitle, parts, const [], '');
    bookText = 'ministry';
    librarySource = null;
    ministry = {'subject': sx(b['subject']), 'ids': ids};
    donePartsSet.clear();
    wrong.clear();
    stack.clear();
    stage = StuStage.toc;
    busy = null;
    await _save();
    notifyListeners();
  }

  Future<String?> _ministryLesson(int i) async {
    final ids = (ministry!['ids'] as List).map((e) => '$e').toList();
    if (i < 0 || i >= ids.length) return null;
    final id = ids[i];
    final c = _minText[id];
    if (c != null) return c;
    final r = await api.ministry({'subject': ministry!['subject'], 'lesson': id});
    if (!r.ok) return null;
    final t = sx(r.data!['text']);
    if (t.isEmpty) return null;
    _minText[id] = t;
    return t;
  }

  bool _ministryHasMore(int i, int offset) {
    final ids = (ministry!['ids'] as List).map((e) => '$e').toList();
    final t = i >= 0 && i < ids.length ? _minText[ids[i]] : null;
    return t != null && offset + kChunk < t.length;
  }

  Future<void> _startMinistryPart(int i, int offset) async {
    final gen = ++_gen;
    _lastAction = () => _startMinistryPart(i, offset);
    error = null;
    _busy('بجهّز الدرس على السبورة...');
    final full = await _ministryLesson(i);
    if (gen != _gen) return;
    if (full == null) return fail('مقدرتش أجيب نص الدرس دلوقتي. جرّب تاني.');
    final from = offset.clamp(0, full.length);
    final txt = full.substring(from, (from + kChunk).clamp(0, full.length));
    final r = await api.board(_base('lesson', txt, extra: {
          'style':
              'النص ده من كتاب الوزارة بقراءة آلية (OCR): الأسس والرموز ممكن تكون ضاعت أو اتغيرت. اشرح بأسلوبك وكلماتك، ماتنسخش الكتاب. لو معادلة أو حساب شكله ناقص أو متناقض نبّه بوضوح وماتأكدوش كحقيقة. أي مثال إضافي لازم يتسمى مثال توضيحي من عندك.'
        }), tries: 2, timeoutSec: 85);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أجهّز الدرس.');
    final l = Lesson.fromJson(r.data!);
    if (l == null) return fail('الدرس رجع فاضي. جرّب تاني.');
    stack.clear();
    final title = l.title.isEmpty ? toc!.parts[i].title : l.title;
    _remember('stu_last_lesson', title);
    stack.add(Player(title, l.steps, l.check,
        sourceText: txt, partIndex: i, textOffset: offset));
    _resetBoardFlags();
    busy = null;
    stage = StuStage.lesson;
    notifyListeners();
  }

  Future<String> _ministrySample() async {
    final n = toc!.parts.length;
    final pick = <int>{0, n ~/ 4, n ~/ 2, (3 * n) ~/ 4, n - 1}.toList()..sort();
    final b = StringBuffer();
    for (final i in pick) {
      final t = await _ministryLesson(i);
      if (t != null) b.writeln(t.substring(0, t.length.clamp(0, 1800)));
    }
    return b.toString();
  }

  String greeting = '';
  void _computeGreeting() {
    try {
      final n = now();
      final last = DateTime.tryParse(prefs.getString('stu_visit') ?? '');
      final lastLesson = prefs.getString('stu_last_lesson') ?? '';
      final lastScore = prefs.getString('stu_last_score') ?? '';
      final tail = StringBuffer();
      if (lastLesson.isNotEmpty) tail.write(' آخر درس وقفنا عنده: $lastLesson.');
      if (lastScore.isNotEmpty) tail.write(' وآخر نتيجة ليك: $lastScore.');
      if (last == null) {
        greeting = 'أهلاً بيك في وضع الطالب. اختار مرحلتك وابعتلي اللي عايز تذاكره، وأنا أشرحه لك على السبورة.';
      } else if (n.difference(last).inHours >= 24) {
        greeting = 'إزيك؟ عامل إيه النهارده؟ جاهز نذاكر؟$tail';
      } else if (DateTime(n.year, n.month, n.day) == DateTime(last.year, last.month, last.day)) {
        greeting = 'إيه ده، رجعت بدري النهارده! خير؟$tail';
      } else {
        greeting = 'أهلاً بيك تاني. يلا نكمّل.$tail';
      }
      prefs.setString('stu_visit', n.toIso8601String());
    } catch (_) {}
  }

  void _remember(String key, String v) {
    try {
      prefs.setString(key, v);
    } catch (_) {}
  }

  Future<void> ask(String q) {
    final t = q.trim();
    if (t.length < 2) return Future.value();
    return _detour('ask', 'بفكر في سؤالك...', {'q': t});
  }

  static const kChunk = 7200;
  StuStage stage = StuStage.home;
  String? busy; // رسالة تحميل
  String? slowNote; // بتظهر لو الطلب اتأخر عن المعتاد
  String? error;
  int _gen = 0; // كل طلب جديد بياخد رقم؛ أي رد قديم بيتجاهل
  Timer? _slowTimer;
  Future<void> Function()? _lastAction; // عشان زرار "جرّب تاني"
  bool get canRetry => _lastAction != null;
  String eduStage = 'ثانوي';
  String level = 'متوسط';
  String subject = '';
  String bookTitle = '';
  String bookText = '';
  Map<String, dynamic>? librarySource;
  Toc? toc;
  Uint8List? firstImage;
  String firstImageName = '';
  final Set<int> donePartsSet = {};
  final List<WrongAnswer> wrong = [];
  final List<String> notes = [];
  DateTime? examAt;
  PlanData? plan;
  List<Map<String, dynamic>> weakPoints = [];
  final List<Player> stack = [];
  bool pendingErase = false;
  bool keepWaiting = false;
  bool _erasedOk = false;

  // الاختبار
  List<Question> quiz = [];
  bool isMock = false;
  final Map<int, String> answers = {};
  List<bool>? marks;
  List<String> notesPerQ = [];
  int? score; // من 100 للامتحان التجريبي أو من عدد الأسئلة

  Player? get player => stack.isEmpty ? null : stack.last;
  bool get hasBook => bookText.isNotEmpty && toc != null;

  // ---------- حفظ واسترجاع ----------
  void _restore() {
    try {
      eduStage = prefs.getString('stu_edu') ?? eduStage;
      level = prefs.getString('stu_level') ?? level;
      subject = prefs.getString('stu_subject') ?? subject;
      final ex = prefs.getString('stu_exam');
      if (ex != null) examAt = DateTime.tryParse(ex);
      final raw = prefs.getString('stu_book');
      if (raw != null) {
        final j = jsonDecode(raw);
        if (j is Map) {
          bookTitle = sx(j['title']);
          if (j['library'] is Map)
            librarySource = Map<String, dynamic>.from(j['library']);
          bookText = sx(j['text']);
          if (j['ministry'] is Map) ministry = Map<String, dynamic>.from(j['ministry']);
          toc = Toc.fromJson(mx(j['toc']));
          for (final d in (j['done'] is List ? j['done'] as List : const [])) {
            donePartsSet.add(ix(d));
          }
          for (final w
              in (j['wrong'] is List ? j['wrong'] as List : const [])) {
            wrong.add(WrongAnswer.fromJson(w));
          }
          if (toc == null) bookText = '';
        }
      }
      notes.addAll(prefs.getStringList('stu_notes') ?? const []);
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      await prefs.setString('stu_edu', eduStage);
      await prefs.setString('stu_level', level);
      await prefs.setString('stu_subject', subject);
      if (examAt != null)
        await prefs.setString('stu_exam', examAt!.toIso8601String());
      await prefs.setStringList('stu_notes', notes);
      if (hasBook) {
        await prefs.setString(
            'stu_book',
            jsonEncode({
              'title': bookTitle,
              'text': bookText,
              'library': librarySource,
              'ministry': ministry,
              'toc': toc!.toJson(),
              'done': donePartsSet.toList(),
              'wrong': [for (final w in wrong) w.toJson()]
            }));
      }
      _pushCloud();
    } catch (_) {}
  }

  void setProfile({String? edu, String? lvl, String? subj}) {
    if (edu != null) eduStage = edu;
    if (lvl != null) level = lvl;
    if (subj != null) subject = subj;
    _save();
    notifyListeners();
  }

  void _busy(String? m) {
    busy = m;
    slowNote = null;
    _slowTimer?.cancel();
    _slowTimer = null;
    if (m != null) {
      _slowTimer = Timer(const Duration(seconds: 12), () {
        if (busy == null) return;
        slowNote = 'لسه شغال... السيرفر بطيء دلوقتي. تقدر تستنى أو تلغي.';
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void fail(String m) {
    _slowTimer?.cancel();
    _slowTimer = null;
    slowNote = null;
    busy = null;
    error = m;
    notifyListeners();
  }

  /// المستخدم بطل يستنى: نقفل التحميل ونتجاهل أي رد جاي متأخر.
  void cancelWait() {
    _gen++;
    _slowTimer?.cancel();
    _slowTimer = null;
    slowNote = null;
    busy = null;
    error = 'وقفت الاستنى. جرّب تاني لما تحب.';
    notifyListeners();
  }

  /// بلّغ عن شرح غلط: البلاغ بيتخزن في حساب الطالب عشان يتراجع.
  Future<bool> reportProblem(String note) async {
    final p = stack.isEmpty ? null : stack.last;
    final step = (p != null && p.steps.isNotEmpty) ? p.steps[p.idx].say : '';
    try {
      final u = Supabase.instance.client.auth.currentUser;
      if (u == null) return false;
      await Supabase.instance.client.from('student_reports').insert({
        'user_id': u.id,
        'data': {
          'book': bookTitle,
          'lesson': p?.title ?? '',
          'step': step,
          'note': note.trim(),
          'stage': eduStage,
          'subject': subject,
        },
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// إعادة آخر طلب فشل.
  Future<void> retryLast() async {
    final f = _lastAction;
    if (f == null) return;
    clearError();
    await f();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  // ---------- الحفظ في الحساب (مش على الموبايل بس) ----------
  static const _kTable = 'student_state';
  bool _pushing = false;
  bool _pushAgain = false;

  /// كل حاجة الطالب محتاجها لو غيّر الموبايل أو مسح التطبيق.
  Map<String, dynamic> stateMap() => {
        'edu': eduStage,
        'level': level,
        'subject': subject,
        if (examAt != null) 'exam': examAt!.toIso8601String(),
        'notes': notes,
        if (hasBook)
          'book': jsonEncode({
            'title': bookTitle,
            'text': bookText,
            'library': librarySource,
            'ministry': ministry,
            'toc': toc!.toJson(),
            'done': donePartsSet.toList(),
            'wrong': [for (final w in wrong) w.toJson()]
          }),
      };

  /// بنقرا اللي متخزّن في الحساب. المحلي بيكسب لو فيه كتاب، وإلا البعيد.
  Future<void> syncFromCloud() async {
    try {
      final u = Supabase.instance.client.auth.currentUser;
      if (u == null) return;
      final row = await Supabase.instance.client
          .from(_kTable)
          .select('data')
          .eq('user_id', u.id)
          .maybeSingle();
      final data = row?['data'];
      if (data is! Map) {
        await _pushCloud();
        return;
      }
      final m = Map<String, dynamic>.from(data);
      final remoteBook = m['book'] is String && (m['book'] as String).isNotEmpty;
      if (!hasBook && remoteBook) {
        await prefs.setString(
            'stu_edu', sx(m['edu']).isEmpty ? eduStage : sx(m['edu']));
        await prefs.setString(
            'stu_level', sx(m['level']).isEmpty ? level : sx(m['level']));
        await prefs.setString('stu_subject', sx(m['subject']));
        if (sx(m['exam']).isNotEmpty) {
          await prefs.setString('stu_exam', sx(m['exam']));
        }
        if (m['notes'] is List) {
          await prefs.setStringList(
              'stu_notes', [for (final n in m['notes'] as List) sx(n)]);
        }
        await prefs.setString('stu_book', m['book'] as String);
        _restore();
        notifyListeners();
      } else if (hasBook) {
        await _pushCloud();
      }
    } catch (_) {}
  }

  /// بنرفع الحالة للحساب. لو النت قطع، بنسيب المحلي زي ما هو.
  Future<void> _pushCloud() async {
    if (_pushing) {
      _pushAgain = true;
      return;
    }
    _pushing = true;
    try {
      final u = Supabase.instance.client.auth.currentUser;
      if (u != null) {
        await Supabase.instance.client.from(_kTable).upsert({
          'user_id': u.id,
          'data': stateMap(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
    } catch (_) {
    } finally {
      _pushing = false;
      if (_pushAgain) {
        _pushAgain = false;
        await _pushCloud();
      }
    }
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  Map<String, dynamic> _base(String task, String text,
          {Map<String, dynamic>? extra}) =>
      {
        'task': task,
        'text': text,
        'stage': eduStage,
        'level': level,
        if (subject.isNotEmpty) 'subject': subject,
        ...?extra,
      };

  // ---------- عد تنازلي للامتحان ----------
  Duration? get examLeft {
    if (examAt == null) return null;
    final d = examAt!.difference(now());
    return d.isNegative ? Duration.zero : d;
  }

  Future<void> setExamInDays(int days) async {
    final d = days.clamp(0, 365);
    final n = now();
    examAt = DateTime(n.year, n.month, n.day)
        .add(Duration(days: d, hours: 8)); // الامتحان الساعة 8 الصبح تقريباً
    await _save();
    notifyListeners();
  }

  Future<void> clearExam() async {
    examAt = null;
    plan = null;
    await prefs.remove('stu_exam');
    notifyListeners();
  }

  // ---------- تحميل كتاب ----------
  Future<void> loadBookText(String text,
      {Uint8List? firstPhoto,
      String photoName = '',
      Map<String, dynamic>? library}) async {
    error = null;
    final t = text.trim();
    if (t.length < 80)
      return fail('النص قصير قوي. ابعت صفحات أكتر أو الصق نص أطول.');
    librarySource = library == null
        ? null
        : {
            for (final e in library.entries)
              if (e.key != 'text') e.key: e.value
          };
    firstImage = firstPhoto;
    firstImageName = photoName;
    final gen = ++_gen;
    _lastAction = () => loadBookText(text,
        firstPhoto: firstPhoto, photoName: photoName, library: library);
    _busy('بقرا الكتاب وبعمل الفهرس...');
    final parts = <Map<String, dynamic>>[];
    String? bt, title, ready;
    final ef = <dynamic>[];
    final windows = <String>[];
    for (var i = 0;
        i < t.length && windows.length < (library != null ? 1 : 5);
        i += (library != null ? 7000 : 20000)) {
      windows.add(t.substring(
          i, (i + (library != null ? 7000 : 20000)).clamp(0, t.length)));
    }
    for (var w = 0; w < windows.length; w++) {
      final r =
          await api.board(_base('toc', windows[w]), tries: 2, timeoutSec: 70);
      if (gen != _gen) return;
      if (!r.ok) {
        if (w == 0) return fail(r.error ?? 'مقدرتش أعمل الفهرس.');
        break; // نكتفي بالأجزاء اللي اتحللت
      }
      final j = r.data!;
      bt ??= sx(j['book_type']);
      title ??= sx(j['title']);
      ready ??= sx(j['ready_prompt']);
      if (j['parts'] is List)
        parts.addAll([for (final p in j['parts'] as List) mx(p)]);
      if (j['exam_focus'] is List) ef.addAll(j['exam_focus'] as List);
    }
    final parsed = Toc.fromJson({
      'book_type': bt,
      'title': title,
      'parts': parts,
      'exam_focus': ef,
      'ready_prompt': ready
    });
    if (parsed == null)
      return fail('مقدرتش أطلّع فهرس من النص ده. جرّب صور أوضح.');
    final nums = <TocPart>[
      for (var i = 0; i < parsed.parts.length; i++)
        TocPart(i + 1, parsed.parts[i].kind, parsed.parts[i].title,
            parsed.parts[i].pages, parsed.parts[i].summary)
    ];
    toc = Toc(parsed.bookType, parsed.title, nums, parsed.examFocus,
        parsed.readyPrompt);
    bookText = t;
    ministry = null;
    bookTitle = library != null
        ? sx(library['title'])
        : (parsed.title.isEmpty ? 'كتابي' : parsed.title);
    donePartsSet.clear();
    wrong.clear();
    plan = null;
    busy = null;
    stage = StuStage.confirm;
    await _save();
    notifyListeners();
  }

  /// صور صفحات أو PDF من الطالب: OCR على السيرفر، وبعدين الفهرس.
  Future<void> loadFromFiles(List<PickedFile> files, {String? pages}) async {
    if (files.isEmpty || busy != null) return;
    final gen = ++_gen;
    _lastAction = () => loadFromFiles(files, pages: pages);
    error = null;
    final buf = StringBuffer();
    for (var i = 0; i < files.length && i < 12; i++) {
      _busy(
          'بقرا ${files[i].mime == 'application/pdf' ? 'الملف' : 'صفحة ${i + 1} من ${files.length}'}...');
      final r = await api.extract(files[i].mime, files[i].bytes,
          pages: files[i].mime == 'application/pdf' ? pages : null);
      if (gen != _gen) return;
      if (!r.ok) {
        if (buf.isEmpty) return fail(r.error ?? 'مقدرتش أقرا الملف.');
        break;
      }
      buf.writeln(sx(r.data!['text']));
      buf.writeln();
    }
    if (gen != _gen) return;
    final first = files.first;
    await loadBookText(buf.toString(),
        firstPhoto: first.mime == 'application/pdf' ? null : first.bytes,
        photoName: first.name);
  }

  void confirmBook(bool yes) {
    if (yes) {
      stage = StuStage.toc;
    } else {
      toc = null;
      bookText = '';
      ministry = null;
      firstImage = null;
      prefs.remove('stu_book');
      stage = StuStage.home;
    }
    notifyListeners();
  }

  void goHome() {
    stack.clear();
    pendingErase = false;
    keepWaiting = false;
    stage = StuStage.home;
    notifyListeners();
  }

  void openToc() {
    if (!hasBook) return;
    stack.clear();
    stage = StuStage.toc;
    notifyListeners();
  }

  // ---------- نص الدرس من الكتاب ----------
  int _partStart(int i) {
    final p = toc!.parts[i];
    final t = bookText;
    var k = t.indexOf(p.title);
    if (k < 0 && p.title.length > 10) k = t.indexOf(p.title.substring(0, 10));
    if (k < 0) k = (t.length * i / toc!.parts.length).floor();
    return k;
  }

  String partText(int i, {int offset = 0}) {
    final s = _partStart(i);
    var e = i + 1 < toc!.parts.length ? _partStart(i + 1) : bookText.length;
    if (e <= s) e = (s + kChunk * 3).clamp(0, bookText.length);
    final from = (s + offset).clamp(0, bookText.length);
    final to = (from + kChunk).clamp(0, e > from ? e : bookText.length);
    return bookText.substring(
        from, to > from ? to : (from + kChunk).clamp(0, bookText.length));
  }

  bool partHasMore(int i, int offset) {
    if (isMinistry) return _ministryHasMore(i, offset);
    final s = _partStart(i);
    final e = i + 1 < toc!.parts.length ? _partStart(i + 1) : bookText.length;
    return e > s && s + offset + kChunk < e;
  }

  // ---------- الدروس ----------
  Future<void> startPart(int i, {int offset = 0}) async {
    final gen = ++_gen;
    _lastAction = () => startPart(i, offset: offset);
    if (isMinistry && hasBook && i >= 0 && i < toc!.parts.length) {
      return _startMinistryPart(i, offset);
    }
    if (librarySource != null)
      return fail(
          'شرح فصول النسخة المحمّلة مقفول مؤقتاً: لسه مقدرتش أحدد نص الفصل بعيد عن الفهرس. ارفع صفحات الفصل مباشرة، أو ارجع واسأل سؤال عام من غير نسبته للكتاب.');
    if (!hasBook || i < 0 || i >= toc!.parts.length) return;
    error = null;
    _busy('بجهّز الدرس على السبورة...');
    final txt = partText(i, offset: offset);
    final r =
        await api.board(_base('lesson', txt), tries: 2, timeoutSec: 85);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أجهّز الدرس.');
    final l = Lesson.fromJson(r.data!);
    if (l == null) return fail('الدرس رجع فاضي. جرّب تاني.');
    stack.clear();
    _remember('stu_last_lesson', l.title.isEmpty ? toc!.parts[i].title : l.title);
    stack.add(Player(
        l.title.isEmpty ? toc!.parts[i].title : l.title, l.steps, l.check,
        sourceText: txt, partIndex: i, textOffset: offset));
    _resetBoardFlags();
    busy = null;
    stage = StuStage.lesson;
    notifyListeners();
  }

  Future<void> startLibraryExcerpt(int start, int end) async {
    if (librarySource == null ||
        start < 0 ||
        end > bookText.length ||
        end <= start ||
        end - start > 3000) return fail('حدود المقتطف مش صحيحة.');
    final txt = bookText.substring(start, end);
    if (txt.length < 300) return fail('المقتطف قصير. اختار جزء فيه شرح فعلي.');
    final gen = ++_gen;
    _lastAction = () => startLibraryExcerpt(start, end);
    error = null;
    _busy('بشرح المقتطف المحدد بس...');
    final r = await api.board(
        _base('lesson', txt, extra: {
          'style':
              'التزم بالمقتطف فقط، لا تدّعي شرح الفصل كله. ممنوع توقع الامتحان أو أهميته أو شيوع سؤال فيه. لو فيه خطأ OCR أو تناقض في الحساب وضحه ولا تكرره كحقيقة. كل مثال إضافي لازم يتسمى مثال توضيحي من عندك مش من الكتاب.'
        }),
        tries: 2);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أشرح المقتطف.');
    final l = Lesson.fromJson(r.data!);
    if (l == null) return fail('رجع شرح فاضي.');
    final output = l.steps
        .map((x) => x.say + ' ' + x.ops.map((o) => o.t).join(' '))
        .join(' ');
    if (RegExp(r'امتحان|متوقع|exam|frequently tested', caseSensitive: false)
        .hasMatch(output))
      return fail(
          'الشرح رجع بادعاء عن الامتحان مش مثبت في المقتطف، فمش هعرضه. جرّب تاني.');
    final steps = [
      for (final step in l.steps)
        BoardStep(
            step.id,
            step.say,
            step.ops.any((o) => [
                      'write',
                      'box',
                      'math',
                      'draw',
                      'table',
                      'split'
                    ].contains(o.op))
                ? step.ops
                : [
                    ...step.ops,
                    BoardOp('write', {'t': step.say, 'at': 'mid'})
                  ],
            step.src)
    ];
    stack.clear();
    stack.add(Player('مقتطف من ' + bookTitle, steps, l.check, sourceText: txt));
    librarySource!['excerpt_start'] = start;
    librarySource!['excerpt_end'] = end;
    _resetBoardFlags();
    busy = null;
    stage = StuStage.lesson;
    notifyListeners();
  }

  Future<void> continuePart() async {
    final p = stack.isEmpty ? null : stack.first;
    if (p == null || p.partIndex == null) return;
    await startPart(p.partIndex!, offset: p.textOffset + kChunk);
  }

  Future<void> startTopic(String question) async {
    final q = question.trim();
    if (q.length < 2) return;
    final gen = ++_gen;
    _lastAction = () => startTopic(q);
    error = null;
    _busy('بجهّز الشرح...');
    final r = await api.board({
      'task': 'topic',
      'topic': q,
      'stage': eduStage,
      'level': level,
      if (subject.isNotEmpty) 'subject': subject
    }, tries: 2, timeoutSec: 50);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أجهّز الشرح.');
    final l = Lesson.fromJson(r.data!);
    if (l == null) return fail('الشرح رجع فاضي. جرّب تاني.');
    stack.clear();
    _remember('stu_last_lesson', l.title.isEmpty ? q : l.title);
    stack.add(Player(l.title.isEmpty ? q : l.title, l.steps, l.check,
        general: true,
        sourceText: '$q\n${l.steps.map((s) => s.say).join(' ')}'));
    _resetBoardFlags();
    busy = null;
    stage = StuStage.lesson;
    notifyListeners();
  }

  void _resetBoardFlags() {
    pendingErase = false;
    keepWaiting = false;
    _erasedOk = false;
  }

  // ---------- التنقل بين الخطوات + إذن المسح ----------
  void next() {
    final p = player;
    if (p == null || pendingErase || keepWaiting) return;
    if (p.atEnd) return;
    final nx = p.steps[p.idx + 1];
    if (nx.hasErase && boardAt(p.steps, p.idx).isNotEmpty && !_erasedOk) {
      pendingErase = true; // لازم نسأل الطالب قبل المسح
      notifyListeners();
      return;
    }
    _erasedOk = false;
    p.idx++;
    notifyListeners();
  }

  void prev() {
    final p = player;
    if (p == null || pendingErase || keepWaiting) return;
    if (p.idx > 0) p.idx--;
    notifyListeners();
  }

  /// الطالب رد على "أمسح السبورة؟": keep=true يعني استنى عايز أكتب ملاحظات
  void answerErase({required bool keep}) {
    if (!pendingErase) return;
    pendingErase = false;
    if (keep) {
      keepWaiting = true;
    } else {
      _erasedOk = true;
      next();
    }
    notifyListeners();
  }

  /// الطالب خلّص ملاحظاته
  void keepDone({bool saveNote = false}) {
    final p = player;
    if (p == null || !keepWaiting) return;
    if (saveNote) saveBoardAsNote();
    keepWaiting = false;
    _erasedOk = true;
    next();
  }

  void saveBoardAsNote() {
    final p = player;
    if (p == null) return;
    final txt = boardAt(p.steps, p.idx)
        .map((e) => e.plain)
        .where((e) => e.trim().isNotEmpty)
        .join('\n');
    if (txt.trim().isEmpty) return;
    notes.insert(0, '${p.title}\n$txt');
    if (notes.length > 40) notes.removeLast();
    _save();
    notifyListeners();
  }

  // ---------- مفهمتش / بسّطها / مسألة تانية ----------
  List<Map<String, dynamic>> _stepsJson(Player p) =>
      [for (final s in p.steps) s.toJson()];

  Future<void> _detour(
      String task, String label, Map<String, dynamic> extra) async {
    final p = player;
    if (p == null || busy != null) return;
    final gen = ++_gen;
    _lastAction = () => _detour(task, label, extra);
    error = null;
    _busy(label);
    final r = await api.board(
        _base(
            task,
            p.sourceText.isEmpty
                ? p.steps.map((s) => s.say).join('\n')
                : p.sourceText,
            extra: extra),
        tries: 2);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أعمل ده دلوقتي.');
    List<BoardStep> steps;
    if (task == 'repeat') {
      final j = r.data!;
      final prob = sx(j['problem']);
      final hints = slist(j['hints']);
      steps = [
        BoardStep(1, 'جرّب تحل المسألة دي بنفسك الأول:', [
          BoardOp('box', {'op': 'box', 't': prob})
        ]),
        for (var i = 0; i < hints.length; i++)
          BoardStep(2 + i, 'تلميح ${i + 1}: ${hints[i]}', const []),
        ...parseSteps(j['steps']),
        BoardStep(99, 'الإجابة النهائية: ${sx(j['answer'])}', [
          BoardOp('write', {
            'op': 'write',
            't': 'الإجابة: ${sx(j['answer'])}',
            'at': 'bottom'
          })
        ]),
      ];
      steps = [
        for (var i = 0; i < steps.length; i++)
          BoardStep(i + 1, steps[i].say, steps[i].ops, steps[i].src)
      ];
    } else {
      steps = parseSteps(r.data!['steps']);
    }
    if (steps.isEmpty) return fail('الرد رجع فاضي. جرّب تاني.');
    stack.add(Player(
        task == 'repeat'
            ? 'مسألة تدريب'
            : (task == 'simplify'
                ? 'شرح مبسّط'
                : (task == 'ask' ? 'ردّ على سؤالك' : 'شرح تاني')),
        steps,
        const [],
        detour: true,
        general: p.general,
        sourceText: p.sourceText));
    _resetBoardFlags();
    busy = null;
    notifyListeners();
  }

  Future<void> reexplain() {
    final p = player!;
    return _detour('reexplain', 'هشرحها بطريقة تانية...',
        {'steps': _stepsJson(p), 'step': p.idx + 1});
  }

  Future<void> simplify() => _detour('simplify', 'ببسّطها...', {});
  Future<void> repeatProblem() {
    final p = player!;
    final cur = p.steps[p.idx];
    return _detour(
        'repeat', 'بجهّز مسألة شبهها...', {'original_answer': cur.say});
  }

  void backFromDetour() {
    if (stack.length > 1 && stack.last.detour) {
      stack.removeLast();
      _resetBoardFlags();
      notifyListeners();
    }
  }

  // ---------- الاختبار بعد الدرس ----------
  String _norm(String s) => s
      .replaceAll(RegExp(r'[\u064B-\u065F\s]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .toLowerCase();

  Future<void> startQuiz() async {
    final p = stack.isEmpty ? null : stack.first;
    if (p == null || busy != null) return;
    final gen = ++_gen;
    _lastAction = startQuiz;
    error = null;
    _busy('بجهّز أسئلة على الدرس...');
    final txt = p.sourceText.isEmpty
        ? p.steps.map((s) => s.say).join('\n')
        : p.sourceText;
    final r = await api.board(_base('quiz', txt), tries: 2);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أجهّز الأسئلة.');
    final qs = Question.list(r.data!['questions']);
    if (qs.isEmpty) return fail('الأسئلة رجعت فاضية. جرّب تاني.');
    _openQuiz(qs, mock: false);
  }

  Future<void> startMock() async {
    if (librarySource != null)
      return fail(
          'اختبار الكتاب المحمّل مقفول لحد تحديد نص الفصول بدقة. ارفع صفحات الدرس مباشرة.');
    if (!hasBook || busy != null) return;
    final gen = ++_gen;
    _lastAction = startMock;
    error = null;
    _busy('بجهّز الامتحان التجريبي...');
    final sample = StringBuffer();
    final n = toc!.parts.length;
    if (isMinistry) {
      sample.write(await _ministrySample());
    } else {
      final per = (9000 / n).floor().clamp(300, 1800);
      for (var i = 0; i < n && sample.length < 9000; i++) {
        final s = _partStart(i);
        sample.writeln(
            bookText.substring(s, (s + per).clamp(0, bookText.length)));
      }
    }
    if (sample.isEmpty) return fail('مقدرتش أجيب نص الكتاب للامتحان. جرّب تاني.');
    if (gen != _gen) return;
    final r = await api
        .board(_base('mock', sample.toString(), extra: {'n': 10}), tries: 2);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أجهّز الامتحان.');
    final qs = Question.list(r.data!['questions']);
    if (qs.length < 3) return fail('الامتحان رجع ناقص. جرّب تاني.');
    _openQuiz(qs, mock: true);
  }

  void _openQuiz(List<Question> qs, {required bool mock}) {
    quiz = qs;
    isMock = mock;
    answers.clear();
    marks = null;
    notesPerQ = [];
    score = null;
    busy = null;
    stage = StuStage.quiz;
    notifyListeners();
  }

  void answer(int i, String a) {
    answers[i] = a;
    notifyListeners();
  }

  Future<void> submitQuiz() async {
    if (busy != null) return;
    final gen = ++_gen;
    _lastAction = submitQuiz;
    _busy('بصحّح...');
    final m = List<bool>.filled(quiz.length, false);
    final nts = List<String>.filled(quiz.length, '');
    final toGrade = <Map<String, dynamic>>[];
    final idxs = <int>[];
    for (var i = 0; i < quiz.length; i++) {
      final q = quiz[i];
      final a = (answers[i] ?? '').trim();
      if (a.isEmpty) continue;
      if (q.isMcq) {
        m[i] = _norm(a) == _norm(q.answer);
      } else if (_norm(a) == _norm(q.answer)) {
        m[i] = true;
      } else {
        toGrade.add({'q': q.q, 'answer': q.answer, 'student': a});
        idxs.add(i);
      }
    }
    if (toGrade.isNotEmpty) {
      final r = await api.board({'task': 'grade', 'items': toGrade}, tries: 2);
      if (gen != _gen) return;
      if (!r.ok) {
        busy = null;
        error = 'مقدرتش أصحّح الإجابات القصيرة. دوس تاني.';
        notifyListeners();
        return; // مفيش تصحيح مزيّف: الطالب يعيد المحاولة
      }
      final res = r.data!['results'];
      if (res is List) {
        for (final x in res) {
          final mm = mx(x);
          final k = ix(mm['i'], -1);
          if (k >= 0 && k < idxs.length) {
            m[idxs[k]] = mm['correct'] == true;
            nts[idxs[k]] = sx(mm['note']);
          }
        }
      }
    }
    marks = m;
    notesPerQ = nts;
    final right = m.where((e) => e).length;
    score = isMock ? (right * 100 / quiz.length).round() : right;
    _remember('stu_last_score',
        isMock ? 'امتحان تجريبي $score من 100' : 'اختبار قصير $right من ${quiz.length}');
    for (var i = 0; i < quiz.length; i++) {
      if (!m[i]) {
        wrong.add(WrongAnswer(
            quiz[i].q, quiz[i].answer, answers[i] ?? '', quiz[i].topic));
      }
    }
    if (!isMock &&
        stack.isNotEmpty &&
        stack.first.partIndex != null &&
        right >= (quiz.length * 0.6).ceil()) {
      donePartsSet.add(stack.first.partIndex!);
    }
    await _save();
    busy = null;
    stage = StuStage.results;
    notifyListeners();
  }

  // ---------- نقط الضعف والمراجعة ----------
  Future<void> loadWeak() async {
    if (wrong.isEmpty || busy != null) return;
    final gen = ++_gen;
    _lastAction = loadWeak;
    _busy('بحلل غلطاتك...');
    final r = await api.board(
        _base('weak', '', extra: {
          'wrong': [for (final w in wrong.take(30)) w.toJson()]
        }),
        tries: 3);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أحلل الغلطات.');
    final wp = r.data!['weak_points'];
    weakPoints = wp is List ? [for (final x in wp) mx(x)] : [];
    busy = null;
    notifyListeners();
  }

  /// اشرحلي غلطة معينة على السبورة
  Future<void> explainWrong(WrongAnswer w) async {
    if (busy != null) return;
    final gen = ++_gen;
    _lastAction = () => explainWrong(w);
    error = null;
    _busy('بشرحلك الغلطة...');
    final ctx =
        'السؤال: ${w.q}\nالإجابة الصحيحة: ${w.correct}\nإجابة الطالب (غلط): ${w.student}';
    final r = await api.board(_base('simplify', ctx), tries: 2);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أشرحها دلوقتي.');
    final steps = parseSteps(r.data!['steps']);
    if (steps.isEmpty) return fail('الشرح رجع فاضي.');
    stack
      ..clear()
      ..add(Player('تصحيح غلطة', steps, const [],
          sourceText: ctx, general: !hasBook));
    _resetBoardFlags();
    busy = null;
    stage = StuStage.lesson;
    notifyListeners();
  }

  // ---------- خطة الامتحان ----------
  Future<void> buildPlan() async {
    if (examAt == null || busy != null) return;
    final gen = ++_gen;
    _lastAction = buildPlan;
    error = null;
    _busy('بعمل خطة للامتحان...');
    final days = (examLeft!.inHours / 24).ceil().clamp(1, 60);
    final partsTxt = hasBook
        ? toc!.parts
            .map((p) =>
                '${p.n}. ${p.title}${p.summary.isEmpty ? '' : ' - ${p.summary}'}')
            .join('\n')
        : '';
    final focus = hasBook ? toc!.examFocus.join('، ') : '';
    final r = await api.board(
        _base('exam_plan',
            'فهرس الكتاب:\n$partsTxt\nنقط مهمة للامتحان: $focus\nاتذاكر منها: ${donePartsSet.join(',')}',
            extra: {
              'exam_days': days,
              'exams': [
                {
                  'subject': hasBook
                      ? bookTitle
                      : (subject.isEmpty ? 'المادة' : subject),
                  'date_in_days': days
                }
              ],
              'wrong': [for (final w in wrong.take(20)) w.toJson()],
            }),
        tries: 2);
    if (gen != _gen) return;
    if (!r.ok) return fail(r.error ?? 'مقدرتش أعمل الخطة.');
    final j = r.data!;
    List<Map<String, String>> ml(dynamic v) => v is List
        ? [
            for (final x in v)
              {for (final e in mx(x).entries) e.key: sx(e.value)}
          ]
        : [];
    plan = PlanData(
        ml(j['do']),
        ml(j['skip']),
        j['plan'] is List ? [for (final x in j['plan'] as List) mx(x)] : [],
        slist(j['tips']));
    busy = null;
    stage = StuStage.plan;
    notifyListeners();
  }
}

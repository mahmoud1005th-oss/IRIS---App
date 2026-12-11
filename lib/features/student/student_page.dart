import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'student_api.dart';
import 'student_library.dart';
import 'student_excerpt.dart';
import 'student_board.dart';
import 'student_controller.dart';
import 'student_models.dart';

const Color _bg = Color(0xFF0B0F14);
const Color _card = Color(0xFF151C24);
const Color _accent = Color(0xFF9DB9CE);
const Color _gold = Color(0xFFFFE082);

typedef PickFn = Future<List<PickedFile>> Function(bool pdf);

Future<List<PickedFile>> defaultPick(bool pdf) async {
  final r = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: pdf ? ['pdf'] : ['jpg', 'jpeg', 'png', 'webp', 'heic'],
    allowMultiple: !pdf,
    withData: true,
  );
  if (r == null) return [];
  return [
    for (final f in r.files)
      if (f.bytes != null) PickedFile(f.name, f.bytes!)
  ];
}

class StudentPage extends StatefulWidget {
  final String name;
  final StudentController? controller; // للاختبارات
  final PickFn pick;
  final VoidCallback? onSignOut; // في تطبيق الطالب بس
  const StudentPage(
      {super.key,
      this.name = '',
      this.controller,
      this.pick = defaultPick,
      this.onSignOut});
  @override
  State<StudentPage> createState() => _StudentPageState();
}

class _StudentPageState extends State<StudentPage> {
  StudentController? _c;
  final _q = TextEditingController();
  final _askC = TextEditingController();
  bool _female = false; // الأستاذة ندى لو الجنس اللي اختاره عند التسجيل أنثى، وإلا الأستاذ شاكر

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() => _female = p.getString('iris_gender') == 'female');
    }).catchError((_) {});
    if (widget.controller != null) {
      _c = widget.controller;
      _c!.syncFromCloud();
    } else {
      SharedPreferences.getInstance().then((p) {
        if (!mounted) return;
        final c = StudentController(StudentApi(), p, userName: widget.name);
        setState(() => _c = c);
        c.syncFromCloud();
      });
    }
  }

  @override
  void dispose() {
    _q.dispose();
    if (widget.controller == null) _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: c == null
              ? const Center(child: CircularProgressIndicator())
              : ListenableBuilder(
                  listenable: c, builder: (ctx, _) => _body(ctx, c)),
        ),
      ),
    );
  }

  Widget _body(BuildContext ctx, StudentController c) {
    Widget content;
    switch (c.stage) {
      case StuStage.home:
        content = _home(ctx, c);
        break;
      case StuStage.confirm:
        content = _confirm(c);
        break;
      case StuStage.toc:
        content = _toc(c);
        break;
      case StuStage.lesson:
        content = _lesson(ctx, c);
        break;
      case StuStage.quiz:
        content = _quiz(c);
        break;
      case StuStage.results:
        content = _results(c);
        break;
      case StuStage.plan:
        content = _plan(c);
        break;
    }
    return Stack(children: [
      Column(children: [
        _header(ctx, c),
        if (c.examAt != null) ExamBar(controller: c),
        Expanded(child: content),
        if (c.error != null) _errorBar(c),
      ]),
      if (c.busy != null) _busyOverlay(c),
    ]);
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(m, textDirection: TextDirection.rtl)));
  }

  Widget _header(BuildContext ctx, StudentController c) {
    final home = c.stage == StuStage.home;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(children: [
        IconButton(
          key: const Key('stu_back'),
          icon: const Icon(Icons.arrow_forward_ios_rounded,
              color: Colors.white70, size: 20),
          onPressed: () {
            if (home) {
              Navigator.maybePop(ctx);
            } else if (c.stage == StuStage.lesson &&
                c.stack.length > 1 &&
                c.stack.last.detour) {
              c.backFromDetour();
            } else if (c.stage == StuStage.lesson && c.hasBook) {
              c.openToc();
            } else {
              c.goHome();
            }
          },
        ),
        const Expanded(
            child: Text('وضع الطالب',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700))),
        if (widget.onSignOut != null)
          IconButton(
            key: const Key('stu_signout'),
            tooltip: 'خروج',
            icon: const Icon(Icons.logout_rounded,
                color: Colors.white54, size: 20),
            onPressed: widget.onSignOut,
          ),
        IconButton(
          key: const Key('stu_notes'),
          icon: Badge(
              isLabelVisible: c.notes.isNotEmpty,
              label: Text('${c.notes.length}'),
              child: const Icon(Icons.sticky_note_2_outlined,
                  color: Colors.white70)),
          onPressed: () => _notesSheet(ctx, c),
        ),
      ]),
    );
  }

  /// بلاغ عن غلط في الشرح: بيتخزن في حساب الطالب.
  void _reportSheet(BuildContext ctx, StudentController c) {
    final t = TextEditingController();
    showModalBottomSheet(
      context: ctx,
      backgroundColor: _card,
      isScrollControlled: true,
      builder: (sh) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 16 + MediaQuery.of(sh).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('فيه غلط في الشرح؟',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text(
                'اكتب الغلط اللي لقيته، والبلاغ بيوصل ومعاه اسم الدرس والخطوة.',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              key: const Key('stu_report_text'),
              controller: t,
              minLines: 2,
              maxLines: 4,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                  hintText: 'مثلاً: القانون مكتوب غلط، أو الرقم مش مظبوط',
                  hintStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF1E2833),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('stu_report_send'),
                style: FilledButton.styleFrom(
                    backgroundColor: _accent, foregroundColor: Colors.black),
                onPressed: () async {
                  final ok = await c.reportProblem(t.text);
                  if (!sh.mounted) return;
                  Navigator.pop(sh);
                  _snack(ok
                      ? 'وصل البلاغ، شكراً. هنراجعه.'
                      : 'مقدرتش أبعت البلاغ. لو بتستخدم من غير حساب، سجّل دخولك الأول.');
                },
                child: const Text('ابعت البلاغ'),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  void _notesSheet(BuildContext ctx, StudentController c) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: _card,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: c.notes.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(30),
                child: Text('مفيش ملاحظات محفوظة لسه.',
                    style: TextStyle(color: Colors.white70)))
            : ListView(padding: const EdgeInsets.all(16), children: [
                for (final n in c.notes)
                  Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: kBoardBg,
                          borderRadius: BorderRadius.circular(12)),
                      child: Text(n,
                          style: const TextStyle(color: kChalk, height: 1.5)))
              ]),
      ),
    );
  }

  Widget _errorBar(StudentController c) => Container(
        width: double.infinity,
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFF3B1F1F),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(
              child: Text(c.error!,
                  key: const Key('stu_error'),
                  style:
                      const TextStyle(color: Color(0xFFFFB4AB), height: 1.4))),
          if (c.canRetry)
            TextButton(
                key: const Key('stu_retry'),
                onPressed: c.retryLast,
                child: const Text('جرّب تاني',
                    style: TextStyle(color: Colors.white))),
          IconButton(
              icon: const Icon(Icons.close, color: Colors.white70, size: 18),
              onPressed: c.clearError),
        ]),
      );

  Widget _busyOverlay(StudentController c) => Positioned.fill(
        child: Container(
          color: const Color(0xCC000000),
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
            decoration: BoxDecoration(
                color: _card, borderRadius: BorderRadius.circular(16)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(color: _accent),
              const SizedBox(height: 14),
              Text(c.busy ?? '',
                  key: const Key('stu_busy'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16)),
              const SizedBox(height: 6),
              Text(c.slowNote ?? 'ممكن ياخد لحد دقيقة',
                  key: const Key('stu_slow'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 10),
              TextButton(
                  key: const Key('stu_cancel'),
                  onPressed: c.cancelWait,
                  child: const Text('إلغاء',
                      style: TextStyle(color: Colors.white70))),
            ]),
          ),
        ),
      );

  // ---------------- الرئيسية ----------------
  Widget _chips(List<String> opts, String cur, void Function(String) on) =>
      Wrap(spacing: 8, runSpacing: 6, children: [
        for (final o in opts)
          ChoiceChip(
            label: Text(o),
            selected: o == cur,
            onSelected: (_) => on(o),
            selectedColor: _accent,
            labelStyle:
                TextStyle(color: o == cur ? Colors.black : Colors.white70),
            backgroundColor: const Color(0xFF1E2833),
          ),
      ]);

  Widget _cardBox(String title, List<Widget> kids, {String? sub, Key? key}) =>
      Container(
        key: key,
        margin: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: _card, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700)),
          if (sub != null)
            Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(sub,
                    style: const TextStyle(
                        color: Colors.white54, fontSize: 12.5, height: 1.4))),
          const SizedBox(height: 10),
          ...kids,
        ]),
      );

  Widget _btn(String t, VoidCallback? f,
          {Key? key, bool primary = false, IconData? icon}) =>
      ElevatedButton.icon(
        key: key,
        onPressed: f,
        icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18),
        label: Text(t),
        style: ElevatedButton.styleFrom(
          backgroundColor: primary ? _accent : const Color(0xFF1E2833),
          foregroundColor: primary ? Colors.black : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  Widget _home(BuildContext ctx, StudentController c) {
    return ListView(padding: const EdgeInsets.only(bottom: 20), children: [
      if (c.greeting.isNotEmpty)
        Padding(
          key: const Key('stu_greeting'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(c.greeting,
              style: const TextStyle(
                  color: Colors.white, fontSize: 14.5, height: 1.5)),
        ),
      _cardBox(
          'مرحلتك ومستواك',
          [
            _chips(const ['ابتدائي', 'إعدادي', 'ثانوي', 'جامعي'], c.eduStage,
                (v) => c.setProfile(edu: v)),
            const SizedBox(height: 8),
            _chips(const ['ضعيف', 'متوسط', 'قوي'], c.level,
                (v) => c.setProfile(lvl: v)),
          ],
          sub: 'الشرح بيتظبط على مرحلتك ومستواك في المادة'),
      _cardBox(
          'اسأل أي سؤال',
          [
            TextField(
              key: const Key('stu_topic'),
              controller: _q,
              style: const TextStyle(color: Colors.white),
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(
                  hintText: 'مثلاً: اشرحلي الجاذبية وقوانين نيوتن',
                  hintStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF1E2833),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 8),
            _btn('اشرحلي على السبورة', () {
              final t = _q.text;
              FocusScope.of(ctx).unfocus();
              c.startTopic(t);
            },
                key: const Key('stu_topic_go'),
                primary: true,
                icon: Icons.draw_outlined),
          ],
          sub:
              'من غير كتاب. ده شرح عام من معلومات IRIS، مش من كتاب معين، وممكن يغلط، راجعه مع مدرسك أو كتابك.'),
      _cardBox(
          'كتابي',
          [
            Wrap(spacing: 8, runSpacing: 8, children: [
              _btn('ابحث عن كتاب', () async {
                final b = await Navigator.push<Map<String, dynamic>>(ctx,
                    MaterialPageRoute(builder: (_) => LibraryPage(api: c.api)));
                if (b != null) await c.loadBookText('${b['text']}', library: b);
              },
                  key: const Key('stu_library'),
                  primary: true,
                  icon: Icons.search),
              _btn('كتب الوزارة (3 إعدادي)', c.loadMinistry,
                  key: const Key('stu_ministry'), icon: Icons.menu_book_outlined),
              _btn('الصق نص', () => _pasteDialog(ctx, c),
                  key: const Key('stu_paste'), icon: Icons.content_paste),
              _btn('صور صفحات',
                  () async => c.loadFromFiles(await widget.pick(false)),
                  key: const Key('stu_photos'),
                  icon: Icons.photo_library_outlined),
              _btn('ملف PDF', () => _pdfDialog(ctx, c),
                  key: const Key('stu_pdf'),
                  icon: Icons.picture_as_pdf_outlined),
            ]),
            const SizedBox(height: 8),
            const Text(
                'ابحث في Gutenberg وOpen Library وInternet Archive. التحميل حسب إتاحة النص وحقوق استخدامه، مش كل الكتب متاحة.',
                key: Key('stu_nolib'),
                style: TextStyle(
                    color: Color(0xFFFFCC80), fontSize: 12.5, height: 1.4)),
            if (c.hasBook) ...[
              const Divider(color: Colors.white12, height: 22),
              Text('كتابك الحالي: ${c.bookTitle}',
                  style: const TextStyle(color: Colors.white)),
              Text(
                  'خلصت ${c.donePartsSet.length} من ${c.toc!.parts.length} دروس',
                  style:
                      const TextStyle(color: Colors.white54, fontSize: 12.5)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _btn('فهرس الكتاب', c.openToc,
                    key: const Key('stu_open_toc'),
                    primary: true,
                    icon: Icons.list_alt),
                _btn('امتحان تجريبي من 100', c.startMock,
                    key: const Key('stu_mock'), icon: Icons.quiz_outlined),
              ]),
            ],
          ],
          sub: 'ارفع كتابك وآيرس يطلّع الوحدات والدروس ويشرحها'),
      _cardBox(
          'امتحاني',
          [
            Wrap(spacing: 8, runSpacing: 8, children: [
              _btn(c.examAt == null ? 'امتحاني فاضل كام يوم؟' : 'غيّر الموعد',
                  () => _examDialog(ctx, c),
                  key: const Key('stu_exam'),
                  icon: Icons.timer_outlined,
                  primary: c.examAt == null),
              if (c.examAt != null)
                _btn('خطة المذاكرة', c.buildPlan,
                    key: const Key('stu_plan'), icon: Icons.checklist_rtl),
              if (c.examAt != null)
                _btn('شيل العدّاد', c.clearExam, icon: Icons.close),
            ]),
          ],
          sub: 'هيظهر عدّاد تنازلي باسمك، وخطة بالأولويات'),
      if (c.wrong.isNotEmpty)
        _cardBox('غلطاتي (${c.wrong.length})', [
          _btn('حلّل نقط ضعفي', () async {
            await c.loadWeak();
            if (c.weakPoints.isNotEmpty && ctx.mounted) _weakDialog(ctx, c);
          }, key: const Key('stu_weak'), icon: Icons.insights_outlined),
        ]),
    ]);
  }

  void _weakDialog(BuildContext ctx, StudentController c) {
    showDialog(
      context: ctx,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: const Text('نقط ضعفك', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final w in c.weakPoints)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                          '• ${sx(w['topic'])}: ${sx(w['why'])}\nالحل: ${sx(w['fix'])}',
                          style: const TextStyle(
                              color: Colors.white70, height: 1.5)),
                    ),
                ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))
          ],
        ),
      ),
    );
  }

  Future<void> _pasteDialog(BuildContext ctx, StudentController c) async {
    final t = TextEditingController();
    final r = await showDialog<String>(
      context: ctx,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: const Text('الصق نص الكتاب',
              style: TextStyle(color: Colors.white)),
          content: TextField(
              key: const Key('stu_paste_field'),
              controller: t,
              maxLines: 8,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                  hintText: 'الصق هنا...',
                  hintStyle: TextStyle(color: Colors.white38))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            TextButton(
                key: const Key('stu_paste_ok'),
                onPressed: () => Navigator.pop(ctx, t.text),
                child: const Text('ابدأ'))
          ],
        ),
      ),
    );
    if (r != null && r.trim().isNotEmpty) await c.loadBookText(r);
  }

  Future<void> _pdfDialog(BuildContext ctx, StudentController c) async {
    final from = TextEditingController(text: '1'),
        to = TextEditingController(text: '12');
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: const Text('ملف PDF', style: TextStyle(color: Colors.white)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'هقرا الصفحات دي بس (حد أقصى حوالي 20 صفحة في المرة، والملف لحد 14 ميجا). الرفع بيستهلك إنترنت بحجم الملف.',
                style: TextStyle(
                    color: Colors.white70, fontSize: 13, height: 1.4)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                  child: TextField(
                      controller: from,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'من صفحة'))),
              const SizedBox(width: 10),
              Expanded(
                  child: TextField(
                      controller: to,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration:
                          const InputDecoration(labelText: 'لحد صفحة'))),
            ]),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('اختار الملف'))
          ],
        ),
      ),
    );
    if (ok != true) return;
    var a = int.tryParse(from.text.trim()) ?? 1,
        b = int.tryParse(to.text.trim()) ?? 12;
    if (a < 1) a = 1;
    if (b < a) b = a;
    if (b - a > 19) b = a + 19;
    final files = await widget.pick(true);
    await c.loadFromFiles(files, pages: '$a-$b');
  }

  Future<void> _examDialog(BuildContext ctx, StudentController c) async {
    final t = TextEditingController();
    final r = await showDialog<int>(
      context: ctx,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _card,
          title: const Text('امتحانك فاضل كام يوم؟',
              style: TextStyle(color: Colors.white)),
          content: TextField(
              key: const Key('stu_days_field'),
              controller: t,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                  hintText: 'عدد الأيام، مثلاً 14',
                  hintStyle: TextStyle(color: Colors.white38))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            TextButton(
                key: const Key('stu_days_ok'),
                onPressed: () =>
                    Navigator.pop(ctx, int.tryParse(t.text.trim())),
                child: const Text('ابدأ العدّاد'))
          ],
        ),
      ),
    );
    if (r != null) {
      await c.setExamInDays(r);
      await c.buildPlan();
    }
  }

  // ---------------- تأكيد الكتاب ----------------
  Widget _confirm(StudentController c) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('ده كتابك؟',
          style: TextStyle(
              color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Text(c.bookTitle,
          key: const Key('stu_confirm_title'),
          style: const TextStyle(color: _gold, fontSize: 18)),
      const SizedBox(height: 10),
      if (c.firstImage != null)
        ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(c.firstImage!,
                height: 260,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox.shrink())),
      const SizedBox(height: 8),
      Text(
          c.librarySource != null
              ? 'النسخة اتراجعت من مصدرها. الفهرس ده مولّد من النص المحمّل، وممكن يكون جزئي. راجع عناوينه قبل الشرح.'
              : 'دي أول صفحة بعتّها، مش غلاف مؤكد. اتأكد بنفسك من العنوان والطبعة والترم قبل ما نكمل، لأن آيرس مش بيقدر يتأكد من الطبعة.',
          style:
              TextStyle(color: Color(0xFFFFCC80), fontSize: 13, height: 1.5)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
            child: _btn('أيوه ده هو', () => c.confirmBook(true),
                key: const Key('stu_confirm_yes'), primary: true)),
        const SizedBox(width: 10),
        Expanded(
            child: _btn('لا، مش هو', () => c.confirmBook(false),
                key: const Key('stu_confirm_no'))),
      ]),
    ]);
  }

  // ---------------- الفهرس ----------------
  Widget _toc(StudentController c) {
    final t = c.toc!;
    return ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
        children: [
          if (c.librarySource != null)
            _btn('اختار مقتطف فعلي للشرح', () async {
              final r = await Navigator.push<Map<String, int>>(
                  context,
                  MaterialPageRoute(
                      builder: (_) => LibraryExcerptPage(text: c.bookText)));
              if (r != null)
                await c.startLibraryExcerpt(r['start']!, r['end']!);
            },
                key: const Key('library_excerpt'),
                primary: true,
                icon: Icons.find_in_page_outlined),
          if (c.librarySource != null)
            const Text(
                'الفهرس مولّد من أول 7 آلاف حرف كحد أقصى من النص المحمّل، مش فهرس ناشر مؤكّد. الاختيار التلقائي لنص الفصل مقفول. استخدم زر اختيار مقتطف فعلي وراجع نصه قبل الشرح، أو ارفع صفحات الدرس.',
                style: TextStyle(
                    color: Colors.orangeAccent, fontSize: 12, height: 1.5)),
          Text(c.bookTitle,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('${t.parts.length} جزء (من الصفحات اللي بعتّها بس)',
              style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
                color: _card, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: const BoxDecoration(
                    color: Color(0xFF1E2833),
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(14))),
                child: const Row(children: [
                  SizedBox(
                      width: 28,
                      child: Text('#', style: TextStyle(color: _accent))),
                  Expanded(
                      flex: 3,
                      child: Text('الدرس',
                          style: TextStyle(
                              color: _accent, fontWeight: FontWeight.w700))),
                  Expanded(
                      flex: 4,
                      child: Text('بيتكلم عن إيه',
                          style: TextStyle(
                              color: _accent, fontWeight: FontWeight.w700))),
                ]),
              ),
              for (var i = 0; i < t.parts.length; i++)
                InkWell(
                  key: Key('stu_part_$i'),
                  onTap: () => c.startPart(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 11),
                    decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: Colors.white10))),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                              width: 28,
                              child: c.donePartsSet.contains(i)
                                  ? const Icon(Icons.check_circle,
                                      color: Color(0xFFA5D6A7), size: 18)
                                  : Text('${t.parts[i].n}',
                                      style: const TextStyle(
                                          color: Colors.white54))),
                          Expanded(
                            flex: 3,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.parts[i].title,
                                      style: const TextStyle(
                                          color: Colors.white, height: 1.35)),
                                  if (t.parts[i].pages.isNotEmpty)
                                    Text('ص ${t.parts[i].pages}',
                                        style: const TextStyle(
                                            color: Colors.white38,
                                            fontSize: 11.5)),
                                ]),
                          ),
                          Expanded(
                              flex: 4,
                              child: Text(t.parts[i].summary,
                                  style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 13,
                                      height: 1.4))),
                        ]),
                  ),
                ),
            ]),
          ),
          if (t.examFocus.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('نقط غالباً مهمة في الامتحان (من نص الكتاب)',
                style: TextStyle(color: _gold, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in t.examFocus)
                Chip(
                    label: Text(e,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12.5)),
                    backgroundColor: const Color(0xFF1E2833))
            ]),
          ],
          const SizedBox(height: 16),
          Text(t.readyPrompt.isEmpty ? 'جاهز نبدأ؟' : t.readyPrompt,
              style: const TextStyle(
                  color: Colors.white, fontSize: 16, height: 1.5)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _btn(
                c.librarySource != null
                    ? 'شرح الفصل غير متاح بعد'
                    : 'ابدأ من الأول',
                () => c.startPart(0),
                key: const Key('stu_start0'),
                primary: true,
                icon: Icons.play_arrow_rounded),
            _btn('امتحان تجريبي من 100', c.startMock,
                icon: Icons.quiz_outlined),
          ]),
        ]);
  }

  // ---------------- الدرس على السبورة ----------------
  Widget _lesson(BuildContext ctx, StudentController c) {
    final p = c.player;
    if (p == null) return const SizedBox.shrink();
    final step = p.steps[p.idx];
    final items = boardAt(p.steps, p.idx);
    final root = c.stack.first;
    return Column(children: [
      if (c.librarySource?['excerpt_start'] != null)
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
                'المصدر: ${c.librarySource!['id']} • حروف ${c.librarySource!['excerpt_start']} إلى ${c.librarySource!['excerpt_end']} فقط',
                style:
                    const TextStyle(color: Colors.orangeAccent, fontSize: 11))),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
        child: Row(children: [
          Expanded(
              child: Text(p.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600))),
          IconButton(
            key: const Key('stu_report'),
            tooltip: 'فيه غلط؟ بلّغ',
            icon: const Icon(Icons.flag_outlined,
                color: Colors.white38, size: 18),
            onPressed: () => _reportSheet(ctx, c),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: p.general
                    ? const Color(0x33FFCC80)
                    : const Color(0x33A5D6A7),
                borderRadius: BorderRadius.circular(8)),
            child: Text(
                p.general
                    ? 'شرح عام مش من كتاب'
                    : c.librarySource != null
                        ? 'مقتطف محدد، مش الفصل كله'
                        : 'من كتابك',
                key: const Key('stu_badge'),
                style: TextStyle(
                    color: p.general
                        ? const Color(0xFFFFCC80)
                        : const Color(0xFFA5D6A7),
                    fontSize: 11.5)),
          ),
        ]),
      ),
      Expanded(
          flex: 5,
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TeacherBoard(
                  items: items, currentStepId: step.id, female: _female))),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: _card, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_female ? 'الأستاذة ندى' : 'الأستاذ شاكر',
              style: const TextStyle(
                  color: Color(0xFF9DB9CE),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(step.say,
              key: const Key('stu_say'),
              style: const TextStyle(
                  color: Colors.white, fontSize: 16, height: 1.5)),
          if (step.src != null)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('من النص: «${step.src}»',
                    style: const TextStyle(
                        color: Colors.white54, fontSize: 12.5, height: 1.4))),
          const SizedBox(height: 4),
          Text('${p.idx + 1} / ${p.steps.length}',
              textDirection: TextDirection.ltr,
              key: const Key('stu_counter'),
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
        ]),
            ),
          ),
        ]),
      ),
      Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: _lessonControls(c, p, root)),
    ]);
  }

  Widget _lessonControls(StudentController c, Player p, Player root) {
    if (c.pendingErase) {
      return Container(
        key: const Key('stu_erase_panel'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFF26303A),
            borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          const Text(
              'الشرح اللي على السبورة خلص. أمسحها ولا عايز تكتب الملاحظات اللي عليها؟',
              style: TextStyle(color: Colors.white, height: 1.5)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _btn('امسح', () => c.answerErase(keep: false),
                    key: const Key('stu_erase_yes'), primary: true)),
            const SizedBox(width: 8),
            Expanded(
                child: _btn(
                    'استنى، هكتب ملاحظات', () => c.answerErase(keep: true),
                    key: const Key('stu_erase_keep'))),
          ]),
        ]),
      );
    }
    if (c.keepWaiting) {
      return Container(
        key: const Key('stu_keep_panel'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFF26303A),
            borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          const Text('تمام، خد راحتك وأنا معاك هنا. قولي لما تخلّص.',
              style: TextStyle(color: Colors.white, height: 1.5)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _btn('خلصت، امسح', () => c.keepDone(),
                    key: const Key('stu_keep_done'), primary: true)),
            const SizedBox(width: 8),
            Expanded(
                child: _btn('احفظها في ملاحظاتي وامسح',
                    () => c.keepDone(saveNote: true),
                    key: const Key('stu_keep_save'))),
          ]),
        ]),
      );
    }
    final end = p.atEnd;
    return Column(children: [
      Row(children: [
        Expanded(
            child: _btn('السابق', p.idx > 0 ? c.prev : null,
                key: const Key('stu_prev'))),
        const SizedBox(width: 8),
        Expanded(
            flex: 2,
            child: end
                ? _endButton(c, p, root)
                : _btn('التالي', c.next,
                    key: const Key('stu_next'),
                    primary: true,
                    icon: Icons.arrow_back_rounded)),
      ]),
      if (end &&
          !p.detour &&
          root.partIndex != null &&
          c.partHasMore(root.partIndex!, root.textOffset))
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
                width: double.infinity,
                child: _btn('كمّل الدرس (الجزء اللي بعده)', c.continuePart,
                    key: const Key('stu_continue')))),
      if (!p.detour)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Expanded(
                child: _btn('مفهمتش', c.reexplain,
                    key: const Key('stu_reexplain'))),
            const SizedBox(width: 6),
            Expanded(
                child:
                    _btn('بسّطها', c.simplify, key: const Key('stu_simplify'))),
            const SizedBox(width: 6),
            Expanded(
                child: _btn('مسألة تانية', c.repeatProblem,
                    key: const Key('stu_repeat'))),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              key: const Key('stu_ask_field'),
              controller: _askC,
              style: const TextStyle(color: Colors.white),
              textInputAction: TextInputAction.send,
              onSubmitted: (v) {
                _askC.clear();
                c.ask(v);
              },
              decoration: InputDecoration(
                hintText: 'اكتب للمدرّس: مش فاهم حاجة؟',
                hintStyle: const TextStyle(color: Colors.white54),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF26303A),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none),
              ),
            ),
          ),
          IconButton(
            key: const Key('stu_ask_send'),
            icon: const Icon(Icons.send_rounded, color: Colors.white),
            onPressed: c.busy != null
                ? null
                : () {
                    final v = _askC.text;
                    _askC.clear();
                    c.ask(v);
                  },
          ),
        ]),
      ),
    ]);
  }

  Widget _endButton(StudentController c, Player p, Player root) {
    if (p.detour)
      return _btn('رجوع للدرس', c.backFromDetour,
          key: const Key('stu_back_lesson'), primary: true);
    return _btn('اختبرني على الدرس', c.startQuiz,
        key: const Key('stu_quiz'), primary: true, icon: Icons.quiz_outlined);
  }

  // ---------------- الاختبار ----------------
  Widget _quiz(StudentController c) {
    return ListView(padding: const EdgeInsets.all(14), children: [
      Text(c.isMock ? 'امتحان تجريبي (من 100)' : 'اختبار على الدرس',
          style: const TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      for (var i = 0; i < c.quiz.length; i++)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: _card, borderRadius: BorderRadius.circular(14)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${i + 1}. ${c.quiz[i].q}',
                style: const TextStyle(
                    color: Colors.white, fontSize: 16, height: 1.5)),
            const SizedBox(height: 8),
            if (c.quiz[i].isMcq)
              for (final o in c.quiz[i].options)
                InkWell(
                  key: Key('stu_opt_${i}_${c.quiz[i].options.indexOf(o)}'),
                  onTap: () => c.answer(i, o),
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: c.answers[i] == o
                            ? const Color(0x449DB9CE)
                            : const Color(0xFF1E2833),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: c.answers[i] == o
                                ? _accent
                                : Colors.transparent)),
                    child:
                        Text(o, style: const TextStyle(color: Colors.white70)),
                  ),
                )
            else
              TextField(
                key: Key('stu_short_$i'),
                onChanged: (v) => c.answers[i] = v,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                    hintText: 'اكتب إجابتك',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF1E2833),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none)),
              ),
          ]),
        ),
      _btn('صحّح', c.submitQuiz,
          key: const Key('stu_submit'),
          primary: true,
          icon: Icons.check_rounded),
    ]);
  }

  Widget _results(StudentController c) {
    final m = c.marks ?? const <bool>[];
    final right = m.where((e) => e).length;
    return ListView(padding: const EdgeInsets.all(14), children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: _card, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Text(c.isMock ? '${c.score} من 100' : '$right من ${c.quiz.length}',
              key: const Key('stu_score'),
              style: const TextStyle(
                  color: _gold, fontSize: 34, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
              c.isMock
                  ? 'ده تقدير على امتحان تجريبي من أسئلة اتولّدت من كتابك، مش ضمان للدرجة الحقيقية.'
                  : (right == c.quiz.length
                      ? 'ممتاز! فاهم الدرس.'
                      : 'خلينا نصلّح الغلطات.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, height: 1.4)),
        ]),
      ),
      const SizedBox(height: 10),
      for (var i = 0; i < c.quiz.length; i++)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(12),
              border: Border(
                  right: BorderSide(
                      color: m.length > i && m[i]
                          ? const Color(0xFFA5D6A7)
                          : const Color(0xFFFF8A80),
                      width: 4))),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${i + 1}. ${c.quiz[i].q}',
                style: const TextStyle(color: Colors.white, height: 1.4)),
            if (!(m.length > i && m[i])) ...[
              const SizedBox(height: 4),
              Text(
                  'إجابتك: ${(c.answers[i] ?? '').isEmpty ? '—' : c.answers[i]}',
                  style: const TextStyle(
                      color: Color(0xFFFFB4AB), fontSize: 13.5)),
              Text('الصح: ${c.quiz[i].answer}',
                  style: const TextStyle(
                      color: Color(0xFFA5D6A7), fontSize: 13.5)),
              if (c.notesPerQ.length > i && c.notesPerQ[i].isNotEmpty)
                Text(c.notesPerQ[i],
                    style:
                        const TextStyle(color: Colors.white60, fontSize: 13)),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _btn(
                    'اشرحلي الغلطة',
                    () => c.explainWrong(WrongAnswer(c.quiz[i].q,
                        c.quiz[i].answer, c.answers[i] ?? '', c.quiz[i].topic)),
                    key: Key('stu_explain_$i')),
              ),
            ],
          ]),
        ),
      if (c.weakPoints.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: _card, borderRadius: BorderRadius.circular(12)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('نقط ضعفك',
                style: TextStyle(color: _gold, fontWeight: FontWeight.w700)),
            for (final w in c.weakPoints)
              Text('• ${sx(w['topic'])}: ${sx(w['fix'])}',
                  style: const TextStyle(color: Colors.white70, height: 1.5)),
          ]),
        ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (c.wrong.isNotEmpty)
          _btn('حلّل نقط ضعفي', c.loadWeak,
              key: const Key('stu_weak2'), icon: Icons.insights_outlined),
        if (c.hasBook &&
            !c.isMock &&
            c.stack.isNotEmpty &&
            c.stack.first.partIndex != null &&
            c.stack.first.partIndex! + 1 < c.toc!.parts.length)
          _btn('الدرس اللي بعده',
              () => c.startPart(c.stack.first.partIndex! + 1),
              key: const Key('stu_nextlesson'), primary: true),
        if (c.hasBook) _btn('الفهرس', c.openToc, key: const Key('stu_toc2')),
        _btn('الرئيسية', c.goHome, key: const Key('stu_home2')),
      ]),
    ]);
  }

  // ---------------- خطة الامتحان ----------------
  Widget _plan(StudentController c) {
    final p = c.plan;
    if (p == null) return const SizedBox.shrink();
    Widget list(String title, Color col, List<Map<String, String>> l,
            {bool numbered = false}) =>
        l.isEmpty
            ? const SizedBox.shrink()
            : Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: _card, borderRadius: BorderRadius.circular(14)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              color: col,
                              fontWeight: FontWeight.w700,
                              fontSize: 16)),
                      const SizedBox(height: 6),
                      for (var i = 0; i < l.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                              '${numbered ? '${i + 1}. ' : '• '}${l[i]['topic'] ?? ''}${(l[i]['why'] ?? '').isEmpty ? '' : ' — ${l[i]['why']}'}',
                              style: const TextStyle(
                                  color: Colors.white70, height: 1.45)),
                        ),
                    ]),
              );
    return ListView(padding: const EdgeInsets.all(14), children: [
      const Text('خطتك للامتحان',
          style: TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      const Text('هدفنا أعلى درجة ممكنة. الخطة ترتيب مقترح مش ضمان للنتيجة.',
          style: TextStyle(color: Colors.white54, fontSize: 12.5)),
      const SizedBox(height: 10),
      list('هنذاكر الأول', const Color(0xFFA5D6A7), p.doList, numbered: true),
      list('مش دلوقتي', const Color(0xFFFFCC80), p.skipList),
      if (p.days.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: _card, borderRadius: BorderRadius.circular(14)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('الأيام',
                style: TextStyle(
                    color: _accent, fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 6),
            for (final d in p.days.take(30))
              Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                      'يوم ${sx(d['day'])}: ${sx(d['focus'])}${d['review'] == true ? ' (مراجعة)' : ''}${ix(d['minutes']) > 0 ? ' · ${ix(d['minutes'])} د' : ''}',
                      style:
                          const TextStyle(color: Colors.white70, height: 1.4))),
          ]),
        ),
      for (final t in p.tips)
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('• $t',
                style: const TextStyle(color: Colors.white60, height: 1.4))),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (c.hasBook) _btn('الفهرس', c.openToc, primary: true),
        _btn('الرئيسية', c.goHome),
      ]),
    ]);
  }
}

/// شريط العدّاد التنازلي باسم المستخدم
class ExamBar extends StatefulWidget {
  final StudentController controller;
  const ExamBar({super.key, required this.controller});
  @override
  State<ExamBar> createState() => _ExamBarState();
}

class _ExamBarState extends State<ExamBar> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final left = widget.controller.examLeft;
    if (left == null) return const SizedBox.shrink();
    final nm = widget.controller.userName.trim();
    return Container(
      key: const Key('stu_exam_bar'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF2A3B4A), Color(0xFF1B2733)]),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _accent.withOpacity(0.4))),
      child: Row(children: [
        const Icon(Icons.timer_outlined, color: _gold, size: 22),
        const SizedBox(width: 8),
        Expanded(
            child: Text(nm.isEmpty ? 'وقت امتحان' : 'وقت امتحان $nm',
                key: const Key('stu_exam_title'),
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700))),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
              '${left.inDays}d ${_two(left.inHours % 24)}:${_two(left.inMinutes % 60)}:${_two(left.inSeconds % 60)}',
              key: const Key('stu_exam_count'),
              style: const TextStyle(
                  color: _gold,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()])),
        ),
      ]),
    );
  }
}

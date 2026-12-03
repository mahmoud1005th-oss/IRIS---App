import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// الملاحظات و Canvas: كتابة محفوظة على الموبايل نفسه (من غير سيرفر ولا حساب).
// الملاحظات في مفتاح، و Canvas في مفتاح تاني. المحتوى بيفضل على الجهاز بس.
const String kNotesKey = 'iris_notes_v1';
const String kCanvasKey = 'iris_canvas_v1';

const Color _bg = Color(0xFF05070D);
const Color _card = Color(0xFF11151D);
const Color _acc = Color(0xFF9DB9CE);

class IrisDoc {
  String id;
  String title;
  String body;
  bool code;
  int ts;
  IrisDoc(this.id, this.title, this.body, this.code, this.ts);

  Map<String, dynamic> toJson() =>
      {'id': id, 't': title, 'b': body, 'c': code, 'ts': ts};

  static IrisDoc fromJson(Map j) => IrisDoc(
      '${j['id']}',
      '${j['t'] ?? ''}',
      '${j['b'] ?? ''}',
      j['c'] == true,
      (j['ts'] is int) ? j['ts'] as int : 0);
}

class DocStore {
  final String key;
  const DocStore(this.key);

  Future<List<IrisDoc>> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(key);
      if (raw == null || raw.isEmpty) return <IrisDoc>[];
      final l = jsonDecode(raw) as List;
      final out = <IrisDoc>[];
      for (final x in l) {
        if (x is Map) out.add(IrisDoc.fromJson(x));
      }
      out.sort((a, b) => b.ts.compareTo(a.ts));
      return out;
    } catch (_) {
      return <IrisDoc>[];
    }
  }

  Future<void> save(List<IrisDoc> docs) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          key, jsonEncode(<Map<String, dynamic>>[for (final d in docs) d.toJson()]));
    } catch (_) {}
  }
}

class DocsPage extends StatefulWidget {
  final String storeKey;
  final String title;
  final String emptyText;
  final bool canvas;
  const DocsPage(
      {super.key,
      required this.storeKey,
      required this.title,
      required this.emptyText,
      this.canvas = false});

  @override
  State<DocsPage> createState() => _DocsPageState();
}

class _DocsPageState extends State<DocsPage> {
  late final DocStore _store = DocStore(widget.storeKey);
  List<IrisDoc> _docs = <IrisDoc>[];
  bool _loaded = false;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await _store.load();
    if (!mounted) return;
    setState(() {
      _docs = d;
      _loaded = true;
    });
  }

  Future<void> _open(IrisDoc? existing) async {
    final doc = existing ??
        IrisDoc(DateTime.now().microsecondsSinceEpoch.toString(), '', '', false, 0);
    final res = await Navigator.of(context).push<String>(MaterialPageRoute<String>(
        builder: (_) => DocEditPage(doc: doc, canvas: widget.canvas)));
    if (res == 'delete') {
      _docs.removeWhere((x) => x.id == doc.id);
    } else if (res == 'save') {
      if (!_docs.any((x) => x.id == doc.id)) _docs.add(doc);
    } else {
      return;
    }
    await _store.save(_docs);
    await _load();
  }

  String _date(int ts) {
    if (ts <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    String two(int n) => n < 10 ? '0$n' : '$n';
    return '${d.year}/${two(d.month)}/${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final shown = _docs
        .where((d) => q.isEmpty || d.title.contains(q) || d.body.contains(q))
        .toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        floatingActionButton: FloatingActionButton(
          backgroundColor: _acc,
          foregroundColor: Colors.black,
          onPressed: () => _open(null),
          child: const Icon(Icons.add_rounded),
        ),
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(children: [
                IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded,
                        color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop()),
                Text(widget.title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800)),
              ]),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12)),
              child: Row(children: [
                const Icon(Icons.search_rounded, color: Colors.white38, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'ابحث',
                        hintStyle: TextStyle(color: Colors.white38)),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: !_loaded
                  ? const SizedBox()
                  : shown.isEmpty
                      ? Center(
                          child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 36),
                          child: Text(
                              q.isEmpty ? widget.emptyText : 'مفيش نتيجة للبحث ده',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 14, height: 1.6)),
                        ))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                          itemCount: shown.length,
                          itemBuilder: (_, i) {
                            final d = shown[i];
                            final first = d.body.trim().split('\n').first;
                            return GestureDetector(
                              onTap: () => _open(d),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                    color: _card,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Colors.white10)),
                                child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(d.title.isEmpty ? 'بدون عنوان' : d.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w800)),
                                      if (first.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(first,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                color: Colors.white54,
                                                fontSize: 13)),
                                      ],
                                      const SizedBox(height: 6),
                                      Text(_date(d.ts),
                                          style: const TextStyle(
                                              color: Colors.white24, fontSize: 11)),
                                    ]),
                              ),
                            );
                          }),
            ),
          ]),
        ),
      ),
    );
  }
}

class DocEditPage extends StatefulWidget {
  final IrisDoc doc;
  final bool canvas;
  const DocEditPage({super.key, required this.doc, required this.canvas});

  @override
  State<DocEditPage> createState() => _DocEditPageState();
}

class _DocEditPageState extends State<DocEditPage> {
  late final TextEditingController _t = TextEditingController(text: widget.doc.title);
  late final TextEditingController _b = TextEditingController(text: widget.doc.body);
  late bool _code = widget.doc.code;
  bool _isNew = false;

  @override
  void initState() {
    super.initState();
    _isNew = widget.doc.ts == 0;
  }

  @override
  void dispose() {
    _t.dispose();
    _b.dispose();
    super.dispose();
  }

  void _finish() {
    final empty = _t.text.trim().isEmpty && _b.text.trim().isEmpty;
    if (empty) {
      // ورقة فاضية: لو جديدة نتجاهلها، ولو قديمة اتفضّت نمسحها
      Navigator.of(context).pop(_isNew ? 'none' : 'delete');
      return;
    }
    final d = widget.doc;
    d.title = _t.text.trim();
    d.body = _b.text;
    d.code = _code;
    d.ts = DateTime.now().millisecondsSinceEpoch;
    Navigator.of(context).pop('save');
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                backgroundColor: _card,
                title: const Text('تمسح الورقة دي؟',
                    style: TextStyle(color: Colors.white, fontSize: 16)),
                content: const Text('مش هتقدر ترجعها.',
                    style: TextStyle(color: Colors.white60)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.of(c).pop(false),
                      child: const Text('لأ')),
                  TextButton(
                      onPressed: () => Navigator.of(c).pop(true),
                      child: const Text('امسح',
                          style: TextStyle(color: Color(0xFFE57373)))),
                ],
              ),
            ));
    if (ok == true && mounted) Navigator.of(context).pop('delete');
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _b.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('اتنسخ', textDirection: TextDirection.rtl),
        duration: Duration(seconds: 1)));
  }

  int _words() {
    final t = _b.text.trim();
    if (t.isEmpty) return 0;
    return t.split(RegExp(r'\s+')).length;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _finish();
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _bg,
          body: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: Row(children: [
                  IconButton(
                      icon: const Icon(Icons.arrow_forward_rounded,
                          color: Colors.white70),
                      onPressed: _finish),
                  const Spacer(),
                  if (widget.canvas)
                    IconButton(
                        tooltip: 'كود',
                        icon: Icon(Icons.code_rounded,
                            color: _code ? _acc : Colors.white38),
                        onPressed: () => setState(() => _code = !_code)),
                  IconButton(
                      icon: const Icon(Icons.copy_rounded, color: Colors.white54),
                      onPressed: _copy),
                  if (!_isNew)
                    IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: Colors.white54),
                        onPressed: _delete),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: TextField(
                  controller: _t,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'العنوان',
                      hintStyle: TextStyle(color: Colors.white24)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: TextField(
                    controller: _b,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    onChanged: (_) => setState(() {}),
                    textDirection: _code ? TextDirection.ltr : null,
                    keyboardType: TextInputType.multiline,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: _code ? 13.5 : 16,
                        height: 1.6,
                        fontFamily: _code ? 'monospace' : null),
                    decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: widget.canvas
                            ? 'اكتب هنا نص أو كود'
                            : 'اكتب ملاحظتك',
                        hintStyle: const TextStyle(color: Colors.white24)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text('${_words()} كلمة',
                      style: const TextStyle(color: Colors.white24, fontSize: 11)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'login_page.dart' show kIrisAccent;

// رد فيه كود: النص العادي زي ما هو، وكتل ``` بتتعرض في صندوق غامق (يسار لليمين) مع زرار نسخ
class _Seg {
  final String text;
  final bool code;
  final String lang;
  const _Seg(this.text, this.code, [this.lang = '']);
}

bool hasCodeFence(String s) => s.contains('```');

List<_Seg> _split(String s) {
  final out = <_Seg>[];
  final re = RegExp(r'```([^\n`]*)\n?([\s\S]*?)(```|$)');
  var i = 0;
  for (final m in re.allMatches(s)) {
    if (m.start > i) {
      final t = s.substring(i, m.start).trim();
      if (t.isNotEmpty) out.add(_Seg(t, false));
    }
    final code = (m.group(2) ?? '').replaceAll(RegExp(r'\n+$'), '');
    if (code.isNotEmpty) out.add(_Seg(code, true, (m.group(1) ?? '').trim()));
    i = m.end;
  }
  if (i < s.length) {
    final t = s.substring(i).trim();
    if (t.isNotEmpty) out.add(_Seg(t, false));
  }
  return out;
}

// ---- ماركداون خفيف: عناوين ### · فاصل --- · نقط وأرقام · **عريض** · *مائل* · `كود` · جداول ----
bool hasTable(String s) => RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?\s*$', multiLine: true).hasMatch(s);

final RegExp _sepRow = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?\s*$');
final RegExp _hrRow = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');
final RegExp _headRow = RegExp(r'^\s*(#{1,6})\s+(.*)$');
final RegExp _bulletRow = RegExp(r'^(\s*)[-*•]\s+(.*)$');
final RegExp _numRow = RegExp(r'^(\s*)(\d{1,2})[.)]\s+(.*)$');

List<String> _cells(String line) {
  var t = line.trim();
  if (t.startsWith('|')) t = t.substring(1);
  if (t.endsWith('|')) t = t.substring(0, t.length - 1);
  return t.split('|').map((c) => c.trim()).toList();
}

String _stripInline(String s) => s
    .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m[1]!);

List<InlineSpan> _inline(String s, TextStyle base) {
  final out = <InlineSpan>[];
  final re = RegExp(r'\*\*([^*\n]+)\*\*|`([^`\n]+)`|(?<![*\w])\*([^*\n]+)\*(?![*\w])');
  var i = 0;
  for (final m in re.allMatches(s)) {
    if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start), style: base));
    if (m.group(1) != null) {
      out.add(TextSpan(
          text: m.group(1), style: base.copyWith(fontWeight: FontWeight.w700)));
    } else if (m.group(2) != null) {
      out.add(TextSpan(
          text: m.group(2),
          style: base.copyWith(
              fontFamily: 'monospace',
              fontFamilyFallback: const ['Roboto Mono', 'Roboto'],
              fontSize: (base.fontSize ?? 15) - 1.5,
              backgroundColor: Colors.white.withOpacity(.10))));
    } else {
      out.add(TextSpan(
          text: m.group(3), style: base.copyWith(fontStyle: FontStyle.italic)));
    }
    i = m.end;
  }
  if (i < s.length) out.add(TextSpan(text: s.substring(i), style: base));
  return out;
}

const TextStyle _body = TextStyle(color: Colors.white, fontSize: 15, height: 1.6);

Widget _mdText(String s, {TextStyle style = _body}) =>
    Text.rich(TextSpan(children: _inline(s, style)));

Widget _table(List<String> head, List<List<String>> rows) {
  final n = head.length;
  final widths = <int, TableColumnWidth>{};
  for (var c = 0; c < n; c++) {
    var mx = _stripInline(head[c]).length;
    for (final r in rows) {
      if (c < r.length) {
        final l = _stripInline(r[c]).length;
        if (l > mx) mx = l;
      }
    }
    widths[c] = FixedColumnWidth((mx * 8.0 + 22).clamp(70.0, 190.0));
  }
  Widget cell(String t, bool header) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: _mdText(t,
          style: TextStyle(
              color: header ? kIrisAccent : Colors.white,
              fontSize: 13.5,
              height: 1.4,
              fontWeight: header ? FontWeight.w700 : FontWeight.w400)));
  return Container(
    margin: const EdgeInsets.symmetric(vertical: 6),
    decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white24)),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          columnWidths: widths,
          border: TableBorder.symmetric(
              inside: const BorderSide(color: Colors.white12)),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
                decoration: BoxDecoration(color: Colors.white.withOpacity(.08)),
                children: [for (var c = 0; c < n; c++) cell(head[c], true)]),
            for (final r in rows)
              TableRow(children: [
                for (var c = 0; c < n; c++) cell(c < r.length ? r[c] : '', false)
              ]),
          ],
        ),
      ),
    ),
  );
}

List<Widget> _mdBlocks(String text) {
  final out = <Widget>[];
  final lines = text.split('\n');
  final para = <String>[];
  void flush() {
    if (para.isEmpty) return;
    out.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: _mdText(para.join('\n'))));
    para.clear();
  }

  var i = 0;
  while (i < lines.length) {
    final ln = lines[i];
    if (ln.trim().isEmpty) {
      flush();
      i++;
      continue;
    }
    // جدول
    if (ln.contains('|') && i + 1 < lines.length && _sepRow.hasMatch(lines[i + 1])) {
      flush();
      final head = _cells(ln);
      final rows = <List<String>>[];
      var j = i + 2;
      while (j < lines.length && lines[j].contains('|') && lines[j].trim().isNotEmpty) {
        rows.add(_cells(lines[j]));
        j++;
      }
      out.add(_table(head, rows));
      i = j;
      continue;
    }
    if (_hrRow.hasMatch(ln)) {
      flush();
      out.add(Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          height: 1,
          color: Colors.white24));
      i++;
      continue;
    }
    final h = _headRow.firstMatch(ln);
    if (h != null) {
      flush();
      final lvl = h.group(1)!.length;
      final size = lvl == 1 ? 18.5 : (lvl == 2 ? 17.0 : 15.5);
      out.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 3),
          child: _mdText(h.group(2)!.trim(),
              style: TextStyle(
                  color: lvl <= 3 ? kIrisAccent : Colors.white,
                  fontSize: size,
                  height: 1.45,
                  fontWeight: FontWeight.w800))));
      i++;
      continue;
    }
    final b = _bulletRow.firstMatch(ln);
    final nm = b == null ? _numRow.firstMatch(ln) : null;
    if (b != null || nm != null) {
      flush();
      final indent = ((b?.group(1) ?? nm!.group(1)!).length ~/ 2).clamp(0, 3) * 14.0;
      final label = b != null ? '•' : '${nm!.group(2)}.';
      final body = b != null ? b.group(2)! : nm!.group(3)!;
      out.add(Padding(
          padding: EdgeInsetsDirectional.only(start: indent, top: 2, bottom: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: b != null ? 16 : 24,
                child: Text(label,
                    style: TextStyle(
                        color: kIrisAccent,
                        fontSize: 15,
                        height: 1.6,
                        fontWeight: b != null ? FontWeight.w700 : FontWeight.w600))),
            Expanded(child: _mdText(body)),
          ])));
      i++;
      continue;
    }
    if (ln.trimLeft().startsWith('>')) {
      flush();
      out.add(Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsetsDirectional.only(start: 8),
          decoration: const BoxDecoration(
              border: BorderDirectional(
                  start: BorderSide(color: kIrisAccent, width: 3))),
          child: _mdText(ln.trimLeft().substring(1).trim(),
              style: _body.copyWith(color: Colors.white70))));
      i++;
      continue;
    }
    para.add(ln);
    i++;
  }
  flush();
  return out;
}

class RichReply extends StatelessWidget {
  final String text;
  const RichReply(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final segs = _split(text);
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in segs)
            if (s.code) _CodeBox(s.text, s.lang) else ..._mdBlocks(s.text),
        ]);
  }
}

class _CodeBox extends StatefulWidget {
  final String code;
  final String lang;
  const _CodeBox(this.code, this.lang);
  @override
  State<_CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends State<_CodeBox> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
          color: const Color(0xFF060A0F),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12)),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
            decoration: const BoxDecoration(
                color: Color(0xFF111A24),
                borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
            child: Row(children: [
              Text(widget.lang.isEmpty ? 'code' : widget.lang,
                  style: const TextStyle(
                      color: Colors.white54, fontSize: 12, letterSpacing: .4)),
              const Spacer(),
              GestureDetector(
                onTap: _copy,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_copied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 15, color: kIrisAccent),
                    const SizedBox(width: 5),
                    Text(_copied ? 'اتنسخ' : 'نسخ',
                        style: const TextStyle(color: kIrisAccent, fontSize: 12.5)),
                  ]),
                ),
              ),
            ]),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            alignment: Alignment.centerLeft,
            child: SelectableText(widget.code,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                style: const TextStyle(
                    color: Color(0xFFD6E4EE),
                    fontSize: 12.5,
                    height: 1.5,
                    fontFamily: 'monospace',
                    fontFamilyFallback: ['Roboto Mono', 'Roboto'])),
          ),
        ]),
      ),
    );
  }
}

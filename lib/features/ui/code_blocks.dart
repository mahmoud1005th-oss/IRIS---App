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
            s.code
                ? _CodeBox(s.text, s.lang)
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(s.text,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15, height: 1.6))),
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
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
          color: const Color(0xFF060A0F),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12)),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: SelectableText(widget.code,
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

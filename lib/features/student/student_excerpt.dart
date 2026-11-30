import 'package:flutter/material.dart';

/// Selects a literal occurrence in the downloaded text, never a guessed chapter.
class LibraryExcerptPage extends StatefulWidget {
  final String text;
  const LibraryExcerptPage({super.key, required this.text});
  @override
  State<LibraryExcerptPage> createState() => _LibraryExcerptPageState();
}

class _LibraryExcerptPageState extends State<LibraryExcerptPage> {
  final query = TextEditingController();
  final endQuery = TextEditingController();
  List<int> hits = [];
  int? selected;
  @override
  void dispose() {
    query.dispose();
    endQuery.dispose();
    super.dispose();
  }

  void search() {
    final q = query.text.trim().toLowerCase(), s = widget.text.toLowerCase();
    final found = <int>[];
    if (q.length >= 3) {
      var start = 0;
      while (found.length < 40) {
        final i = s.indexOf(q, start);
        if (i < 0) break;
        found.add(i);
        start = i + q.length;
      }
    }
    setState(() {
      hits = found;
      selected = null;
    });
  }

  int _end(int start) {
    final q = endQuery.text.trim();
    final found = q.length >= 3
        ? widget.text.indexOf(q, start + query.text.trim().length)
        : -1;
    return (found > start ? found : start + 2400)
        .clamp(start + 1, (start + 3000).clamp(0, widget.text.length));
  }

  @override
  Widget build(BuildContext context) {
    final start = selected, end = start == null ? 0 : _end(start);
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('اختار نص الدرس الفعلي')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'ابحث بعنوان فرعي مميز. العنوان ممكن يتكرر في الفهرس: اختار ظهوره اللي بعده شرح فعلي، وراجع النص قبل التأكيد. هنشرح المقتطف الظاهر بس، مش فصل كامل.'),
            const SizedBox(height: 12),
            TextField(
                key: const Key('excerpt_query'),
                controller: query,
                onSubmitted: (_) => search(),
                decoration: const InputDecoration(
                    labelText: 'عنوان فرعي موجود حرفياً في النص',
                    border: OutlineInputBorder())),
            TextField(
                key: const Key('excerpt_end_query'),
                controller: endQuery,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    labelText: 'اختياري: عنوان تالٍ نقف قبله حرفياً')),
            FilledButton(
                key: const Key('excerpt_search'),
                onPressed: search,
                child: const Text('اعرض مواضع العنوان')),
            for (final i in hits)
              Card(
                  child: ListTile(
                      key: ValueKey('excerpt_$i'),
                      title: Text('الموضع $i من ${widget.text.length} حرف'),
                      subtitle: Text(
                          widget.text.substring(
                              i, (i + 330).clamp(0, widget.text.length)),
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          textDirection: RegExp(r'[\u0600-\u06ff]').hasMatch(
                                  widget.text.substring(i,
                                      (i + 100).clamp(0, widget.text.length)))
                              ? TextDirection.rtl
                              : TextDirection.ltr),
                      onTap: () => setState(() => selected = i))),
            if (start != null) ...[
              Text(
                  'المقتطف المحدد: من $start إلى $end (النهاية غير شاملة). دي مواضع حروف النص، مش أرقام صفحات.',
                  key: const Key('excerpt_offsets'),
                  style: const TextStyle(color: Colors.orangeAccent)),
              Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  color: const Color(0xFF151C24),
                  child: SelectableText(widget.text.substring(start, end),
                      textDirection: RegExp(r'[\u0600-\u06ff]').hasMatch(widget
                              .text
                              .substring(start, (start + 300).clamp(0, end)))
                          ? TextDirection.rtl
                          : TextDirection.ltr)),
              const Text(
                  'لو ده فهرس أو نص ناقص، اختار موضع تاني. ممكن توجد أخطاء OCR، راجع الأرقام والمعادلات مع الأصل.'),
              FilledButton(
                  key: const Key('excerpt_confirm'),
                  onPressed: () =>
                      Navigator.pop(context, {'start': start, 'end': end}),
                  child: const Text('ده شرح فعلي، اشرح المقتطف ده بس')),
            ],
          ]),
        ));
  }
}

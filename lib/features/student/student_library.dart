import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'student_api.dart';

class LibraryPage extends StatefulWidget {
  final StudentApi api;
  const LibraryPage({super.key, required this.api});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final query = TextEditingController();
  List<Map<String, dynamic>>? results;
  Map<String, dynamic>? book;
  String? busy, error;
  List<dynamic> notes = [];
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> search() async {
    if (query.text.trim().length < 2 || busy != null) return;
    setState(() {
      busy = 'بدور في المصادر...';
      error = null;
      book = null;
    });
    final r = await widget.api.library({'op': 'find', 'q': query.text.trim()});
    if (!mounted) return;
    setState(() {
      busy = null;
      error = r.error;
      results = r.ok
          ? [
              for (final x in r.data!['results'] as List)
                Map<String, dynamic>.from(x)
            ]
          : null;
      notes = r.data?['notes'] as List? ?? [];
    });
  }

  Future<void> retrieve(Map<String, dynamic> item, {bool more = false}) async {
    if (busy != null) return;
    setState(() {
      busy = 'بحمّل النص وبراجع المصدر...';
      error = null;
    });
    final r = await widget.api.library({
      'op': 'get',
      'source': item['source'],
      'id': item['id'],
      if (more) 'offset': book!['next']
    });
    if (!mounted) return;
    setState(() {
      busy = null;
      error = r.error;
      if (r.ok) {
        final previous = more ? '${book!['text']}' : '';
        book = {...r.data!, 'text': previous + '${r.data!['text']}'};
      }
    });
  }

  Future<void> openSource(Map<String, dynamic> x) async {
    final uri = Uri.tryParse('${x['url']}');
    if (uri != null && uri.scheme == 'https') {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) setState(() => error = 'مقدرتش أفتح صفحة المصدر.');
    }
  }

  String label(String access) => switch (access) {
        'open' => 'نص قابل للفحص والتحميل',
        'lending' => 'استعارة من المصدر فقط',
        'rights_unknown' => 'حقوق الاستخدام غير مؤكدة',
        _ => 'بيانات كتاب فقط',
      };
  Widget sourceButton(Map<String, dynamic> x) => TextButton.icon(
      onPressed: () => openSource(x),
      icon: const Icon(Icons.open_in_new, size: 16),
      label: const Text('صفحة المصدر'));
  Widget cover(Map<String, dynamic> x) => '${x['cover'] ?? ''}'.isEmpty
      ? const SizedBox.shrink()
      : Image.network('${x['cover']}',
          height: 190,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Padding(
              padding: EdgeInsets.all(12),
              child: Text('صورة المصدر غير متاحة')));
  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0F14),
        appBar: AppBar(
            backgroundColor: const Color(0xFF151C24),
            title: Text(book == null ? 'ابحث عن كتاب' : 'راجع النسخة المحمّلة'),
            leading: BackButton(onPressed: () {
              if (book != null && busy == null) {
                setState(() => book = null);
              } else if (busy == null) {
                Navigator.pop(context);
              }
            })),
        body: Column(children: [
          if (busy != null) ...[
            const LinearProgressIndicator(),
            Padding(padding: const EdgeInsets.all(12), child: Text(busy!))
          ],
          if (error != null)
            Padding(
                padding: const EdgeInsets.all(12),
                child: Text(error!,
                    key: const Key('library_error'),
                    style: const TextStyle(color: Colors.orangeAccent))),
          Expanded(child: book == null ? _search() : _preview()),
        ]),
      ));
  Widget _search() => ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'اكتب العنوان والمؤلف أو الطبعة. البحث مش ضمان إن أي كتاب موجود. الاستعارة وبيانات الفهرس لوحدهم مش ملف متاح للشرح.',
            style: TextStyle(color: Colors.white70, height: 1.5)),
        const SizedBox(height: 12),
        TextField(
            key: const Key('library_query'),
            controller: query,
            onSubmitted: (_) => search(),
            decoration: const InputDecoration(
                labelText: 'اسم الكتاب أو المؤلف',
                border: OutlineInputBorder())),
        const SizedBox(height: 8),
        FilledButton(
            key: const Key('library_search'),
            onPressed: busy == null ? search : null,
            child: const Text('ابحث')),
        if (notes.isNotEmpty)
          const Text('بعض المصادر مش متاحة دلوقتي. النتايج دي مش بحث كامل.',
              style: TextStyle(color: Colors.orangeAccent)),
        if (results != null && results!.isEmpty)
          const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                  'ملقتش نتيجة في المصادر دي. جرّب عنوان أو مؤلف مختلف، أو ارفع نسختك. ده مش معناه إن الكتاب مش موجود.')),
        for (final x in results ?? <Map<String, dynamic>>[])
          Card(
              margin: const EdgeInsets.symmetric(vertical: 8),
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${x['title'] ?? ''}',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold)),
                        Text('${x['author'] ?? ''}  ${x['year'] ?? ''}'),
                        Text('${x['source']} • ${label('${x['access']}')}',
                            style: const TextStyle(
                                color: Colors.lightBlueAccent, fontSize: 12)),
                        Text('${x['rights'] ?? ''}',
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12)),
                        Wrap(children: [
                          sourceButton(x),
                          if (x['access'] == 'open')
                            TextButton(
                                key: ValueKey('retrieve_${x['id']}'),
                                onPressed:
                                    busy == null ? () => retrieve(x) : null,
                                child: const Text('حمّل النص وراجع النسخة'))
                        ]),
                      ]))),
      ]);
  Widget _preview() {
    final x = book!, text = '${x['text']}';
    return ListView(padding: const EdgeInsets.all(16), children: [
      cover(x),
      const SizedBox(height: 8),
      const Text(
          'صورة من المصدر المرتبط بالملف، مش إثبات مستقل للغلاف أو الطبعة.',
          style: TextStyle(color: Colors.orangeAccent, fontSize: 12)),
      Text('${x['title']}',
          key: const Key('library_title'),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      Text('${x['author'] ?? ''}\n${x['publisher'] ?? ''} ${x['year'] ?? ''}'),
      const Text('بيانات ملف المصدر:', style: TextStyle(color: Colors.white70)),
      SelectableText(
          '${x['id']}\n${x['file_url']}\n${x['license']}\n${x['rights']}',
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 12, color: Colors.white70)),
      sourceButton(x),
      Text(
          'اتحمّل ${text.length} من ${x['total']} حرف. ${x['next'] != null ? 'ده جزء من الكتاب، مش الكتاب كله.' : 'اكتمل نص المصدر.'}',
          key: const Key('library_extent'),
          style: const TextStyle(color: Colors.orangeAccent)),
      const SizedBox(height: 10),
      const Text('بداية النص الفعلي، راجع العنوان والطبعة:'),
      Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.symmetric(vertical: 8),
          color: const Color(0xFF151C24),
          child: SelectableText(text.substring(0, text.length.clamp(0, 1800)),
              textDirection: RegExp(r'[\u0600-\u06ff]')
                      .hasMatch(text.substring(0, text.length.clamp(0, 500)))
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              style: const TextStyle(height: 1.5, fontSize: 13))),
      const Text(
          'النص ممكن يكون OCR وفيه أخطاء. اتأكد إن دي النسخة اللي تقصدها. النسخة الحالية بتعمل فهرس مبدئي بس. شرح فصولها مقفول لحد تحديد نص الفصل بدقة؛ ارفع صفحات الدرس أو اسأل سؤال عام.',
          style: TextStyle(color: Colors.white70, height: 1.5)),
      if (x['source'] == 'gutenberg')
        const Text(
            'حقوق Gutenberg مبنية على القانون الأمريكي، وقانون بلدك ممكن يختلف. راجع ترخيص المصدر قبل الاستخدام.',
            style: TextStyle(color: Colors.orangeAccent)),
      if (x['next'] != null && text.length < 900000)
        OutlinedButton(
            key: const Key('library_more'),
            onPressed: busy == null ? () => retrieve(x, more: true) : null,
            child: const Text('حمّل الجزء التالي (لحد 90 ألف حرف)')),
      FilledButton(
          key: const Key('library_confirm'),
          onPressed: busy == null ? () => Navigator.pop(context, x) : null,
          child: const Text('دي النسخة المطلوبة، اعمل فهرس مبدئي')),
      TextButton(
          onPressed: busy == null ? () => setState(() => book = null) : null,
          child: const Text('مش النسخة المطلوبة، ارجع للنتايج')),
    ]);
  }
}

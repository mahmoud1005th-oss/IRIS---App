import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/services/app_version.dart';

// تحديث التطبيق من جوه التطبيق: بيسأل GitHub (نسخة منشورة علنية، من غير أي مفتاح)
// لو فيه رقم بناء أعلى من اللي متثبت. لو فيه، بيظهر كارت "في تحديث جديد". الضغطة
// بتنزل الملف وتفتح شاشة التثبيت بتاعة أندرويد. أندرويد هو اللي بيطلب موافقتك.
const String _kRepo = 'mahmoud1005th-oss/IRIS---App';
const Color _card = Color(0xFF11151D);
const Color _acc = Color(0xFF9DB9CE);

class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key, this.alwaysShow = false});

  /// لما يبقى true بنقول للمستخدم إنه على آخر إصدار بدل ما نسكت.
  final bool alwaysShow;

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  int _build = 0;
  String _name = '';
  String _url = '';
  int _size = 0;
  bool _hidden = false;
  bool _upToDate = false;
  bool _busy = false;
  double _prog = 0;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final res = await http.get(
          Uri.parse('https://api.github.com/repos/$_kRepo/releases/latest'),
          headers: <String, String>{
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'IRIS-App-Updater',
          }).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
      final tag = '${j['tag_name'] ?? ''}';
      final n = int.tryParse(tag.replaceAll(RegExp(r'[^0-9]'), ''));
      if (n == null || n <= kBuildNumber) {
        if (mounted && widget.alwaysShow) setState(() => _upToDate = true);
        return;
      }
      String url = '';
      int size = 0;
      final assets = j['assets'];
      if (assets is List) {
        for (final a in assets) {
          if (a is Map && '${a['name']}'.endsWith('.apk')) {
            url = '${a['browser_download_url']}';
            size = (a['size'] is int) ? a['size'] as int : 0;
            break;
          }
        }
      }
      if (url.isEmpty || !mounted) return;
      setState(() {
        _build = n;
        _name = '${j['name'] ?? tag}';
        _url = url;
        _size = size;
      });
    } catch (_) {
      // مفيش نت أو GitHub مش بيرد: مفيش كارت، ومفيش مشكلة
    }
  }

  Future<void> _install() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _prog = 0;
      _err = '';
    });
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/IRIS-update-$_build.apk');
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(_url));
        final resp = await client.send(req).timeout(const Duration(seconds: 30));
        if (resp.statusCode != 200) {
          throw Exception('التحميل رجع كود ${resp.statusCode}');
        }
        final total = resp.contentLength ?? _size;
        var got = 0;
        final sink = f.openWrite();
        try {
          await for (final chunk in resp.stream) {
            sink.add(chunk);
            got += chunk.length;
            if (total > 0 && mounted) setState(() => _prog = got / total);
          }
        } finally {
          await sink.close();
        }
        if (total > 0 && got < total) {
          throw Exception('التحميل اتقطع قبل ما يخلص');
        }
      } finally {
        client.close();
      }
      final r = await OpenFilex.open(f.path,
          type: 'application/vnd.android.package-archive');
      if (r.type != ResultType.done && mounted) {
        setState(() => _err = 'التثبيت ما بدأش: ${r.message}');
      }
    } catch (e) {
      if (mounted) setState(() => _err = 'مقدرتش أنزّل التحديث: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _mb(int b) => (b / 1048576).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    if (_url.isEmpty) {
      if (!widget.alwaysShow) return const SizedBox.shrink();
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _acc.withOpacity(.4))),
        child: Row(children: [
          const Icon(Icons.system_update_alt_rounded, color: _acc, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _upToDate
                  ? 'إنت على آخر إصدار (بناء $kBuildNumber)'
                  : 'بيدور على تحديث…',
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _acc.withOpacity(.4))),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(children: [
              Icon(Icons.system_update_alt_rounded, color: _acc, size: 22),
              SizedBox(width: 8),
              Text('في تحديث جديد',
                  style: TextStyle(
                      color: _acc, fontWeight: FontWeight.w800, fontSize: 14)),
            ]),
            const SizedBox(height: 6),
            Text(
                '$_name${_size > 0 ? '  ·  ${_mb(_size)} ميجا' : ''}\nالتحميل بيستهلك باقة الإنترنت.',
                style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.5)),
            if (_busy) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: _prog > 0 ? _prog : null,
                  color: _acc,
                  backgroundColor: Colors.white12),
            ],
            if (_err.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(_err,
                  style: const TextStyle(color: Color(0xFFE57373), fontSize: 13, height: 1.4)),
            ],
            const SizedBox(height: 10),
            Row(children: [
              GestureDetector(
                  onTap: _install,
                  child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                          color: _acc, borderRadius: BorderRadius.circular(12)),
                      child: Text(_err.isEmpty ? 'نزّل وثبّت' : 'حاول تاني',
                          style: const TextStyle(
                              color: Colors.black, fontWeight: FontWeight.w800)))),
              const SizedBox(width: 14),
              GestureDetector(
                  onTap: () => setState(() => _hidden = true),
                  child: const Text('مش دلوقتي',
                      style: TextStyle(color: Colors.white54))),
            ]),
          ]),
    );
  }
}

/// صفحة فحص التحديث من القائمة: نفس الكارت الحقيقي، وبتقول لو مفيش تحديث.
class UpdateCheckPage extends StatelessWidget {
  const UpdateCheckPage({super.key});
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0B141C),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0B141C),
            foregroundColor: Colors.white,
            title: const Text('التحديثات'),
          ),
          body: const Padding(
            padding: EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.topCenter,
              child: UpdateCard(alwaysShow: true),
            ),
          ),
        ),
      );
}

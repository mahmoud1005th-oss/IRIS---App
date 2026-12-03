import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

// الخريطة: بيانات OpenStreetMap (مجانية، من غير جوجل ولا مفتاح).
// البحث عن مكان بيستخدم Nominatim (مجاني، بحد طلب في الثانية، بنبعت من الزرار بس).
// الاستخدام الخفيف بس: سياسة OSM بتمنع التحميل الكتير.
const Color _bg = Color(0xFF05070D);
const Color _card = Color(0xFF11151D);
const Color _acc = Color(0xFF9DB9CE);

class _Place {
  final String name;
  final LatLng pos;
  const _Place(this.name, this.pos);
}

class IrisMapPage extends StatefulWidget {
  const IrisMapPage({super.key});

  @override
  State<IrisMapPage> createState() => _IrisMapPageState();
}

class _IrisMapPageState extends State<IrisMapPage> {
  final MapController _map = MapController();
  final TextEditingController _q = TextEditingController();
  LatLng _center = const LatLng(30.0444, 31.2357); // القاهرة
  LatLng? _pin;
  List<_Place> _results = <_Place>[];
  bool _busy = false;
  String _msg = '';
  double _zoom = 11;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _q.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final t = _q.text.trim();
    if (t.isEmpty || _busy) return;
    // حد الخدمة: طلب واحد في الثانية
    final wait = DateTime.now().difference(_last);
    if (wait < const Duration(seconds: 1)) {
      await Future<void>.delayed(const Duration(seconds: 1) - wait);
    }
    _last = DateTime.now();
    setState(() {
      _busy = true;
      _msg = '';
    });
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', <String, String>{
        'format': 'jsonv2',
        'limit': '6',
        'accept-language': 'ar',
        'q': t,
      });
      final res = await http
          .get(uri, headers: <String, String>{
            'User-Agent': 'IRIS-App/3.9 (Flutter personal assistant app)'
          })
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        if (mounted) setState(() => _msg = 'البحث مش شغال دلوقتي، جرّب بعد شوية');
        return;
      }
      final l = jsonDecode(utf8.decode(res.bodyBytes)) as List;
      final out = <_Place>[];
      for (final x in l) {
        if (x is Map) {
          final la = double.tryParse('${x['lat']}');
          final lo = double.tryParse('${x['lon']}');
          if (la != null && lo != null) {
            out.add(_Place('${x['display_name'] ?? ''}', LatLng(la, lo)));
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _results = out;
        if (out.isEmpty) _msg = 'مالقيتش المكان ده';
      });
    } catch (_) {
      if (mounted) setState(() => _msg = 'مفيش اتصال أو البحث وقف');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _go(_Place p) {
    FocusScope.of(context).unfocus();
    setState(() {
      _pin = p.pos;
      _center = p.pos;
      _zoom = 15;
      _results = <_Place>[];
    });
    _map.move(p.pos, 15);
  }

  void _zoomBy(double d) {
    final z = (_zoom + d).clamp(3.0, 18.0);
    setState(() => _zoom = z);
    _map.move(_map.camera.center, z);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(children: [
                IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop()),
                const Text('الخريطة',
                    style: TextStyle(
                        color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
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
                    controller: _q,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'ابحث عن مكان',
                        hintStyle: TextStyle(color: Colors.white38)),
                  ),
                ),
                if (_busy)
                  const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: _acc))
                else
                  IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, color: _acc),
                      onPressed: _search),
              ]),
            ),
            if (_msg.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(_msg,
                    style: const TextStyle(color: Colors.white54, fontSize: 13)),
              ),
            if (_results.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 220),
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                decoration: BoxDecoration(
                    color: _card, borderRadius: BorderRadius.circular(14)),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final r in _results)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.place_outlined, color: _acc),
                        title: Text(r.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () => _go(r),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: Stack(children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: _zoom,
                    minZoom: 3,
                    maxZoom: 18,
                    onTap: (tapPos, point) => setState(() => _pin = point),
                    onPositionChanged: (cam, _) => _zoom = cam.zoom,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.iris_app',
                    ),
                    if (_pin != null)
                      MarkerLayer(markers: <Marker>[
                        Marker(
                          point: _pin!,
                          width: 40,
                          height: 40,
                          child: const Icon(Icons.location_on,
                              color: Color(0xFFE57373), size: 36),
                        ),
                      ]),
                    const RichAttributionWidget(
                      attributions: <SourceAttribution>[
                        TextSourceAttribution('© OpenStreetMap contributors'),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  left: 12,
                  bottom: 48,
                  child: Column(children: [
                    _zbtn(Icons.add_rounded, () => _zoomBy(1)),
                    const SizedBox(height: 8),
                    _zbtn(Icons.remove_rounded, () => _zoomBy(-1)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _zbtn(IconData ic, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
              color: _card.withOpacity(.92),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white24)),
          child: Icon(ic, color: Colors.white),
        ),
      );
}

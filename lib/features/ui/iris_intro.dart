import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'iris_onboard.dart';
import 'login_page.dart' show LoginPage, kIrisAccent;

// أنيميشن أول فتح: خطوط دوائر اللوجو بترتسم، وبعدين اللوجو الصلب بتوهج، وبعدها الاسم والشعار
class IrisIntro extends StatefulWidget {
  /// للمعاينة بس: يثبّت الأنيميشن عند نقطة (٠ إلى ١) من غير ما يكمل لشاشة الدخول
  final double? freezeAt;
  const IrisIntro({super.key, this.freezeAt});

  @override
  State<IrisIntro> createState() => _IrisIntroState();
}

class _IrisIntroState extends State<IrisIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4600));

  @override
  void initState() {
    super.initState();
    if (widget.freezeAt != null) {
      _c.value = widget.freezeAt!.clamp(0.0, 1.0);
    } else {
      _c.forward().whenComplete(_next);
    }
  }

  bool _going = false;
  Future<void> _next() async {
    if (_going || !mounted) return;
    _going = true;
    var seen = false;
    try {
      final sp = await SharedPreferences.getInstance();
      seen = sp.getBool(kOnboardSeenKey) ?? false;
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 700),
      pageBuilder: (_, __, ___) => seen ? const LoginPage() : const IrisOnboard(),
      transitionsBuilder: (_, a, __, child) =>
          FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b, [Curve c = Curves.easeOut]) =>
      c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final d = math.min(size.width * 0.62, 300.0);
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.freezeAt == null ? _next : null,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final trace = _seg(t, 0.03, 0.50, Curves.easeInOutCubic);
            final linesFade = 1 - _seg(t, 0.46, 0.66);
            final solid = _seg(t, 0.44, 0.68);
            final glow = _seg(t, 0.40, 0.75) * (0.8 + 0.2 * math.sin(t * 18));
            final name = _seg(t, 0.66, 0.86);
            final tag = _seg(t, 0.78, 0.97);
            final lift = _seg(t, 0.62, 0.88, Curves.easeInOutCubic);
            return Stack(
              fit: StackFit.expand,
              children: [
                // هالة خلفية ناعمة
                Center(
                  child: Opacity(
                    opacity: (0.10 + 0.35 * glow).clamp(0.0, 1.0),
                    child: Container(
                      width: d * 2.1,
                      height: d * 2.1,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [
                          Color(0x669DB9CE),
                          Color(0x00000000),
                        ]),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(0, -0.12 - 0.10 * lift),
                  child: SizedBox(
                    width: d,
                    height: d,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // الخطوط الرفيعة وهي بترتسم بشكل دائري
                        if (linesFade > 0)
                          Opacity(
                            opacity: linesFade,
                            child: ShaderMask(
                              blendMode: BlendMode.dstIn,
                              shaderCallback: (r) => SweepGradient(
                                startAngle: -math.pi / 2,
                                endAngle: 1.5 * math.pi,
                                colors: const [
                                  Colors.white,
                                  Colors.white,
                                  Color(0x00FFFFFF),
                                  Color(0x00FFFFFF),
                                ],
                                stops: [
                                  0,
                                  trace,
                                  (trace + 0.02).clamp(0.0, 1.0),
                                  1,
                                ],
                              ).createShader(r),
                              child: Image.asset('assets/icon/lines.png',
                                  color: kIrisAccent,
                                  colorBlendMode: BlendMode.srcIn,
                                  fit: BoxFit.contain),
                            ),
                          ),
                        // اللوجو الصلب بتدرج وتوهج
                        Opacity(
                          opacity: solid,
                          child: Transform.scale(
                            scale: 0.94 + 0.06 * solid,
                            child: ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (r) => const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFD3E3EF), kIrisAccent, Color(0xFF5E7F96)],
                              ).createShader(r),
                              child: Image.asset('assets/icon/art.png',
                                  fit: BoxFit.contain),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // الاسم والشعار
                Align(
                  alignment: const Alignment(0, 0.50),
                  child: Opacity(
                    opacity: name,
                    child: Transform.translate(
                      offset: Offset(0, 14 * (1 - name)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('IRIS',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 44,
                                  fontStyle: FontStyle.italic,
                                  fontFamily: 'IrisSerif',
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 10,
                                  shadows: [
                                    Shadow(
                                        color: kIrisAccent.withOpacity(0.6),
                                        blurRadius: 22)
                                  ])),
                          const SizedBox(height: 10),
                          Opacity(
                            opacity: tag,
                            child: Directionality(
                              textDirection: irisRtl ? TextDirection.rtl : TextDirection.ltr,
                              child: Text(tr('tagline'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 14.5,
                                      letterSpacing: 0.6)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

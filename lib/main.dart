import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'features/ui/iris_intro.dart';
import 'l10n.dart';
import 'features/ui/v34_home.dart';
import 'features/ui/login_page.dart' show LoginPage;
import 'features/ui/admin_ui.dart';
import 'core/services/auth_service.dart';
import 'core/database/database_helper.dart';
import 'core/services/wake_word.dart';
import 'core/services/wake_listener.dart';
import 'features/live/live_page.dart';

/// مفتاح الجذر، عشان كلمة التنبيه تفتح شاشة الكلام من أي مكان.
final GlobalKey<NavigatorState> irisNavKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initIrisLang();

  // محمود هيحط رابط Supabase والمفتاح في core/services/auth_service.dart
  // طالما المفاتيح Placeholder التطبيق هيشتغل عادي من غير تسجيل دخول
  if (supabaseConfigured) {
    try {
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
    } catch (e) {
      debugPrint('Supabase init failed: $e');
    }
  }

  // تشغيل المهام الدورية في الخلفية (لحذف الملفات القديمة)
  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
  await Workmanager().registerPeriodicTask(
    "iris_cleanup", "cleanupTask",
    frequency: const Duration(hours: 12),
  );

  // كلمة التنبيه: المحرك بيدخل هنا، والكلمة بتفتح شاشة الكلام.
  WakeWord.engine = OpenWakeWordEngine();
  WakeWord.onWake = (_) {
    // الكلمة ممكن تتلقط والتطبيق في الخلفية أو الشاشة مقفولة.
    WakeWord.bringToFront();
    final nav = irisNavKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(builder: (_) => const LivePage()));
  };

  runApp(const IrisApp());
}

// الكود اللي بيشتغل في الخلفية
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == "cleanupTask") {
      await DatabaseHelper.instance.deleteExpiredData();
    }
    return Future.value(true);
  });
}

class IrisApp extends StatelessWidget {
  const IrisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'I.R.I.S',
      navigatorKey: irisNavKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        primaryColor: Colors.cyanAccent,
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        }),
      ),
      home: const AuthGate(), // بيشوف المستخدم مسجل ولا لأ
    );
  }
}

// بوابة الدخول: لو فيه جلسة مسجلة يدخل على طول، غير كده يبدأ بأنيميشن البداية
// في أول تشغيل فقط، وبعدها يفتح على المحادثة مباشرة (V3.1)
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  // وضع الاختبار: false = الأنيميشن يظهر كل تشغيل، true = أول تشغيل بس
  static const bool kIntroFirstLaunchOnly = true;

  static const String kIntroSeenKey = 'intro_seen';

  Future<bool> _introSeen() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool(kIntroSeenKey) ?? false;
    if (!seen) await prefs.setBool(kIntroSeenKey, true); // أول مرة بس
    return seen;
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService();
    if (auth.isSignedIn) {
      return const IrisHome();
    }
    // وضع الاختبار: الأنيميشن بيظهر كل تشغيل. لما محمود يثبت الشكل النهائي
    // نرجع kIntroFirstLaunchOnly = true فيشتغل أول مرة بس
    if (!kIntroFirstLaunchOnly) {
      return const IrisIntro();
    }
    // أنيميشن البداية بيظهر أول مرة بس؛ من تاني مرة يفتح على المحادثة على طول
    return FutureBuilder<bool>(
      future: _introSeen(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Scaffold(backgroundColor: Colors.black);
        }
        return snap.data! ? const LoginPage() : const IrisIntro();
      },
    );
  }
}

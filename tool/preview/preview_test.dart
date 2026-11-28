// معاينة الواجهة: بيرسم الشاشات الحقيقية بنفس كود التطبيق ويطلّعها صور PNG (من غير APK)
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iris_app/l10n.dart';
import 'package:iris_app/features/ui/iris_intro.dart';
import 'package:iris_app/features/ui/onboarding_ui.dart';
import 'package:iris_app/features/ui/iris_onboard.dart';
import 'package:iris_app/features/ui/login_page.dart';
import 'dart:convert';
import 'package:iris_app/features/ui/v34_home.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, List<String> paths) async {
  final l = FontLoader(family);
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) {
      final b = f.readAsBytesSync();
      l.addFont(Future.value(ByteData.view(Uint8List.fromList(b).buffer)));
    } else {
      // ignore: avoid_print
      print('missing font file: $p');
    }
  }
  await l.load();
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        primaryColor: Colors.cyanAccent,
        fontFamilyFallback: const ['Cairo'],
      ),
      home: home,
    );

Future<void> _shot(WidgetTester t, String name, Widget w,
    {Duration wait = const Duration(milliseconds: 1500)}) async {
  await t.pumpWidget(_app(KeyedSubtree(key: ValueKey(name), child: w)));
  await t.runAsync(() async {
    final ctx = t.element(find.byType(Scaffold).first);
    for (final a in ['assets/icon/art.png', 'assets/icon/lines.png', 'assets/logo.png']) {
      try {
        await precacheImage(AssetImage(a), ctx);
      } catch (_) {}
    }
  });
  await t.pump();
  await t.pump(wait);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
}

void main() {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final mf = '$root/bin/cache/artifacts/material_fonts';

  setUpAll(() async {
    await _font('Roboto', [
      '$mf/Roboto-Regular.ttf',
      '$mf/Roboto-Medium.ttf',
      '$mf/Roboto-Bold.ttf',
    ]);
    // المعاينة بس: خط monospace الحقيقي موجود على الموبايل، هنا بنستبدله بـ Roboto عشان الحروف تظهر
    await _font('monospace', ['$mf/Roboto-Regular.ttf']);
    await _font('MaterialIcons', ['$mf/MaterialIcons-Regular.otf']);
    await _font('IrisSerif', ['assets/fonts/PlayfairDisplay-Italic.ttf']);
    await _font('Cairo', ['assets/fonts/Cairo.ttf']);
  });

  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3.0;
    addTearDown(t.view.reset);
  }

  testWidgets('intro frames', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({});
    irisLang.value = 'ar';
    var i = 1;
    for (final f in [0.12, 0.28, 0.45, 0.60, 0.74, 1.0]) {
      await _shot(t, 'intro_${i++}_${(f * 100).round()}', IrisIntro(freezeAt: f),
          wait: const Duration(milliseconds: 50));
    }
  });

  testWidgets('onboarding slides', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({});
    irisLang.value = 'ar';
    for (var i = 0; i < 5; i++) {
      await _shot(t, 'onboard_${i + 1}', IrisOnboard(initialPage: i),
          wait: const Duration(milliseconds: 1300 + 0));
    }
  });

  testWidgets('login first time AR', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({});
    irisLang.value = 'ar';
    await _shot(t, 'login_new_ar', const LoginPage());
  });

  testWidgets('login returning AR', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({'iris_user_email': 'a@b.com'});
    irisLang.value = 'ar';
    await _shot(t, 'login_back_ar', const LoginPage());
  });

  testWidgets('login returning EN + language menu', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({'iris_user_email': 'a@b.com'});
    irisLang.value = 'en';
    await _shot(t, 'login_back_en', const LoginPage());
    await t.tap(find.byIcon(Icons.language));
    await t.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/lang_menu.png'));
  });

  testWidgets('login FR + ES + TR', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({'iris_user_email': 'a@b.com'});
    for (final l in ['fr', 'es', 'tr']) {
      irisLang.value = l;
      await _shot(t, 'login_back_$l', const LoginPage());
    }
  });

  testWidgets('home chat', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({});
    irisLang.value = 'ar';
    await _shot(t, 'chat_home', const IrisHome(name: 'محمود'));
  });

  testWidgets('chat with suggestions (interests: movies + coding)', (t) async {
    phone(t);
    final thread = [
      {'t': 'عايز فيلم أكشن حلو أتفرج عليه', 'me': true},
      {'t': 'جرب Inception أو Mad Max، الاتنين ممتازين.', 'me': false},
      {'t': 'بتعلم فلاتر وعندي bug في الكود', 'me': true},
      {'t': 'ابعتلي الكود وأنا أساعدك.', 'me': false},
    ];
    SharedPreferences.setMockInitialValues(
        {kThreadKey: jsonEncode(thread), 'fp_offer_shown': true});
    irisLang.value = 'ar';
    await _shot(t, 'chat_suggestions', const IrisHome(name: 'محمود'),
        wait: const Duration(milliseconds: 1800));
  });

  testWidgets('chat new user default suggestions', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({'fp_offer_shown': true});
    irisLang.value = 'ar';
    await _shot(t, 'chat_suggestions_new', const IrisHome(name: 'محمود'),
        wait: const Duration(milliseconds: 1800));
  });

  testWidgets('chat code reply with code block', (t) async {
    phone(t);
    final thread = [
      {'t': 'صلح الكود ده في main.dart: الزرار مش بيشتغل', 'me': true},
      {
        't': 'المشكلة إن onPressed بتتنفذ فوراً. غيّرها كده:\n```dart\nElevatedButton(\n  // قبل: onPressed: save(),\n  onPressed: () => save(),\n  child: const Text("حفظ"),\n)\n```\nجرب تدوس الزرار وتشوف إن save بتتنادى مرة واحدة بس.',
        'me': false
      },
    ];
    SharedPreferences.setMockInitialValues(
        {kThreadKey: jsonEncode(thread), 'fp_offer_shown': true});
    irisLang.value = 'ar';
    await _shot(t, 'chat_code', const IrisHome(name: 'محمود'),
        wait: const Duration(milliseconds: 1800));
  });

  testWidgets('profile step (country + gender, no language)', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({});
    irisLang.value = 'ar';
    await _shot(t, 'profile_step', const OnboardingUI(),
        wait: const Duration(milliseconds: 1800));
  });
}

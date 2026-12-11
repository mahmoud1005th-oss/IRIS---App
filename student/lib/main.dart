import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/services/auth_service.dart';
import 'features/student/student_page.dart';
import 'login_page.dart';

const Color kAccent = Color(0xFF9DB9CE);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (supabaseConfigured) {
    try {
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
    } catch (e) {
      debugPrint('supabase init: $e');
    }
  }
  runApp(const StudentApp());
}

class StudentApp extends StatelessWidget {
  const StudentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Student Mode',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        colorScheme:
            const ColorScheme.dark(primary: kAccent, secondary: kAccent),
      ),
      home: const Gate(),
    );
  }
}

/// بوّابة الدخول: حساب بيحفظ تقدّم الطالب، أو متابعة من غير حساب على الجهاز بس.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool _guest = false;
  bool _ready = false;
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _guest = p.getBool('stu_guest') == true;
        _ready = true;
      });
    }).catchError((_) {
      if (mounted) setState(() => _ready = true);
    });
    try {
      _sub = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
        if (mounted) setState(() {});
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String? get _email {
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  String get _name {
    final e = _email ?? '';
    if (e.isEmpty) return '';
    final n = e.split('@').first;
    return n.isEmpty ? '' : n;
  }

  Future<void> _skip() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('stu_guest', true);
    } catch (_) {}
    if (mounted) setState(() => _guest = true);
  }

  Future<void> _signOut() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('stu_guest');
    } catch (_) {}
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    if (mounted) setState(() => _guest = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(
          body: Center(child: CircularProgressIndicator(color: kAccent)));
    }
    final signed = _email != null;
    if (!signed && !_guest) return LoginPage(onSkip: _skip);
    return StudentPage(
      name: _name,
      onSignOut: signed ? _signOut : null,
    );
  }
}

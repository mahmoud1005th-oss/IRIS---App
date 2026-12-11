import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const Color _accent = Color(0xFF9DB9CE);
const Color _card = Color(0xFF111A24);

/// دخول الطالب: إيميل وباسورد على نفس حساب IRIS، أو متابعة من غير حساب.
class LoginPage extends StatefulWidget {
  final VoidCallback onSkip;
  const LoginPage({super.key, required this.onSkip});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _signUp = false;
  String? _error;
  String? _note;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final e = _email.text.trim();
    final p = _pass.text;
    if (e.isEmpty || !e.contains('@')) {
      setState(() => _error = 'اكتب إيميل صحيح');
      return;
    }
    if (p.length < 6) {
      setState(() => _error = 'الباسورد لازم ٦ حروف على الأقل');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _note = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (_signUp) {
        final res = await auth.signUp(email: e, password: p);
        if (res.session == null && mounted) {
          setState(() => _note =
              'بعتنالك إيميل تأكيد. افتحه وأكد الحساب وبعدين ادخل.');
        }
      } else {
        await auth.signInWithPassword(email: e, password: p);
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = err is AuthException ? err.message : '$err');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String hint,
          {bool pass = false, TextInputType? type}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: pass,
          keyboardType: type,
          textDirection: TextDirection.ltr,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: const Color(0xFF1E2833),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/logo.png', height: 96),
                const SizedBox(height: 18),
                const Text('وضع الطالب',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                const Text('الشرح على السبورة، خطوة بخطوة',
                    style: TextStyle(color: Colors.white54, fontSize: 14)),
                const SizedBox(height: 26),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: _card, borderRadius: BorderRadius.circular(16)),
                  child: Column(children: [
                    _field(_email, 'الإيميل',
                        type: TextInputType.emailAddress),
                    _field(_pass, 'الباسورد', pass: true),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(_error!,
                            key: const Key('login_error'),
                            style: const TextStyle(
                                color: Color(0xFFFFB4AB), height: 1.4)),
                      ),
                    if (_note != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(_note!,
                            style: const TextStyle(
                                color: _accent, height: 1.4)),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('login_go'),
                        onPressed: _busy ? null : _go,
                        style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.black,
                            padding:
                                const EdgeInsets.symmetric(vertical: 14)),
                        child: _busy
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black))
                            : Text(_signUp ? 'إنشاء حساب' : 'دخول',
                                style: const TextStyle(fontSize: 16)),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _signUp = !_signUp;
                                _error = null;
                                _note = null;
                              }),
                      child: Text(
                          _signUp
                              ? 'عندي حساب بالفعل'
                              : 'معنديش حساب، أعمل واحد',
                          style: const TextStyle(color: Colors.white70)),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                TextButton(
                  key: const Key('login_skip'),
                  onPressed: _busy ? null : widget.onSkip,
                  child: const Text('متابعة من غير حساب',
                      style: TextStyle(color: Colors.white70)),
                ),
                const SizedBox(height: 4),
                const Text(
                    'من غير حساب، تقدّمك بيتحفظ على الجهاز بس. لو مسحت التطبيق أو غيّرت الموبايل هيضيع.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

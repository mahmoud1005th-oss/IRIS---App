import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// لغات الواجهة: أول تشغيل بتتحدد من لغة الموبايل (من غير موقع ولا GPS). بعد كده اختيار المستخدم بيتحفظ
const List<String> kLangCodes = ['ar', 'en', 'fr', 'es', 'tr'];
const Map<String, String> kLangNames = {
  'ar': 'العربية',
  'en': 'English',
  'fr': 'Français',
  'es': 'Español',
  'tr': 'Türkçe',
};

final ValueNotifier<String> irisLang = ValueNotifier<String>('ar');
const String _kLangKey = 'ui_lang';

Future<void> initIrisLang() async {
  try {
    final sp = await SharedPreferences.getInstance();
    var l = sp.getString(_kLangKey);
    if (l == null || !kLangCodes.contains(l)) {
      final dev = ui.PlatformDispatcher.instance.locale.languageCode;
      l = kLangCodes.contains(dev) ? dev : 'en';
    }
    irisLang.value = l;
  } catch (_) {}
}

Future<void> setIrisLang(String l) async {
  if (!kLangCodes.contains(l)) return;
  irisLang.value = l;
  try {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kLangKey, l);
  } catch (_) {}
}

bool get irisRtl => irisLang.value == 'ar';

String tr(String k) => (_s[k]?[irisLang.value]) ?? (_s[k]?['en']) ?? k;

const Map<String, Map<String, String>> _s = {
  'welcome_new': {
    'ar': 'مرحباً بك',
    'en': 'Welcome',
    'fr': 'Bienvenue',
    'es': 'Bienvenido',
    'tr': 'Hoş geldin',
  },
  'welcome_back': {
    'ar': 'أهلاً بعودتك',
    'en': 'Welcome back',
    'fr': 'Content de vous revoir',
    'es': 'Bienvenido de nuevo',
    'tr': 'Tekrar hoş geldin',
  },
  'sub_new': {
    'ar': 'أنشئ حسابك وابدأ مع آيرس',
    'en': 'Create your account and start with IRIS',
    'fr': 'Créez votre compte et commencez avec IRIS',
    'es': 'Crea tu cuenta y empieza con IRIS',
    'tr': 'Hesabını oluştur ve IRIS ile başla',
  },
  'sub_back': {
    'ar': 'كمّل من حيث وقفت',
    'en': 'Pick up where you left off',
    'fr': 'Reprenez là où vous vous étiez arrêté',
    'es': 'Continúa donde lo dejaste',
    'tr': 'Kaldığın yerden devam et',
  },
  'tagline': {
    'ar': 'ذكاءٌ يرى ما وراء الصورة',
    'en': 'Intelligence that sees beyond the image',
    'fr': "Une intelligence qui voit au-delà de l'image",
    'es': 'Inteligencia que ve más allá de la imagen',
    'tr': 'Görüntünün ötesini gören zekâ',
  },
  'full_name': {
    'ar': 'الاسم الكامل',
    'en': 'Full name',
    'fr': 'Nom complet',
    'es': 'Nombre completo',
    'tr': 'Ad soyad',
  },
  'your_name': {
    'ar': 'اسمك',
    'en': 'Your name',
    'fr': 'Votre nom',
    'es': 'Tu nombre',
    'tr': 'Adın',
  },
  'email': {
    'ar': 'البريد الإلكتروني',
    'en': 'Email address',
    'fr': 'Adresse e-mail',
    'es': 'Correo electrónico',
    'tr': 'E-posta adresi',
  },
  'password': {
    'ar': 'كلمة المرور',
    'en': 'Password',
    'fr': 'Mot de passe',
    'es': 'Contraseña',
    'tr': 'Şifre',
  },
  'forgot': {
    'ar': 'نسيت كلمة المرور؟',
    'en': 'Forgot password?',
    'fr': 'Mot de passe oublié ?',
    'es': '¿Olvidaste tu contraseña?',
    'tr': 'Şifreni mi unuttun?',
  },
  'keep': {
    'ar': 'خليني مسجّل دخول',
    'en': 'Keep me signed in',
    'fr': 'Rester connecté',
    'es': 'Mantener sesión iniciada',
    'tr': 'Oturumum açık kalsın',
  },
  'signin': {
    'ar': 'تسجيل الدخول',
    'en': 'Sign in',
    'fr': 'Se connecter',
    'es': 'Iniciar sesión',
    'tr': 'Giriş yap',
  },
  'create': {
    'ar': 'إنشاء حساب',
    'en': 'Create account',
    'fr': 'Créer un compte',
    'es': 'Crear cuenta',
    'tr': 'Hesap oluştur',
  },
  'already': {
    'ar': 'عندك حساب؟ ',
    'en': 'Already registered? ',
    'fr': 'Déjà inscrit ? ',
    'es': '¿Ya tienes cuenta? ',
    'tr': 'Zaten kayıtlı mısın? ',
  },
  'no_account': {
    'ar': 'معندكش حساب؟ ',
    'en': "Don't have an account? ",
    'fr': 'Pas encore de compte ? ',
    'es': '¿No tienes cuenta? ',
    'tr': 'Hesabın yok mu? ',
  },
  'register_here': {
    'ar': 'سجّل هنا',
    'en': 'Register here',
    'fr': 'Inscrivez-vous',
    'es': 'Regístrate aquí',
    'tr': 'Buradan kaydol',
  },
  'or_with': {
    'ar': 'أو كمّل بواسطة',
    'en': 'OR CONTINUE WITH',
    'fr': 'OU CONTINUER AVEC',
    'es': 'O CONTINÚA CON',
    'tr': 'VEYA ŞUNUNLA DEVAM ET',
  },
  'err_email': {
    'ar': 'اكتب البريد الإلكتروني',
    'en': 'Email is not filled in',
    'fr': "L'e-mail est vide",
    'es': 'Falta el correo electrónico',
    'tr': 'E-posta boş',
  },
  'err_pass': {
    'ar': 'اكتب كلمة المرور',
    'en': 'Password is not filled in',
    'fr': 'Le mot de passe est vide',
    'es': 'Falta la contraseña',
    'tr': 'Şifre boş',
  },
  'err_fill': {
    'ar': 'لسه ما كملتش التسجيل. املأ الخانات الفاضية.',
    'en': "You haven't finished signing in. Fill in the empty fields.",
    'fr': "Vous n'avez pas terminé. Remplissez les champs vides.",
    'es': 'No has terminado. Rellena los campos vacíos.',
    'tr': 'Henüz bitirmedin. Boş alanları doldur.',
  },
  'skip': {
    'ar': 'تخطي',
    'en': 'Skip',
    'fr': 'Passer',
    'es': 'Omitir',
    'tr': 'Geç',
  },
  'next': {
    'ar': 'التالي',
    'en': 'Next',
    'fr': 'Suivant',
    'es': 'Siguiente',
    'tr': 'İleri',
  },
  'start': {
    'ar': 'ابدأ',
    'en': 'Get started',
    'fr': 'Commencer',
    'es': 'Empezar',
    'tr': 'Başla',
  },
  'have_account': {
    'ar': 'عندي حساب بالفعل',
    'en': 'I already have an account',
    'fr': "J'ai déjà un compte",
    'es': 'Ya tengo una cuenta',
    'tr': 'Zaten hesabım var',
  },
  'ob1_t': {
    'ar': "أمانك أولاً",
    'en': "Security comes first",
    'fr': "Votre sécurité d'abord",
    'es': "Tu seguridad primero",
    'tr': "Önce güvenliğin",
  },
  'ob1_s': {
    'ar': "بياناتك ومحادثاتك محمية، ومفيش حد غيرك يشوفها.",
    'en': "Your data and chats are protected, and only you can see them.",
    'fr': "Vos données et conversations sont protégées, vous seul y avez accès.",
    'es': "Tus datos y chats están protegidos y solo tú puedes verlos.",
    'tr': "Verilerin ve sohbetlerin korunur, sadece sen görürsün.",
  },
  'ob2_t': {
    'ar': "سرعة بديهة",
    'en': "Quick wit",
    'fr': "Vive d'esprit",
    'es': "Rapidez mental",
    'tr': "Hızlı zekâ",
  },
  'ob2_s': {
    'ar': "بيفهمك من أول كلمة ويرد في لحظتها.",
    'en': "It gets you from the first word and answers instantly.",
    'fr': "Il vous comprend dès le premier mot et répond aussitôt.",
    'es': "Te entiende desde la primera palabra y responde al instante.",
    'tr': "İlk kelimeden anlar, anında cevap verir.",
  },
  'ob3_t': {
    'ar': "نشتغل مع بعض",
    'en': "Better together",
    'fr': "Plus forts ensemble",
    'es': "Mejor juntos",
    'tr': "Birlikte daha iyi",
  },
  'ob3_s': {
    'ar': "آيرس بيوصّل أفكارك ببعض، ويشتغل معاك خطوة بخطوة.",
    'en': "IRIS connects your ideas and works with you step by step.",
    'fr': "IRIS relie vos idées et avance avec vous pas à pas.",
    'es': "IRIS conecta tus ideas y trabaja contigo paso a paso.",
    'tr': "IRIS fikirlerini birbirine bağlar, seninle adım adım çalışır.",
  },
  'ob4_t': {
    'ar': "عزيمة ما بتنكسر",
    'en': "Determination that holds",
    'fr': "Une détermination sans faille",
    'es': "Determinación que no se rompe",
    'tr': "Yılmaz azim",
  },
  'ob4_s': {
    'ar': "كل سؤال صعب له طريق، وآيرس بيكمّل معاك لحد القمة.",
    'en': "Every hard question has a path, and IRIS stays with you to the top.",
    'fr': "Chaque question difficile a son chemin, IRIS reste avec vous jusqu'au sommet.",
    'es': "Cada pregunta difícil tiene su camino, y IRIS te acompaña hasta la cima.",
    'tr': "Her zor sorunun bir yolu var, IRIS zirveye kadar yanında.",
  },
  'ob5_t': {
    'ar': "أهلاً بك في آيرس",
    'en': "Welcome to IRIS",
    'fr': "Bienvenue sur IRIS",
    'es': "Bienvenido a IRIS",
    'tr': "IRIS'e hoş geldin",
  },
  'ob5_s': {
    'ar': "ذكاءٌ يرى ما وراء الصورة. يلا نبدأ.",
    'en': "Intelligence that sees beyond the image. Let's begin.",
    'fr': "Une intelligence qui voit au-delà de l'image. Commençons.",
    'es': "Inteligencia que ve más allá de la imagen. Empecemos.",
    'tr': "Görüntünün ötesini gören zekâ. Başlayalım.",
  },
};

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
    'ar': 'اسأل بلهجتك',
    'en': 'Ask in your own words',
    'fr': 'Parlez comme vous êtes',
    'es': 'Pregunta a tu manera',
    'tr': 'Kendi şivenle sor',
  },
  'ob1_s': {
    'ar': 'آيرس بيفهمك بلهجتك ولغتك، ويرد عليك بنفس طريقتك.',
    'en': 'IRIS understands your dialect and language, and answers the way you speak.',
    'fr': 'IRIS comprend votre dialecte et votre langue, et répond comme vous parlez.',
    'es': 'IRIS entiende tu dialecto y tu idioma, y responde como hablas.',
    'tr': 'IRIS şiveni ve dilini anlar, senin gibi konuşarak cevap verir.',
  },
  'ob2_t': {
    'ar': 'صوتك يكفي',
    'en': 'Just use your voice',
    'fr': 'Votre voix suffit',
    'es': 'Tu voz basta',
    'tr': 'Sesin yeter',
  },
  'ob2_s': {
    'ar': 'اتكلم وآيرس يسمعك، وبعدين يرد عليك بصوت عربي.',
    'en': 'Speak and IRIS listens, then answers out loud.',
    'fr': 'Parlez, IRIS vous écoute puis répond à voix haute.',
    'es': 'Habla y IRIS te escucha, luego responde en voz alta.',
    'tr': 'Konuş, IRIS dinlesin ve sesli cevap versin.',
  },
  'ob3_t': {
    'ar': 'بحث مباشر في الويب',
    'en': 'Live web search',
    'fr': 'Recherche web en direct',
    'es': 'Búsqueda web en vivo',
    'tr': 'Canlı web araması',
  },
  'ob3_s': {
    'ar': 'أخبار وأسعار ومعلومات محدّثة، من غير ما تسيب المحادثة.',
    'en': 'Fresh news, prices and facts, without leaving the chat.',
    'fr': 'Actualités, prix et infos à jour, sans quitter la conversation.',
    'es': 'Noticias, precios y datos al día, sin salir del chat.',
    'tr': 'Güncel haber, fiyat ve bilgiler, sohbetten çıkmadan.',
  },
  'ob4_t': {
    'ar': 'بيختار النموذج المناسب',
    'en': 'It picks the right model',
    'fr': 'Il choisit le bon modèle',
    'es': 'Elige el modelo adecuado',
    'tr': 'Doğru modeli kendisi seçer',
  },
  'ob4_s': {
    'ar': 'سريع للأسئلة الخفيفة وأقوى للأسئلة الصعبة، تلقائياً.',
    'en': 'Fast for light questions, stronger for hard ones, automatically.',
    'fr': 'Rapide pour les questions simples, plus puissant pour les difficiles, automatiquement.',
    'es': 'Rápido para preguntas simples y más potente para las difíciles, automáticamente.',
    'tr': 'Kolay sorularda hızlı, zor sorularda daha güçlü, otomatik.',
  },
  'ob5_t': {
    'ar': 'بياناتك خاصة بيك',
    'en': 'Your data stays yours',
    'fr': 'Vos données restent privées',
    'es': 'Tus datos son tuyos',
    'tr': 'Verilerin sana ait',
  },
  'ob5_s': {
    'ar': 'محادثاتك محمية، ومفيش حد غيرك يشوفها.',
    'en': 'Your chats are protected and only you can see them.',
    'fr': 'Vos conversations sont protégées, vous seul pouvez les voir.',
    'es': 'Tus chats están protegidos y solo tú puedes verlos.',
    'tr': 'Sohbetlerin korunur, sadece sen görürsün.',
  },
};

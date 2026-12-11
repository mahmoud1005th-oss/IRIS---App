/// فهم نية السؤال اللي محتاج معلومة لحظية (سعر، طقس، أخبار، نتيجة).
/// الهدف: من الجملة اللي المستخدم كتبها بأي صيغة مصرية، نطلّع صيغة بحث واضحة
/// بدل ما نلزق كلمة "سعر" قدام أي سؤال.
library;

enum LiveKind { price, weather, news, result }

class LiveIntent {
  final LiveKind kind;
  final String query; // الصيغة اللي بتتبعت للسيرفر عشان تشغّل البحث
  final String? subject; // الموضوع لو اتحدد (دهب، الدولار، القاهرة ...)
  const LiveIntent(this.kind, this.query, [this.subject]);
}

String _norm(String s) => s
    .replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '')
    .replaceAll('أ', 'ا')
    .replaceAll('إ', 'ا')
    .replaceAll('آ', 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll('ـ', '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

const _weatherWords = ['الجو', 'جو', 'الطقس', 'طقس', 'حراره', 'الحراره', 'مطر', 'شمس', 'برد'];
const _newsWords = ['اخبار', 'خبر', 'اخر الاخبار'];
const _resultWords = ['نتيجه', 'نتايج', 'ماتش', 'مباراه', 'المباراه'];
const _priceWords = [
  'سعر', 'اسعار', 'بكام', 'بكم', 'كام', 'عامل كام', 'عامل ايه', 'سعره',
  'غالي', 'رخيص', 'نازل ولا طالع', 'طالع ولا نازل',
];

/// السلع والعملات: بنحوّل الاسم لصيغة البحث المعروفة.
const _commodities = <String, String>{
  'دهب': 'الذهب',
  'ذهب': 'الذهب',
  'فضه': 'الفضة',
  'دولار': 'الدولار',
  'يورو': 'اليورو',
  'ريال': 'الريال',
  'درهم': 'الدرهم',
  'جنيه': 'الجنيه',
  'بنزين': 'البنزين',
  'سولار': 'السولار',
  'بترول': 'البترول',
  'كهربا': 'الكهرباء',
  'كهرباء': 'الكهرباء',
  'حديد': 'الحديد',
  'اسمنت': 'الأسمنت',
  'عيش': 'العيش',
  'خبز': 'الخبز',
  'لحمه': 'اللحوم',
  'فراخ': 'الدواجن',
  'بيض': 'البيض',
  'سكر': 'السكر',
  'ارز': 'الأرز',
  'زيت': 'الزيت',
};

const _cities = <String, String>{
  'القاهره': 'القاهرة', 'قاهره': 'القاهرة', 'القاهرة': 'القاهرة',
  'الاسكندريه': 'الإسكندرية', 'اسكندريه': 'الإسكندرية',
  'الجيزه': 'الجيزة', 'جيزه': 'الجيزة',
  'المنصوره': 'المنصورة', 'طنطا': 'طنطا', 'اسيوط': 'أسيوط',
  'الاقصر': 'الأقصر', 'اسوان': 'أسوان', 'بورسعيد': 'بورسعيد',
  'السويس': 'السويس', 'الاسماعيليه': 'الإسماعيلية', 'دمياط': 'دمياط',
  'الزقازيق': 'الزقازيق', 'بنها': 'بنها', 'الفيوم': 'الفيوم',
  'المنيا': 'المنيا', 'سوهاج': 'سوهاج', 'قنا': 'قنا',
  'الغردقه': 'الغردقة', 'شرم': 'شرم الشيخ', 'مطروح': 'مرسى مطروح',
  'مكه': 'مكة', 'المدينه': 'المدينة', 'الرياض': 'الرياض',
  'دبي': 'دبي', 'جده': 'جدة',
};

String? _find(String n, List<String> words) {
  for (final w in words) {
    if (RegExp('(^|\\s)(ال)?${RegExp.escape(w)}(\\s|\$)').hasMatch(n)) return w;
  }
  return null;
}

String? _city(String n) {
  for (final k in _cities.keys) {
    if (n.contains(k)) return _cities[k];
  }
  return null;
}

String? _commodity(String n) {
  for (final k in _commodities.keys) {
    if (RegExp('(^|\\s)(ال)?${RegExp.escape(k)}(\\s|\$)').hasMatch(n)) return _commodities[k];
  }
  return null;
}

const _stop = {
  'النهارده', 'النهاردة', 'دلوقتي', 'دلوقت', 'اليوم', 'كام', 'ايه', 'فى', 'في',
  'من', 'على', 'عايز', 'اعرف', 'بقى', 'هو', 'هي', 'بكام', 'بكم', 'سعر',
  'اسعار', 'عامل', 'سعره', 'غالي', 'رخيص', 'نازل', 'طالع', 'ولا', 'بجد',
  'يا', 'ترى', 'دلوقتى', 'الان', 'حاليا', 'بس',
};

/// بيرجّع نية السؤال وصيغة بحث واضحة، أو null لو السؤال مش محتاج معلومة لحظية.
LiveIntent? liveIntent(String text) {
  final n = _norm(text);
  if (n.isEmpty) return null;
  final city = _city(n);

  if (_find(n, _weatherWords) != null) {
    return LiveIntent(LiveKind.weather,
        city == null ? 'حالة الطقس النهارده' : 'حالة الطقس في $city النهارده', city);
  }
  if (_find(n, _resultWords) != null) {
    return LiveIntent(LiveKind.result,
        city == null ? 'نتيجة المباراة النهارده' : 'نتيجة المباراة النهارده في $city', city);
  }
  if (_find(n, _newsWords) != null) {
    return LiveIntent(LiveKind.news,
        city == null ? 'أخبار مصر النهارده' : 'أخبار $city النهارده', city);
  }
  if (_find(n, _priceWords) != null) {
    final c = _commodity(n);
    if (c != null) return LiveIntent(LiveKind.price, 'سعر $c النهارده', c);
    // سعر حاجة معينة مالهاش اسم في القايمة: بنشيل كلمات السؤال ونسيب الموضوع.
    final subject = n
        .split(' ')
        .where((w) => w.isNotEmpty && !_stop.contains(w))
        .join(' ')
        .trim();
    if (subject.isEmpty) return null;
    return LiveIntent(LiveKind.price, 'سعر $subject النهارده', subject);
  }
  return null;
}

/// هل السؤال محتاج معلومة لحظية؟
bool needsLiveData(String text) => liveIntent(text) != null;

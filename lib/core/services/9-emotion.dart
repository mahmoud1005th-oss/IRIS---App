// تعبيرات آيرس: بتتحدد جوه التطبيق من كلمات وعلامات الترقيم (من غير أي تعديل في السيرفر).
enum IrisEmotion { neutral, happy, surprised, angry, thinking }

class EmotionVoice {
  final String style; // جملة الأسلوب اللي بتتبعت لصوت جيميني
  final double pitchDelta; // فرق الطبقة لصوت الموبايل
  final double rateDelta; // فرق السرعة لصوت الموبايل
  const EmotionVoice(this.style, this.pitchDelta, this.rateDelta);
}

const String kBaseStyle =
    'بلهجة مصرية عامية طبيعية، بصوت دافئ وودود وهادي، زي صاحب بيتكلم مع صاحبه، مش بنبرة أخبار ولا فصحى';

const Map<IrisEmotion, EmotionVoice> kEmotionVoice = {
  IrisEmotion.neutral: EmotionVoice(kBaseStyle, 0.0, 0.0),
  IrisEmotion.happy: EmotionVoice(
      'بلهجة مصرية عامية طبيعية، بنبرة سعيدة ومبتسمة ومرحة، زي صاحب فرحان بيتكلم مع صاحبه، مش بنبرة أخبار ولا فصحى',
      0.08, 0.04),
  IrisEmotion.surprised: EmotionVoice(
      'بلهجة مصرية عامية طبيعية، بنبرة متفاجئة ومتحمسة، زي صاحب لسه عارف حاجة غريبة، مش بنبرة أخبار ولا فصحى',
      0.12, 0.04),
  IrisEmotion.angry: EmotionVoice(
      'بلهجة مصرية عامية طبيعية، بنبرة جدية وحازمة وزعلانة شوية، من غير صراخ، مش بنبرة أخبار ولا فصحى',
      -0.08, 0.02),
  IrisEmotion.thinking: EmotionVoice(
      'بلهجة مصرية عامية طبيعية، بنبرة هادية ومتأملة وبطيئة شوية، زي صاحب بيفكر بصوت عالي، مش بنبرة أخبار ولا فصحى',
      -0.03, -0.07),
};

final RegExp _angry = RegExp(
    r'غضب|عصب|ممنوع|خطر|تحذير|أرفض|ارفض|مش مقبول|غير مقبول|مينفعش|مش هينفع|angry|warning|danger|not allowed');
final RegExp _surprised = RegExp(
    r'[!؟?]\s*[!؟?]|واو|ياه|يا نهار|مش معقول|مفاجأة|مفاجاة|غريبة؟|عجيب|مدهش|wow|amazing|incredible|unbelievable');
final RegExp _happy = RegExp(
    r'مبروك|ممتاز|رائع|حلو|تمام|يسعدني|هههه|بالتوفيق|مبسوط|فرحان|عظيم|برافو|ألف مبروك|جميل|great|awesome|congrat|happy|glad|😂|😊|😄|😁|🙂|❤|🎉|👍|🥳|😍');
final RegExp _thinking = RegExp(
    r'خليني أفكر|خليني افكر|ممكن تقصد|مش متأكد|مش متاكد|يعتمد|ربما|يمكن|احتمال|hmm|maybe|perhaps|not sure|\.\.\.|…|🤔');

// قواعد بسيطة بالترتيب: غضب، مفاجأة، فرح، تفكير، وإلا عادي.
IrisEmotion irisEmotionFor(String text) {
  final t = text.trim();
  if (t.isEmpty) return IrisEmotion.neutral;
  if (_angry.hasMatch(t)) return IrisEmotion.angry;
  if (_surprised.hasMatch(t)) return IrisEmotion.surprised;
  if (_happy.hasMatch(t)) return IrisEmotion.happy;
  if (_thinking.hasMatch(t)) return IrisEmotion.thinking;
  if (RegExp(r'[؟?]\s*$').hasMatch(t)) return IrisEmotion.thinking;
  if (RegExp(r'!\s*$').hasMatch(t)) return IrisEmotion.happy;
  return IrisEmotion.neutral;
}

import 'package:flutter/material.dart';
import 'login_page.dart' show kIrisAccent;

// اقتراحات تحت المحادثة: بتتحسب على الموبايل نفسه من آخر رسائل المستخدم (كلمات مفتاحية). مفيش إرسال لأي سيرفر.
class _Cat {
  final String id;
  final List<String> kw; // كلمات دالة (عربي وإنجليزي)
  final List<String> ar;
  final List<String> en;
  const _Cat(this.id, this.kw, this.ar, this.en);
}

const List<_Cat> _cats = [
  _Cat('movies', ['فيلم', 'افلام', 'أفلام', 'مسلسل', 'سينما', 'نتفلكس', 'movie', 'film', 'series', 'netflix', 'anime', 'انمي', 'أنمي'], [
    'تحب أقترح عليك فيلم للسهرة؟',
    'عايز مسلسل جديد تتابعه؟',
    'أقترح عليك فيلم على مزاجك النهاردة؟',
  ], [
    'Want a movie suggestion for tonight?',
    'Looking for a new series to watch?',
    'Want a film that fits your mood today?',
  ]),
  _Cat('code', ['برمجة', 'كود', 'كوده', 'تطبيق', 'فلاتر', 'بايثون', 'جافا', 'code', 'coding', 'python', 'flutter', 'javascript', 'bug', 'api', 'github', 'dart', 'app'], [
    'تحب نتعلم حاجة جديدة النهاردة؟',
    'نبني حاجة سوا؟',
    'عايز نراجع كودك ونحسّنه؟',
  ], [
    'Want to learn something new today?',
    'Shall we build something together?',
    'Want me to review and improve your code?',
  ]),
  _Cat('sport', ['كورة', 'كرة', 'الأهلي', 'الاهلي', 'الزمالك', 'ريال', 'برشلونة', 'ليفربول', 'مباراة', 'ماتش', 'football', 'soccer', 'match', 'gym', 'جيم', 'تمرين', 'رياضة'], [
    'عايز تعرف نتايج ماتشات النهاردة؟',
    'تحب أعملك خطة تمرين بسيطة؟',
    'أحكيلك آخر أخبار فريقك؟',
  ], [
    "Want today's match results?",
    'Want a simple workout plan?',
    'Want the latest news on your team?',
  ]),
  _Cat('music', ['اغنية', 'أغنية', 'اغاني', 'أغاني', 'موسيقى', 'مغني', 'song', 'music', 'playlist', 'album', 'spotify'], [
    'تحب أقترح عليك أغاني على مزاجك؟',
    'نعمل قائمة تشغيل لليوم؟',
  ], [
    'Want song suggestions for your mood?',
    "Shall we make today's playlist?",
  ]),
  _Cat('games', ['لعبة', 'العاب', 'ألعاب', 'بلايستيشن', 'game', 'gaming', 'minecraft', 'pubg', 'fifa', 'steam'], [
    'تحب أرشحلك لعبة جديدة؟',
    'عايز نصائح تكسب بيها في لعبتك؟',
  ], [
    'Want a new game recommendation?',
    'Want tips to win in your game?',
  ]),
  _Cat('food', ['اكل', 'أكل', 'وصفة', 'طبخ', 'مطعم', 'recipe', 'cook', 'food', 'dinner', 'مكرونة', 'فطار', 'غدا', 'عشا'], [
    'تحب أقترح عليك أكلة سهلة النهاردة؟',
    'عايز وصفة من اللي في بيتك؟',
  ], [
    'Want an easy meal idea for today?',
    'Want a recipe from what you have at home?',
  ]),
  _Cat('study', ['مذاكرة', 'امتحان', 'دراسة', 'كلية', 'ثانوية', 'جامعة', 'study', 'exam', 'homework', 'university', 'school', 'مادة', 'شرح'], [
    'عايز نراجع مادة سوا؟',
    'تحب أعملك جدول مذاكرة؟',
  ], [
    'Want to review a subject together?',
    'Want a study schedule?',
  ]),
  _Cat('travel', ['سفر', 'رحلة', 'طيران', 'فندق', 'travel', 'trip', 'flight', 'hotel', 'vacation'], [
    'تحب أخطط لك رحلة؟',
    'عايز أماكن حلوة تزورها؟',
  ], [
    'Want me to plan a trip?',
    'Want nice places to visit?',
  ]),
  _Cat('money', ['فلوس', 'مشروع', 'تجارة', 'بيزنس', 'استثمار', 'عملة', 'money', 'business', 'startup', 'invest', 'crypto', 'سعر'], [
    'عايز أفكار مشروع صغير؟',
    'تحب نتابع الأسعار النهاردة؟',
  ], [
    'Want small business ideas?',
    "Want to check today's prices?",
  ]),
  _Cat('tech', ['موبايل', 'هاتف', 'لاب', 'ذكاء اصطناعي', 'تقنية', 'phone', 'laptop', 'gadget', 'ai', 'chatgpt', 'tech'], [
    'عايز أخبار التقنية النهاردة؟',
    'أقارن لك بين جهازين؟',
  ], [
    "Want today's tech news?",
    'Shall I compare two devices?',
  ]),
];

const List<String> _discoverAr = [
  'اكتشف حاجة جديدة النهاردة',
  'احكيلي معلومة غريبة',
  'اسألني سؤال يفتّح مخي',
];
const List<String> _discoverEn = [
  'Discover something new today',
  'Tell me a surprising fact',
  'Ask me a question that makes me think',
];
const List<String> _defaultsAr = [
  'ساعدني أنظّم يومي',
  'اقترح عليّ فيلم للسهرة',
  'عايز أتعلم حاجة جديدة النهاردة',
];
const List<String> _defaultsEn = [
  'Help me plan my day',
  'Suggest a movie for tonight',
  'I want to learn something new today',
];

/// المخرجات: أسطر اقتراحات. [interests] بترجّع أهم اهتمامات اتلقت (للمعاينة/الشرح)
List<String> irisSuggestions(List<String> userTexts,
    {required bool arabic, DateTime? now, List<String>? interests}) {
  final d = now ?? DateTime.now();
  final day = d.difference(DateTime(d.year, 1, 1)).inDays;
  // آخر ٦٠ رسالة، الأحدث وزنها أكبر
  final recent = userTexts.length > 60
      ? userTexts.sublist(userTexts.length - 60)
      : userTexts;
  final scores = <_Cat, double>{};
  for (var i = 0; i < recent.length; i++) {
    final t = recent[i].toLowerCase();
    final w = 1 + i / recent.length; // 1..2
    for (final c in _cats) {
      for (final k in c.kw) {
        if (t.contains(k)) {
          scores[c] = (scores[c] ?? 0) + w;
          break;
        }
      }
    }
  }
  final top = scores.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final out = <String>[];
  for (final e in top.take(2)) {
    final list = arabic ? e.key.ar : e.key.en;
    out.add(list[day % list.length]);
    interests?.add(e.key.id);
  }
  // تاني اقتراح لأهم اهتمام لو فيه مساحة
  if (top.isNotEmpty) {
    final list = arabic ? top.first.key.ar : top.first.key.en;
    final second = list[(day + 1) % list.length];
    if (!out.contains(second)) out.add(second);
  }
  final disc = arabic ? _discoverAr : _discoverEn;
  out.add(disc[day % disc.length]);
  final defs = arabic ? _defaultsAr : _defaultsEn;
  for (var i = 0; out.length < 5 && i < defs.length; i++) {
    final s = defs[(day + i) % defs.length];
    if (!out.contains(s)) out.add(s);
  }
  return out;
}

class SuggestionStrip extends StatelessWidget {
  final List<String> chips;
  final void Function(String) onTap;
  const SuggestionStrip({super.key, required this.chips, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => GestureDetector(
          onTap: () => onTap(chips[i]),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF0E141B),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kIrisAccent.withOpacity(0.35)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.auto_awesome, size: 14, color: kIrisAccent),
              const SizedBox(width: 6),
              Text(chips[i],
                  style: const TextStyle(color: Colors.white, fontSize: 13.5)),
            ]),
          ),
        ),
      ),
    );
  }
}

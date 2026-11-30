// تحويل LaTeX بسيط لنص يتعرض على السبورة (من غير مكتبات خارجية).
const _sup = {
  '0': '⁰',
  '1': '¹',
  '2': '²',
  '3': '³',
  '4': '⁴',
  '5': '⁵',
  '6': '⁶',
  '7': '⁷',
  '8': '⁸',
  '9': '⁹',
  '+': '⁺',
  '-': '⁻',
  'n': 'ⁿ',
  'x': 'ˣ'
};
const _sub = {
  '0': '₀',
  '1': '₁',
  '2': '₂',
  '3': '₃',
  '4': '₄',
  '5': '₅',
  '6': '₆',
  '7': '₇',
  '8': '₈',
  '9': '₉',
  '+': '₊',
  '-': '₋'
};
const _sym = {
  r'\cdot': '·',
  r'\times': '×',
  r'\div': '÷',
  r'\pm': '±',
  r'\rightarrow': '→',
  r'\to': '→',
  r'\longrightarrow': '→',
  r'\leftarrow': '←',
  r'\Rightarrow': '⇒',
  r'\leq': '≤',
  r'\le': '≤',
  r'\geq': '≥',
  r'\ge': '≥',
  r'\neq': '≠',
  r'\ne': '≠',
  r'\approx': '≈',
  r'\infty': '∞',
  r'\pi': 'π',
  r'\Delta': 'Δ',
  r'\delta': 'δ',
  r'\alpha': 'α',
  r'\beta': 'β',
  r'\gamma': 'γ',
  r'\theta': 'θ',
  r'\lambda': 'λ',
  r'\mu': 'μ',
  r'\omega': 'ω',
  r'\Omega': 'Ω',
  r'\sigma': 'σ',
  r'\rho': 'ρ',
  r'\phi': 'φ',
  r'\int': '∫',
  r'\sum': 'Σ',
  r'\circ': '°',
  r'\degree': '°',
  r'\sqrt': '√',
  r'\rightleftharpoons': '⇌',
  r'\leftrightarrow': '↔',
  r'\ldots': '…',
  r'\dots': '…',
  r'\%': '%',
  r'\,': ' ',
  r'\;': ' ',
  r'\!': '',
  r'\ ': ' ',
  r'\quad': '  ',
  r'\qquad': '  ',
};

String _script(String s, Map<String, String> m) {
  final b = StringBuffer();
  for (final c in s.split('')) {
    final r = m[c];
    if (r == null) return '';
    b.write(r);
  }
  return b.toString();
}

/// يرجع أقرب مجموعة {..} من موضع i (i عند '{') ويرجع [المحتوى، موضع بعد القوس]
(String, int)? _group(String s, int i) {
  if (i >= s.length || s[i] != '{') return null;
  var d = 0;
  for (var j = i; j < s.length; j++) {
    if (s[j] == '{') d++;
    if (s[j] == '}') {
      d--;
      if (d == 0) return (s.substring(i + 1, j), j + 1);
    }
  }
  return null;
}

String texToText(String tex) {
  var s = tex
      .replaceAll(RegExp(r'\$+'), '')
      .replaceAll(r'\left', '')
      .replaceAll(r'\right', '');
  s = s.replaceAllMapped(
      RegExp(
          r'\\(?:text|mathrm|mathbf|mathit|textbf|operatorname)\s*\{([^{}]*)\}'),
      (m) => m.group(1)!);
  // \frac{a}{b}
  var guard = 0;
  while (guard++ < 30) {
    final i = s.indexOf(r'\frac');
    if (i < 0) break;
    final g1 = _group(s, i + 5);
    if (g1 == null) {
      s = s.replaceFirst(r'\frac', '');
      continue;
    }
    final g2 = _group(s, g1.$2);
    if (g2 == null) {
      s = s.replaceFirst(r'\frac', '');
      continue;
    }
    final a = texToText(g1.$1), b = texToText(g2.$1);
    final wa = RegExp(r'^[\w.]+$').hasMatch(a) ? a : '($a)';
    final wb = RegExp(r'^[\w.]+$').hasMatch(b) ? b : '($b)';
    s = s.substring(0, i) + '$wa⁄$wb' + s.substring(g2.$2);
  }
  // \sqrt{x}
  guard = 0;
  while (guard++ < 30) {
    final i = s.indexOf(r'\sqrt{');
    if (i < 0) break;
    final g = _group(s, i + 5);
    if (g == null) break;
    s = s.substring(0, i) + '√(${texToText(g.$1)})' + s.substring(g.$2);
  }
  final keys = _sym.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  for (final k in keys) {
    s = s.replaceAll(k, _sym[k]!);
  }
  s = s.replaceAllMapped(RegExp(r'([²³])\^\{?[23]\}?'), (m) => m.group(1)!);
  // ^{..} / ^x  و _{..} / _x
  s = s.replaceAllMapped(RegExp(r'\^\{([^{}]*)\}|\^(\w)'), (m) {
    final v = m.group(1) ?? m.group(2)!;
    final r = _script(v, _sup);
    return r.isNotEmpty ? r : '^($v)';
  });
  s = s.replaceAllMapped(RegExp(r'_\{([^{}]*)\}|_(\w)'), (m) {
    final v = m.group(1) ?? m.group(2)!;
    final r = _script(v, _sub);
    return r.isNotEmpty ? r : '_($v)';
  });
  s = s
      .replaceAll(RegExp(r'\\[a-zA-Z]+'), '')
      .replaceAll('{', '')
      .replaceAll('}', '');
  return s.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

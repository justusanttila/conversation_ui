/// Sets the TeX that models put in their replies, such as `$\rightarrow$` or
/// `$x^2 \le 10$`, as the plain characters it stands for, so a reply reads
/// "→" rather than showing the markup. Math goes between `$…$`, `$$…$$`,
/// `\(…\)` or `\[…\]`; code is left as written. A span with a command this
/// doesn't know stays as the model wrote it, rather than losing part of it.
String withMathAsText(String markdown) {
  if (!markdown.contains(r'$') && !markdown.contains(r'\')) return markdown;
  final out = StringBuffer();
  final prose = StringBuffer();
  String? fence;
  for (final line in markdown.split('\n').indexed) {
    final text = line.$1 == 0 ? line.$2 : '\n${line.$2}';
    final marker = _fence.firstMatch(line.$2)?.group(1);
    if (fence == null && marker == null) {
      prose.write(text);
      continue;
    }
    out.write(_proseWithMath(prose.toString()));
    prose.clear();
    out.write(text);
    if (fence == null) {
      fence = marker;
    } else if (marker != null &&
        marker[0] == fence[0] &&
        marker.length >= fence.length &&
        line.$2.trim() == marker) {
      fence = null;
    }
  }
  out.write(_proseWithMath(prose.toString()));
  return out.toString();
}

final _fence = RegExp(r'^ {0,3}(`{3,}|~{3,})');

/// Converts the math in [text], which holds no fenced code, leaving inline
/// code spans as they are.
String _proseWithMath(String text) {
  final out = StringBuffer();
  var index = 0;
  while (index < text.length) {
    final char = text[index];
    if (char == '`') {
      final run = _runOf(text, index, '`');
      final close = _closingRun(text, index + run, run);
      if (close < 0) {
        // A stray backtick is only a backtick; the math after it is math.
        out.write('`' * run);
        index += run;
        continue;
      }
      out.write(text.substring(index, close + run));
      index = close + run;
      continue;
    }
    final span = _mathAt(text, index);
    if (span != null) {
      final converted = _tex(span.body);
      if (converted == null) {
        out.write(text.substring(index, span.end));
      } else if (span.display) {
        out.write(converted.trim());
      } else {
        out.write(converted);
      }
      index = span.end;
      continue;
    }
    if (char == r'\' && index + 1 < text.length) {
      out.write(text.substring(index, index + 2));
      index += 2;
      continue;
    }
    out.write(char);
    index++;
  }
  return out.toString();
}

/// Where the next run of exactly [length] backticks starts from [from] on, or
/// -1. A longer or shorter run doesn't close a code span.
int _closingRun(String text, int from, int length) {
  var index = text.indexOf('`', from);
  while (index >= 0) {
    final run = _runOf(text, index, '`');
    if (run == length) return index;
    index = text.indexOf('`', index + run);
  }
  return -1;
}

int _runOf(String text, int index, String char) {
  var end = index;
  while (end < text.length && text[end] == char) {
    end++;
  }
  return end - index;
}

typedef _Span = ({String body, int end, bool display});

/// The math span that starts at [index], if one does.
_Span? _mathAt(String text, int index) {
  if (text.startsWith(r'$$', index)) {
    final close = text.indexOf(r'$$', index + 2);
    if (close < 0) return null;
    final body = text.substring(index + 2, close);
    if (body.trim().isEmpty) return null;
    return (body: body, end: close + 2, display: true);
  }
  for (final (open, shut, display) in const [
    (r'\(', r'\)', false),
    (r'\[', r'\]', true),
  ]) {
    if (!text.startsWith(open, index)) continue;
    final close = text.indexOf(shut, index + 2);
    if (close < 0) return null;
    final body = text.substring(index + 2, close);
    if (body.trim().isEmpty) return null;
    return (body: body, end: close + 2, display: display);
  }
  if (text[index] != r'$') return null;
  // Inline math hugs its dollars, stays on one line, and isn't followed by
  // a digit, so prices ("$5 and $10") stay prices.
  var close = index + 1;
  while (close < text.length) {
    final char = text[close];
    if (char == '\n') return null;
    if (char == r'\') {
      close += 2;
      continue;
    }
    if (char == r'$') break;
    close++;
  }
  if (close >= text.length) return null;
  final body = text.substring(index + 1, close);
  if (body.isEmpty ||
      body.trim() != body ||
      (close + 1 < text.length && _digit.hasMatch(text[close + 1]))) {
    return null;
  }
  return (body: body, end: close + 1, display: false);
}

final _digit = RegExp(r'\d');

/// [body] as plain characters, or null when it holds a command this
/// doesn't know.
String? _tex(String body) {
  final out = StringBuffer();
  var index = 0;
  while (index < body.length) {
    final char = body[index];
    if (char == r'\') {
      final match = _command.matchAsPrefix(body, index + 1);
      if (match == null) {
        // A lone backslash at the end.
        return null;
      }
      final name = match.group(0)!;
      index += 1 + name.length;
      switch (name) {
        case 'text' ||
            'mathrm' ||
            'textrm' ||
            'mathbf' ||
            'textbf' ||
            'mathit' ||
            'textit' ||
            'operatorname' ||
            'mathsf' ||
            'mathtt':
          final group = _group(body, index);
          if (group == null) return null;
          out.write(group.text);
          index = group.end;
        case 'frac' || 'dfrac' || 'tfrac':
          final top = _group(body, index);
          if (top == null) return null;
          final bottom = _group(body, top.end);
          if (bottom == null) return null;
          final a = _tex(top.text);
          final b = _tex(bottom.text);
          if (a == null || b == null) return null;
          out.write('${_wrapped(a)}/${_wrapped(b)}');
          index = bottom.end;
        case 'sqrt':
          final group = _group(body, index);
          if (group == null) return null;
          final inner = _tex(group.text);
          if (inner == null) return null;
          out.write('√${_wrapped(inner)}');
          index = group.end;
        case 'left' || 'right' || 'big' || 'Big' || 'bigg' || 'Bigg':
          break;
        default:
          final symbol = _symbols[name];
          if (symbol == null) return null;
          out.write(symbol);
      }
      continue;
    }
    if (char == '^' || char == '_') {
      final group = _group(body, index + 1);
      if (group == null) return null;
      final inner = _tex(group.text);
      if (inner == null) return null;
      final map = char == '^' ? _superscripts : _subscripts;
      final scripted = inner.split('').map((c) => map[c]).toList();
      out.write(
        scripted.contains(null)
            ? '$char${inner.length == 1 ? inner : '($inner)'}'
            : scripted.join(),
      );
      index = group.end;
      continue;
    }
    if (char == '{' || char == '}') {
      index++;
      continue;
    }
    out.write(char);
    index++;
  }
  return out.toString();
}

final _command = RegExp(r'[A-Za-z]+|.');

String _wrapped(String text) =>
    text.length == 1 || RegExp(r'^\w+$').hasMatch(text) ? text : '($text)';

/// The braced group, or the single character, at [index].
({String text, int end})? _group(String body, int index) {
  while (index < body.length && body[index] == ' ') {
    index++;
  }
  if (index >= body.length) return null;
  if (body[index] != '{') {
    if (body[index] == r'\') {
      final match = _command.matchAsPrefix(body, index + 1);
      if (match == null) return null;
      final end = index + 1 + match.group(0)!.length;
      return (text: body.substring(index, end), end: end);
    }
    return (text: body[index], end: index + 1);
  }
  var depth = 0;
  for (var i = index; i < body.length; i++) {
    if (body[i] == '{') depth++;
    if (body[i] == '}' && --depth == 0) {
      return (text: body.substring(index + 1, i), end: i + 1);
    }
  }
  return null;
}

const _symbols = {
  // Arrows
  'rightarrow': '→', 'to': '→', 'leftarrow': '←', 'gets': '←',
  'leftrightarrow': '↔', 'Rightarrow': '⇒', 'Leftarrow': '⇐',
  'Leftrightarrow': '⇔', 'implies': '⟹', 'impliedby': '⟸', 'iff': '⟺',
  'longrightarrow': '⟶', 'longleftarrow': '⟵', 'Longrightarrow': '⟹',
  'mapsto': '↦', 'uparrow': '↑', 'downarrow': '↓', 'updownarrow': '↕',
  'Uparrow': '⇑', 'Downarrow': '⇓', 'nearrow': '↗', 'searrow': '↘',
  'hookrightarrow': '↪', 'rightleftharpoons': '⇌',
  // Relations
  'le': '≤', 'leq': '≤', 'ge': '≥', 'geq': '≥', 'ne': '≠', 'neq': '≠',
  'approx': '≈', 'sim': '∼', 'simeq': '≃', 'cong': '≅', 'equiv': '≡',
  'propto': '∝', 'll': '≪', 'gg': '≫', 'lt': '<', 'gt': '>',
  'in': '∈', 'notin': '∉', 'ni': '∋', 'subset': '⊂', 'supset': '⊃',
  'subseteq': '⊆', 'supseteq': '⊇', 'perp': '⊥', 'parallel': '∥',
  'mid': '∣',
  // Operators
  'times': '×', 'div': '÷', 'pm': '±', 'mp': '∓', 'cdot': '·', 'ast': '∗',
  'star': '⋆', 'circ': '∘', 'bullet': '•', 'oplus': '⊕', 'otimes': '⊗',
  'cup': '∪', 'cap': '∩', 'setminus': '∖', 'wedge': '∧', 'land': '∧',
  'vee': '∨', 'lor': '∨', 'neg': '¬', 'lnot': '¬', 'sum': '∑', 'prod': '∏',
  'int': '∫', 'oint': '∮', 'partial': '∂', 'nabla': '∇', 'infty': '∞',
  'forall': '∀', 'exists': '∃', 'nexists': '∄', 'emptyset': '∅',
  'varnothing': '∅', 'therefore': '∴', 'because': '∵', 'angle': '∠',
  'triangle': '△', 'square': '□', 'checkmark': '✓', 'dagger': '†',
  'ddagger': '‡', 'prime': '′', 'degree': '°', 'circledR': '®',
  'copyright': '©', 'aleph': 'ℵ', 'hbar': 'ℏ', 'ell': 'ℓ', 'Re': 'ℜ',
  'Im': 'ℑ', 'top': '⊤', 'bot': '⊥', 'vdash': '⊢', 'models': '⊨',
  // Dots and brackets
  'ldots': '…', 'dots': '…', 'cdots': '⋯', 'vdots': '⋮', 'ddots': '⋱',
  'langle': '⟨', 'rangle': '⟩', 'lceil': '⌈', 'rceil': '⌉',
  'lfloor': '⌊', 'rfloor': '⌋', 'lbrace': '{', 'rbrace': '}', 'vert': '|',
  'Vert': '‖',
  // Greek
  'alpha': 'α', 'beta': 'β', 'gamma': 'γ', 'delta': 'δ', 'epsilon': 'ε',
  'varepsilon': 'ε', 'zeta': 'ζ', 'eta': 'η', 'theta': 'θ', 'vartheta': 'ϑ',
  'iota': 'ι', 'kappa': 'κ', 'lambda': 'λ', 'mu': 'μ', 'nu': 'ν', 'xi': 'ξ',
  'pi': 'π', 'varpi': 'ϖ', 'rho': 'ρ', 'varrho': 'ϱ', 'sigma': 'σ',
  'varsigma': 'ς', 'tau': 'τ', 'upsilon': 'υ', 'phi': 'φ', 'varphi': 'φ',
  'chi': 'χ', 'psi': 'ψ', 'omega': 'ω', 'Gamma': 'Γ', 'Delta': 'Δ',
  'Theta': 'Θ', 'Lambda': 'Λ', 'Xi': 'Ξ', 'Pi': 'Π', 'Sigma': 'Σ',
  'Upsilon': 'Υ', 'Phi': 'Φ', 'Psi': 'Ψ', 'Omega': 'Ω',
  // Spacing and escapes
  'quad': ' ', 'qquad': '  ', ',': ' ', ';': ' ', ':': ' ', '!': '',
  ' ': ' ', r'\': ' ', '%': '%', r'$': r'$', '&': '&', '#': '#', '_': '_',
  '{': '{', '}': '}', '|': '‖',
};

const _superscripts = {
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
  '−': '⁻',
  '=': '⁼',
  '(': '⁽',
  ')': '⁾',
  'n': 'ⁿ',
  'i': 'ⁱ',
  '′': '′',
  '∘': '°',
};

const _subscripts = {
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
  '-': '₋',
  '−': '₋',
  '=': '₌',
  '(': '₍',
  ')': '₎',
  'a': 'ₐ',
  'e': 'ₑ',
  'o': 'ₒ',
  'x': 'ₓ',
  'i': 'ᵢ',
  'j': 'ⱼ',
  'n': 'ₙ',
  'k': 'ₖ',
  'm': 'ₘ',
  't': 'ₜ',
};

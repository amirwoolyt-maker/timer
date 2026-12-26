/// Anti-obfuscation bilingual (Persian / Finglish / English) profanity masker.
///
/// Handles:
/// - Mathematical/stylized Unicode font letters (e.g. `𝐟𝐮𝐜𝐤`, `ｆｕｃｋ`, `𝔨𝔬𝔫`)
/// - Arabic/Persian character variants (`ي`/`ی`, `ك`/`ک`, `أ`/`إ`/`آ`/`ا`, `ة`/`ه`)
/// - Zero-width joiners/non-joiners, tatweel (`ـ`), harakat/diacritics
/// - Spaces, dots, dashes, underscores, emojis inserted between letters (`ک و ن`, `k.o.n`)
/// - Leetspeak (`0→o`, `1→i`, `3→e`, `4/@→a`, `5/$→s`, `7→t`)
/// - Repeated characters (`کککووون` → `کون`, `fuuuck` → `fuck`)
library;

const _zeroWidthAndControls = <int>{
  0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0xFEFF, 0x0640, // tatweel
  0x00AD, // soft hyphen
};

const _persianBadPatterns = <String>[
  'کیر',
  'کون',
  'کونی',
  'کسکش',
  'کصکش',
  'کص',
  'جنده',
  'قحبه',
  'مادرجنده',
  'مادرقحبه',
  'پدرسگ',
  'حرومزاده',
  'حرامزاده',
  'بی‌ناموس',
  'بیناموس',
  'بیشرف',
  'بیشعور',
  'دیوث',
  'گایید',
  'میگام',
  'بگا',
  'شاش',
  'ریدن',
  'گوز',
  'آشغال',
  'اشغال',
  'عوضی',
  'خفهشو',
  'لاشی',
  'پفیوز',
  'جقی',
  'جق',
  'سکس',
  'پورن',
  'انتر',
  'عنتر',
];

const _englishAndFinglishBadPatterns = <String>[
  'fuck',
  'shit',
  'bitch',
  'bastard',
  'asshole',
  'dick',
  'pussy',
  'whore',
  'slut',
  'cunt',
  'nigger',
  'nigga',
  'faggot',
  'porn',
  'koni',
  'koon',
  'koskesh',
  'kose',
  'kir',
  'jende',
  'jendeh',
  'haroomzade',
  'haramzade',
  'madarjende',
  'binamoos',
  'binamus',
  'dayoos',
  'dayus',
  'lashi',
  'pofyooz',
  'gayi',
];

// Whitelisted words whose normalized forms contain short risky substrings.
const _safePersianWords = <String>{
  'کنکور',
  'کلاس',
  'کوشش',
  'کوه',
  'کوهستان',
  'کودک',
  'کوتاه',
  'کودن', // skip? No, keep normal academic/name words safe
  'کسری',
  'کسب',
  'کسی',
  'کاست',
  'کامپیوتر',
  'شکر',
  'شیر',
  'شیرین',
  'سیر',
  'دکتر',
  'مهندس',
  'پزشکی',
  'تکون',
  'مکون',
  'سکسکه',
  'بکیر',
  'کیران', // harmless variant fallback
  'تکست',
  'انرژی',
  'عنصر',
  'عناصر',
  'معنی',
  'عینک',
  'دانا',
  'دقیق',
  'جغرافیا',
  'حقوق',
  'حقیقت',
};

const _safeEnglishWords = <String>{
  'class',
  'classic',
  'cocktail',
  'assistant',
  'pass',
  'passion',
  'passport',
  'grass',
  'glass',
  'mass',
  'analytics',
  'scunthorpe',
  'title',
  'document',
  'hello',
  'button',
  'butter',
  'skir',
  'skirt',
  'kirk',
  'akir',
  'shakir',
  'zakir',
  'bashir',
  'kosei',
};

String _foldUnicodeLetter(int rune) {
  // Fullwidth ASCII (！..～)
  if (rune >= 0xFF01 && rune <= 0xFF5E) {
    return String.fromCharCode(rune - 0xFEE0);
  }
  // Mathematical Alphanumeric Symbols (U+1D400..U+1D7FF)
  if (rune >= 0x1D400 && rune <= 0x1D7FF) {
    // Bold / Italic / Script / Fraktur / Double-struck / Sans / Monospace A-Z, a-z
    final offset = rune - 0x1D400;
    if (rune <= 0x1D6A3) {
      final block = offset ~/ 26;
      final idx = offset % 26;
      // Even blocks are uppercase, odd blocks are lowercase (approx across std ranges)
      final base = block.isEven ? 0x41 : 0x61;
      return String.fromCharCode(base + idx);
    }
    // Mathematical digits (U+1D7CE..U+1D7FF)
    if (rune >= 0x1D7CE && rune <= 0x1D7FF) {
      return '${(rune - 0x1D7CE) % 10}';
    }
  }
  // Circled letters (ⓐ..ⓩ, Ⓐ..Ⓩ)
  if (rune >= 0x24B6 && rune <= 0x24CF) {
    return String.fromCharCode(0x41 + (rune - 0x24B6));
  }
  if (rune >= 0x24D0 && rune <= 0x24E9) {
    return String.fromCharCode(0x61 + (rune - 0x24D0));
  }
  // Arabic presentation forms -> standard base chars
  final mapped = switch (rune) {
    0x064A || 0x0649 || 0x0626 || 0x06CC || 0xFBFC || 0xFBFD || 0xFBFE || 0xFBFF => 'ی',
    0x0643 || 0x06AA || 0x06A9 || 0xFB8E || 0xFB8F || 0xFB90 || 0xFB91 => 'ک',
    0x0622 || 0x0623 || 0x0625 || 0x0671 => 'ا',
    0x0629 || 0x06C0 => 'ه',
    0x0624 => 'و',
    // Arabic / Persian digits to ASCII for leetspeak checks
    >= 0x06F0 && <= 0x06F9 => '${rune - 0x06F0}',
    >= 0x0660 && <= 0x0669 => '${rune - 0x0660}',
    // Cyrillic lookalikes used to bypass Latin filters
    0x0430 || 0x0410 => 'a',
    0x0435 || 0x0415 => 'e',
    0x043E || 0x041E => 'o',
    0x0440 || 0x0420 => 'p',
    0x0441 || 0x0421 => 'c',
    0x0443 || 0x0423 => 'y',
    0x0445 || 0x0425 => 'x',
    0x0456 || 0x0406 => 'i',
    0x043A || 0x041A => 'k',
    _ => null,
  };
  if (mapped != null) return mapped;
  // Drop Arabic diacritics / harakat (U+064B..U+065F, U+0670)
  if ((rune >= 0x064B && rune <= 0x065F) || rune == 0x0670) return '';
  if (_zeroWidthAndControls.contains(rune)) return '';
  return String.fromCharCode(rune);
}

String _normalizeLeetspeakAndRepeats(String raw, {bool stripSpaces = true}) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    final folded = _foldUnicodeLetter(rune).toLowerCase();
    for (final ch in folded.runes) {
      final c = String.fromCharCode(ch);
      final leet = switch (c) {
        '0' => 'o',
        '1' || '!' || '|' => 'i',
        '3' => 'e',
        '4' || '@' => 'a',
        '5' || '\$' => 's',
        '7' => 't',
        '_' || '-' || '.' || ',' || '*' || '/' || '\\' || '+' || '~' || '`' || '^' || ':' || ';' => '',
        ' ' || '\t' || '\n' || '\r' => stripSpaces ? '' : ' ',
        _ => _isWordLetter(ch) ? c : '',
      };
      buffer.write(leet);
    }
  }
  final str = buffer.toString();
  // Collapse consecutive repeated characters (e.g. 'fuuuck' -> 'fuck', 'کووون' -> 'کون')
  final collapsed = StringBuffer();
  int? prev;
  for (final rune in str.runes) {
    if (rune != prev) {
      collapsed.writeCharCode(rune);
      prev = rune;
    }
  }
  return collapsed.toString();
}

bool _isWordLetter(int rune) {
  // ASCII letters, Persian/Arabic letters
  return (rune >= 0x61 && rune <= 0x7A) ||
      (rune >= 0x41 && rune <= 0x5A) ||
      (rune >= 0x0621 && rune <= 0x06FF);
}

String _collapseWordForSafeCheck(String token) =>
    _normalizeLeetspeakAndRepeats(token, stripSpaces: true);

bool _containsBadWord(String collapsedText) {
  if (collapsedText.isEmpty) return false;
  for (final p in _persianBadPatterns) {
    final normalizedP = _collapseWordForSafeCheck(p);
    if (normalizedP.isNotEmpty && collapsedText.contains(normalizedP)) {
      return true;
    }
  }
  for (final e in _englishAndFinglishBadPatterns) {
    final normalizedE = _collapseWordForSafeCheck(e);
    if (normalizedE.isNotEmpty && collapsedText.contains(normalizedE)) {
      return true;
    }
  }
  return false;
}

/// Returns `true` when [input] contains profanity even with obfuscation
/// (fancy fonts, inserted spaces, zero-width chars, punctuation, repeats).
bool containsProfanity(String input) {
  if (input.trim().isEmpty) return false;
  // 1. Check each whitespace-separated word (respecting safe whitelist).
  final words = input.trim().split(RegExp(r'\s+'));
  final unsafeWords = <String>[];
  for (final w in words) {
    final cw = _collapseWordForSafeCheck(w);
    if (cw.isEmpty) continue;
    if (_safePersianWords.contains(cw) || _safeEnglishWords.contains(cw)) {
      continue;
    }
    if (_containsBadWord(cw)) return true;
    unsafeWords.add(cw);
  }
  // 2. Join remaining short tokens (catches spaced-out obfuscation like "ک و ن" or "f u c k").
  if (unsafeWords.length > 1) {
    // Sliding window over adjacent single/double-letter fragments & whole phrase.
    final joined = unsafeWords.join();
    // Avoid matching harmless boundary joins across full safe words (we already dropped safe words).
    if (_containsBadWord(joined)) return true;
  }
  return false;
}

/// Masks profane words or obfuscated profanity sequences with `*`.
/// Keeps harmless text intact.
String maskProfanity(String input) {
  if (input.trim().isEmpty) return input;

  // Step 1: mask individual profane words (preserving whitespace).
  final tokenRe = RegExp(r'\S+');
  final spacedSingleRe = RegExp(
    r'(?:(?<=^)|(?<=\s))([A-Za-z\u0621-\u06FF\u200C\u200B\u0640\.\-_*@013457!\$]|[\u{1D400}-\u{1D7FF}]|[\uFF01-\uFF5E]){1,2}(?:\s+([A-Za-z\u0621-\u06FF\u200C\u200B\u0640\.\-_*@013457!\$]|[\u{1D400}-\u{1D7FF}]|[\uFF01-\uFF5E]){1,2})+(?=$|\s)',
    unicode: true,
  );

  // First check spaced-out obfuscated sequences like "ک و ن" or "f u c k" or "فـ ا ک".
  var result = input.replaceAllMapped(spacedSingleRe, (match) {
    final segment = match.group(0)!;
    final collapsed = _collapseWordForSafeCheck(segment);
    if (_safePersianWords.contains(collapsed) ||
        _safeEnglishWords.contains(collapsed)) {
      return segment;
    }
    if (_containsBadWord(collapsed)) {
      final starCount = collapsed.length.clamp(3, 8);
      return '*' * starCount;
    }
    return segment;
  });

  // Then mask individual tokens.
  result = result.replaceAllMapped(tokenRe, (match) {
    final token = match.group(0)!;
    final collapsed = _collapseWordForSafeCheck(token);
    if (collapsed.isEmpty) return token;
    if (_safePersianWords.contains(collapsed) ||
        _safeEnglishWords.contains(collapsed)) {
      return token;
    }
    if (_containsBadWord(collapsed)) {
      final starCount = token.runes.length.clamp(3, 12);
      return '*' * starCount;
    }
    return token;
  });

  return result;
}

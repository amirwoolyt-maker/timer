const BAD_WORDS = [
  'کیر', 'کون', 'کونی', 'کسکش', 'کصکش', 'کص', 'جنده', 'قحبه',
  'مادرجنده', 'مادرقحبه', 'پدرسگ', 'حرومزاده', 'حرامزاده', 'بیناموس',
  'بیشرف', 'بیشعور', 'دیوث', 'گایید', 'میگام', 'بگا', 'شاش', 'ریدن',
  'گوز', 'آشغال', 'اشغال', 'عوضی', 'لاشی', 'پفیوز', 'جقی', 'جق',
  'سکس', 'پورن', 'انتر', 'عنتر',
  'fuck', 'shit', 'bitch', 'bastard', 'asshole', 'dick', 'pussy',
  'whore', 'slut', 'cunt', 'nigger', 'nigga', 'faggot', 'porn',
  'koni', 'koon', 'koskesh', 'kir', 'jende', 'haroomzade', 'dayoos',
] as const;

const SAFE_WORDS = new Set([
  'کنکور', 'کلاس', 'کوشش', 'کوه', 'کودک', 'کسری', 'کسب', 'کسی',
  'کامپیوتر', 'شکر', 'شیر', 'سیر', 'دکتر', 'مهندس', 'پزشکی',
  'class', 'classic', 'pass', 'grass', 'glass', 'mass', 'analytics',
  'skirt', 'kirk', 'shakir', 'zakir', 'bashir',
]);

const CHAR_MAP: Record<string, string> = {
  'ي': 'ی', 'ى': 'ی', 'ئ': 'ی', 'ك': 'ک', 'ڪ': 'ک',
  'آ': 'ا', 'أ': 'ا', 'إ': 'ا', 'ة': 'ه', 'ؤ': 'و',
  '0': 'o', '1': 'i', '3': 'e', '4': 'a', '@': 'a',
  '5': 's', '$': 's', '7': 't',
};

const STRIP_CODEPOINTS = new Set([
  0x200b, 0x200c, 0x200d, 0x200e, 0x200f, 0xfeff, 0x0640, 0x00ad,
]);

const LETTER_RE = /^\p{L}$/u;

export function foldText(raw: string): string {
  const normalized = raw.normalize('NFKC').toLowerCase();
  const out: string[] = [];
  for (const rawCh of normalized) {
    const cp = rawCh.codePointAt(0)!;
    if (STRIP_CODEPOINTS.has(cp)) continue;
    if ((cp >= 0x064b && cp <= 0x065f) || cp === 0x0670) continue;
    const ch = CHAR_MAP[rawCh] ?? rawCh;
    if (LETTER_RE.test(ch)) {
      if (out.length === 0 || out[out.length - 1] !== ch) {
        out.push(ch);
      }
    }
  }
  return out.join('');
}

const FOLDED_BAD_WORDS = BAD_WORDS.map((w) => foldText(w));
const FOLDED_SAFE_WORDS = new Set(Array.from(SAFE_WORDS, (w) => foldText(w)));

export function maskProfanity(text: string): string {
  if (!text || !text.trim()) return text;
  const tokens = text.trim().split(/\s+/);
  const masked: string[] = [];

  for (const tok of tokens) {
    const folded = foldText(tok);
    if (FOLDED_SAFE_WORDS.has(folded) || SAFE_WORDS.has(folded)) {
      masked.push(tok);
      continue;
    }
    if (FOLDED_BAD_WORDS.some((b) => folded.includes(b))) {
      masked.push('*'.repeat(Math.max(3, Math.min(12, tok.length))));
    } else {
      masked.push(tok);
    }
  }

  const joinedCandidate = foldText(tokens.join(''));
  if (
    tokens.length > 1 &&
    tokens.every((t) => foldText(t).length <= 2) &&
    !FOLDED_SAFE_WORDS.has(joinedCandidate) &&
    FOLDED_BAD_WORDS.some((b) => joinedCandidate.includes(b))
  ) {
    return '*'.repeat(Math.max(3, Math.min(8, joinedCandidate.length)));
  }

  return masked.join(' ');
}

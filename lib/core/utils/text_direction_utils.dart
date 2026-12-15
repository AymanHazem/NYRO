import 'dart:ui' show TextDirection;

/// Resolves natural text direction using Unicode first-strong heuristics
/// (UAX #9) so Arabic, Hebrew, Persian, and Urdu titles/inputs render RTL
/// cleanly even when the host app locale is LTR, and vice versa.
TextDirection resolveTextDirection(
  String text, {
  TextDirection fallback = TextDirection.ltr,
}) {
  for (final rune in text.runes) {
    if (_isStrongRtlRune(rune)) return TextDirection.rtl;
    if (_isStrongLtrRune(rune)) return TextDirection.ltr;
  }
  return fallback;
}

/// Wraps [text] in Unicode First Strong Isolate (FSI ... PDI) markers so
/// mixed-direction metadata joined with separators (e.g. "Artist · Album")
/// never scrambles punctuation or word order.
String isolateBidi(String text) => '\u2068$text\u2069';

bool _isStrongRtlRune(int r) {
  return (r >= 0x0590 && r <= 0x05FF) || // Hebrew
      (r >= 0x0600 && r <= 0x06FF) || // Arabic
      (r >= 0x0700 && r <= 0x074F) || // Syriac
      (r >= 0x0750 && r <= 0x077F) || // Arabic Supplement
      (r >= 0x0780 && r <= 0x07BF) || // Thaana
      (r >= 0x07C0 && r <= 0x07FF) || // NKo
      (r >= 0x08A0 && r <= 0x08FF) || // Arabic Extended-A/B
      (r >= 0xFB50 && r <= 0xFDFF) || // Arabic Presentation Forms-A
      (r >= 0xFE70 && r <= 0xFEFF); // Arabic Presentation Forms-B
}

bool _isStrongLtrRune(int r) {
  return (r >= 0x0041 && r <= 0x005A) || // ASCII A-Z
      (r >= 0x0061 && r <= 0x007A) || // ASCII a-z
      (r >= 0x00C0 && r <= 0x00D6) || // Latin-1 Supplement
      (r >= 0x00D8 && r <= 0x00F6) ||
      (r >= 0x00F8 && r <= 0x024F) || // Latin Extended-A/B
      (r >= 0x0370 && r <= 0x03FF) || // Greek
      (r >= 0x0400 && r <= 0x04FF) || // Cyrillic
      (r >= 0x3040 && r <= 0x9FFF) || // Hiragana, Katakana, CJK
      (r >= 0xAC00 && r <= 0xD7AF); // Hangul
}

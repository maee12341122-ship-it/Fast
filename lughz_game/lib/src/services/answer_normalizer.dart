/// Normalizes common Arabic spelling variations before comparing answers.
class AnswerNormalizer {
  static String normalize(String input) {
    var value = input.trim();
    // Arabic diacritics and tatweel. Keep this as a raw regex so Unicode
    // ranges are interpreted by Dart's RegExp rather than as literal slashes.
    value = value.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    value = value.replaceAll('ـ', '');
    value = value.replaceAll(RegExp('[أإآٱ]'), 'ا');
    value = value.replaceAll('ى', 'ي');
    value = value.replaceAll(RegExp(r'\s+'), ' ');
    return value;
  }

  static bool equals(String first, String second) =>
      normalize(first) == normalize(second);
}

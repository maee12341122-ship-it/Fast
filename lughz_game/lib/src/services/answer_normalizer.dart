class AnswerNormalizer {
  static String normalize(String input) {
    var value = input.trim();
    value = value.replaceAll(RegExp(r'[\\u064B-\\u065F\\u0670]'), '');
    value = value.replaceAll('\\u0640', '');
    value = value.replaceAll(RegExp('[أإآٱ]'), 'ا');
    value = value.replaceAll('ى', 'ي');
    value = value.replaceAll(RegExp(r'\\s+'), ' ');
    return value;
  }

  static bool equals(String first, String second) =>
      normalize(first) == normalize(second);
}

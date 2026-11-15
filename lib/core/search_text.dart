/// Search-only normalization. Original user and medical content is preserved.
String normalizeSearch(String value) {
  var text = value.toLowerCase();
  const variants = {
    'a': 'àáâäãå',
    'c': 'ç',
    'e': 'éèêë',
    'i': 'íìîï',
    'n': 'ñ',
    'o': 'óòôöõ',
    'u': 'úùûü',
    'y': 'ýÿ',
    'ا': 'أإآٱ',
    'ي': 'ى',
  };
  for (final entry in variants.entries) {
    for (final letter in entry.value.split('')) {
      text = text.replaceAll(letter, entry.key);
    }
  }
  return text
      .replaceAll('œ', 'oe')
      .replaceAll('æ', 'ae')
      .replaceAll(
        RegExp(
          r'[\u0300-\u036f\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06ed\u0640]',
        ),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

bool matchesSearch(String text, String query) {
  final normalized = normalizeSearch(query);
  if (normalized.isEmpty) return true;
  final source = normalizeSearch(text);
  return normalized.split(' ').every(source.contains);
}

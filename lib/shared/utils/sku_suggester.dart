/// Sugestão de SKU a partir do nome e da unidade do produto.
abstract final class SkuSuggester {
  static const _letters = 3;
  static const _maxWords = 3;

  static const _accents = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c', 'ñ': 'n',
  };

  static const _stopWords = {
    'de', 'da', 'do', 'das', 'dos', 'e', 'com', 'sem', 'em', 'para', 'p', //
    'a', 'o', 'as', 'os', 'na', 'no', 'por',
  };

  // Peso/volume/embalagem: "1kg", "500 g", "1,5 l", "cx 20", "pct c/ 10".
  static final _sizeAfter = RegExp(
    r'\b(\d+(?:[.,]\d+)?)\s*(kg|g|mg|ml|l|un|und|cx|pct|fd|dz|sc|pc)\b',
  );
  static final _packBefore = RegExp(
    r'\b(cx|pct|fd|sc|dz)\s*(?:c/?\s*)?(\d+)\b',
  );

  /// `"Filé de Peito Frango Jaguá 1kg"` → `FIL-PEI-FRA-1KG`. Sem token de
  /// tamanho no nome, usa a [unit]. Nome sem letras → `''`.
  static String suggest(String name, String unit) {
    var text = _normalize(name);
    String? size;
    final after = _sizeAfter.firstMatch(text);
    final before = _packBefore.firstMatch(text);
    if (after != null) {
      // Separador decimal vira P: "1,5kg" → 1P5KG.
      size = '${after[1]!.replaceAll(RegExp('[.,]'), 'p')}${after[2]}';
      text = text.replaceRange(after.start, after.end, ' ');
    } else if (before != null) {
      size = '${before[1]}${before[2]}';
      text = text.replaceRange(before.start, before.end, ' ');
    }

    final words = text
        .split(RegExp('[^a-z0-9]+'))
        .where((w) => w.isNotEmpty && !_stopWords.contains(w))
        .where((w) => RegExp('[a-z]').hasMatch(w))
        .take(_maxWords)
        .map((w) => w.length > _letters ? w.substring(0, _letters) : w);
    if (words.isEmpty) return '';

    final tail = size ?? _normalize(unit).replaceAll(RegExp('[^a-z0-9]'), '');
    return [...words, if (tail.isNotEmpty) tail].join('-').toUpperCase();
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .split('')
      .map((char) => _accents[char] ?? char)
      .join();
}

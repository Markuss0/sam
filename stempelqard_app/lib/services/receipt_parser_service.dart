import '../models/receipt.dart';

class ReceiptParserService {
  static const sampleReceiptText = '''
Kaffeeplatz
1x Cappuccino 3,90
2x Croissant 6,20
1x Espresso 2,80
Total 12,90
''';

  Future<Receipt> parseText(String rawText) async {
    await Future<void>.delayed(const Duration(milliseconds: 260));
    final text = rawText.trim().isEmpty ? sampleReceiptText : rawText;
    final items = _parseItems(text);
    final scannedAt = DateTime.now();

    return Receipt(
      id: 'receipt-${DateTime.now().millisecondsSinceEpoch}',
      rawText: text,
      items: items.isEmpty ? _fallbackItems() : items,
      scannedAt: scannedAt,
      billNumber: _parseBillNumber(text),
      issuedAt: _parseIssuedAt(text, fallbackYear: scannedAt.year),
      total: _parseTotal(text),
    );
  }

  List<ReceiptItem> _parseItems(String rawText) {
    final result = <ReceiptItem>[];
    final pricePattern = RegExp(r'([0-9]+[,.][0-9]{2})');
    final skipWords = RegExp(
      r'(total|summe|mwst|ust|steuer|datum|bon|rechnung|karte|bar|cash)',
      caseSensitive: false,
    );

    for (final originalLine in rawText.split(RegExp(r'\r?\n'))) {
      final line = originalLine.trim();
      if (line.length < 4 || skipWords.hasMatch(line)) {
        continue;
      }

      final priceMatches = pricePattern.allMatches(line).toList();
      if (priceMatches.isEmpty) {
        continue;
      }

      final lastPrice = priceMatches.last.group(1)!;
      final totalPrice = _parsePrice(lastPrice);
      final beforePrice = line.substring(0, priceMatches.last.start).trim();
      final quantityMatch = RegExp(
        r'^([0-9]+)\s*x?',
        caseSensitive: false,
      ).firstMatch(beforePrice);
      final quantity = int.tryParse(quantityMatch?.group(1) ?? '') ?? 1;
      var name =
          beforePrice
              .replaceFirst(
                RegExp(r'^[0-9]+\s*x?\s*', caseSensitive: false),
                '',
              )
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();

      if (name.length < 2 || RegExp(r'^[0-9.,]+$').hasMatch(name)) {
        continue;
      }

      name = _titleCase(name);
      result.add(
        ReceiptItem(
          name: name,
          quantity: quantity,
          unitPrice: totalPrice / quantity,
          totalPrice: totalPrice,
        ),
      );
    }

    return result;
  }

  double? _parseTotal(String rawText) {
    final totalPattern = RegExp(
      r'(total|summe|betrag)[^0-9]*([0-9]+[,.][0-9]{2})',
      caseSensitive: false,
    );
    final match = totalPattern.firstMatch(rawText);
    if (match == null) {
      return null;
    }
    return _parsePrice(match.group(2)!);
  }

  String? _parseBillNumber(String rawText) {
    final pattern = RegExp(
      r'\b(?:bon|beleg|rechnung|rechnungsnr|rechnungsnummer|receipt|bill)\s*(?:nr\.?|nummer|no\.?)?\s*[:#.-]?\s*([a-z0-9][a-z0-9/-]{1,})',
      caseSensitive: false,
    );
    for (final line in rawText.split(RegExp(r'\r?\n'))) {
      final match = pattern.firstMatch(line);
      final value = match?.group(1)?.trim();
      if (value != null && value.length >= 2) {
        return value;
      }
    }
    return null;
  }

  DateTime? _parseIssuedAt(String rawText, {required int fallbackYear}) {
    final datePattern = RegExp(
      r'\b([0-3]?\d)[./-]([01]?\d)(?:[./-]((?:20)?\d{2}))?(?:\s+([0-2]?\d):([0-5]\d))?',
    );
    final match = datePattern.firstMatch(rawText);
    if (match != null) {
      final day = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      var year = int.tryParse(match.group(3) ?? '$fallbackYear');
      final hour = int.tryParse(match.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(match.group(5) ?? '0') ?? 0;
      if (year != null && year < 100) {
        year += 2000;
      }
      return _safeDate(year, month, day, hour, minute);
    }

    final isoPattern = RegExp(
      r'\b(20\d{2})[-/]([01]?\d)[-/]([0-3]?\d)(?:\s+([0-2]?\d):([0-5]\d))?',
    );
    final isoMatch = isoPattern.firstMatch(rawText);
    if (isoMatch == null) {
      return null;
    }
    return _safeDate(
      int.tryParse(isoMatch.group(1)!),
      int.tryParse(isoMatch.group(2)!),
      int.tryParse(isoMatch.group(3)!),
      int.tryParse(isoMatch.group(4) ?? '0') ?? 0,
      int.tryParse(isoMatch.group(5) ?? '0') ?? 0,
    );
  }

  DateTime? _safeDate(int? year, int? month, int? day, int hour, int minute) {
    if (year == null || month == null || day == null) {
      return null;
    }
    try {
      final date = DateTime(year, month, day, hour, minute);
      if (date.year != year || date.month != month || date.day != day) {
        return null;
      }
      return date;
    } catch (_) {
      return null;
    }
  }

  double _parsePrice(String value) {
    return double.tryParse(value.replaceAll(',', '.')) ?? 0;
  }

  String _titleCase(String value) {
    return value
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) {
          if (part.length == 1) {
            return part.toUpperCase();
          }
          return part[0].toUpperCase() + part.substring(1).toLowerCase();
        })
        .join(' ');
  }

  List<ReceiptItem> _fallbackItems() {
    return const [
      ReceiptItem(
        name: 'Cappuccino',
        quantity: 1,
        unitPrice: 3.90,
        totalPrice: 3.90,
      ),
      ReceiptItem(
        name: 'Croissant',
        quantity: 2,
        unitPrice: 3.10,
        totalPrice: 6.20,
      ),
    ];
  }
}

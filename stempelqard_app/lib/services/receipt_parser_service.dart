import '../models/receipt.dart';

class ReceiptParserService {
  Future<Receipt> parseText(String rawText) async {
    await Future<void>.delayed(const Duration(milliseconds: 260));
    final text = rawText.trim();
    final lines = _receiptLines(text);
    final scannedAt = DateTime.now();
    final items = _parseItems(lines);

    return Receipt(
      id: 'receipt-${DateTime.now().millisecondsSinceEpoch}',
      rawText: text,
      merchantName: _parseMerchantName(lines),
      billNumber: _parseBillNumber(lines),
      issuedAt: _parseIssuedAt(lines, fallbackYear: scannedAt.year),
      total: _parseTotal(lines) ?? _sumItems(items),
      items: items,
      scannedAt: scannedAt,
    );
  }

  List<String> _receiptLines(String rawText) {
    return rawText
        .split(RegExp(r'\r?\n'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.length >= 2)
        .toList(growable: false);
  }

  String? _parseMerchantName(List<String> lines) {
    for (final line in lines.take(8)) {
      final cleaned = _cleanMerchantLine(line);
      if (cleaned.length < 2) {
        continue;
      }
      if (_isMetadataLine(cleaned) ||
          _hasTotalKeyword(cleaned) ||
          _pricePattern.hasMatch(cleaned) ||
          _hasDate(cleaned) ||
          _looksLikeBillNumberLine(cleaned) ||
          RegExp(r'^[0-9\s.,:/#-]+$').hasMatch(cleaned)) {
        continue;
      }
      return _titleCase(cleaned);
    }
    return null;
  }

  String? _parseBillNumber(List<String> lines) {
    final patterns = [
      RegExp(
        r'\b(?:bon|beleg|rechnung|rechnungsnr|rechnungsnummer|receipt|bill)\s*[-.:#]?\s*(?:nr\.?|nummer|no\.?)?\s*[:#.-]?\s*([a-z0-9][a-z0-9/-]{1,})',
        caseSensitive: false,
      ),
      RegExp(
        r'\b(?:bon|beleg|rechnung|receipt|bill)\s+(?:nr\.?|nummer|no\.?)\s*[:#.-]?\s*([a-z0-9][a-z0-9/-]{1,})',
        caseSensitive: false,
      ),
      RegExp(
        r'\b(?:nr\.?|nummer|no\.?)\s*[:#.-]\s*([a-z0-9][a-z0-9/-]{2,})',
        caseSensitive: false,
      ),
      RegExp(
        r'\b(?:transaktion|terminal|trace|ref|referenz)\s*(?:nr\.?|nummer|no\.?)?\s*[:#.-]?\s*([a-z0-9][a-z0-9/-]{2,})',
        caseSensitive: false,
      ),
    ];

    for (final line in lines) {
      for (final pattern in patterns) {
        final match = pattern.firstMatch(line);
        final value = match?.group(1)?.trim();
        if (value != null &&
            value.length >= 2 &&
            !_pricePattern.hasMatch(value)) {
          return value;
        }
      }
    }
    return null;
  }

  DateTime? _parseIssuedAt(List<String> lines, {required int fallbackYear}) {
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final dateMatch = _datePattern.firstMatch(line);
      if (dateMatch != null) {
        final nearby = [
          if (i > 0) lines[i - 1],
          line,
          if (i + 1 < lines.length) lines[i + 1],
        ].join(' ');
        return _dateFromMatch(
          day: dateMatch.group(1)!,
          month: dateMatch.group(2)!,
          year: dateMatch.group(3),
          fallbackYear: fallbackYear,
          timeSource: nearby,
        );
      }

      final isoMatch = _isoDatePattern.firstMatch(line);
      if (isoMatch != null) {
        final time = _timeFrom(line);
        return _safeDate(
          int.tryParse(isoMatch.group(1)!),
          int.tryParse(isoMatch.group(2)!),
          int.tryParse(isoMatch.group(3)!),
          time.hour,
          time.minute,
        );
      }
    }

    return null;
  }

  double? _parseTotal(List<String> lines) {
    final totalCandidates = <double>[];
    for (final line in lines) {
      if (!_hasTotalKeyword(line)) {
        continue;
      }
      final matches = _pricePattern.allMatches(line).toList();
      if (matches.isNotEmpty) {
        totalCandidates.add(_parsePrice(matches.last.group(1)!));
      }
    }

    if (totalCandidates.isNotEmpty) {
      return _roundMoney(totalCandidates.last);
    }

    return null;
  }

  List<ReceiptItem> _parseItems(List<String> lines) {
    final result = <ReceiptItem>[];
    final seen = <String>{};

    for (final line in lines) {
      if (_shouldSkipItemLine(line)) {
        continue;
      }

      final priceMatches = _pricePattern.allMatches(line).toList();
      if (priceMatches.isEmpty) {
        continue;
      }

      final parsed = _parseItemLine(line, priceMatches);
      if (parsed == null) {
        continue;
      }

      final key =
          '${_normalize(parsed.name)}|${parsed.quantity}|'
          '${parsed.totalPrice.toStringAsFixed(2)}';
      if (seen.add(key)) {
        result.add(parsed);
      }
    }

    return result;
  }

  ReceiptItem? _parseItemLine(String line, List<RegExpMatch> priceMatches) {
    final totalPrice = _parsePrice(priceMatches.last.group(1)!);
    if (totalPrice <= 0) {
      return null;
    }

    var beforeLastPrice = line.substring(0, priceMatches.last.start).trim();
    beforeLastPrice =
        beforeLastPrice
            .replaceAll(_pricePattern, ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

    final quantityResult = _extractQuantity(beforeLastPrice);
    final quantity = quantityResult.quantity;
    final name = _cleanItemName(quantityResult.name);
    if (name == null) {
      return null;
    }

    final unitPrice = _unitPriceFor(
      totalPrice: totalPrice,
      quantity: quantity,
      priceMatches: priceMatches,
    );

    return ReceiptItem(
      name: _titleCase(name),
      quantity: quantity,
      unitPrice: _roundMoney(unitPrice),
      totalPrice: _roundMoney(totalPrice),
    );
  }

  double _unitPriceFor({
    required double totalPrice,
    required int quantity,
    required List<RegExpMatch> priceMatches,
  }) {
    if (priceMatches.length >= 2) {
      final candidate = _parsePrice(
        priceMatches[priceMatches.length - 2].group(1)!,
      );
      final expectedTotal = candidate * quantity;
      if ((expectedTotal - totalPrice).abs() <= 0.06) {
        return candidate;
      }
    }
    return totalPrice / quantity;
  }

  _QuantityResult _extractQuantity(String value) {
    var text = value.trim();
    var quantity = 1;

    final prefix = RegExp(
      r'^([0-9]{1,3})(?:[,.]0+)?\s*(?:x|stk\.?|stueck)?\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (prefix != null) {
      quantity = int.tryParse(prefix.group(1)!) ?? 1;
      text = prefix.group(2)!.trim();
      return _QuantityResult(quantity.clamp(1, 999), text);
    }

    final compactPrefix = RegExp(
      r'^([0-9]{1,3})x\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (compactPrefix != null) {
      quantity = int.tryParse(compactPrefix.group(1)!) ?? 1;
      text = compactPrefix.group(2)!.trim();
      return _QuantityResult(quantity.clamp(1, 999), text);
    }

    final suffix = RegExp(
      r'^(.+?)\s+([0-9]{1,3})(?:[,.]0+)?\s*(?:x|stk\.?|stueck)?$',
      caseSensitive: false,
    ).firstMatch(text);
    if (suffix != null && !_looksLikeProductNumber(suffix.group(2)!)) {
      quantity = int.tryParse(suffix.group(2)!) ?? 1;
      text = suffix.group(1)!.trim();
    }

    return _QuantityResult(quantity.clamp(1, 999), text);
  }

  DateTime? _dateFromMatch({
    required String day,
    required String month,
    required String? year,
    required int fallbackYear,
    required String timeSource,
  }) {
    var parsedYear = int.tryParse(year ?? '$fallbackYear');
    if (parsedYear != null && parsedYear < 100) {
      parsedYear += 2000;
    }
    final time = _timeFrom(timeSource);
    return _safeDate(
      parsedYear,
      int.tryParse(month),
      int.tryParse(day),
      time.hour,
      time.minute,
    );
  }

  _ReceiptTime _timeFrom(String value) {
    final match = RegExp(r'\b([0-2]?\d):([0-5]\d)\b').firstMatch(value);
    if (match == null) {
      return const _ReceiptTime(0, 0);
    }
    return _ReceiptTime(
      int.tryParse(match.group(1)!) ?? 0,
      int.tryParse(match.group(2)!) ?? 0,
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
      if (hour < 0 || hour > 23) {
        return null;
      }
      return date;
    } catch (_) {
      return null;
    }
  }

  bool _shouldSkipItemLine(String line) {
    final normalized = _normalize(line);
    if (normalized.length < 3) {
      return true;
    }
    final hasPrice = _pricePattern.hasMatch(line);
    return _isMetadataLine(line) ||
        _hasTotalKeyword(line) ||
        (_hasDate(line) && !hasPrice) ||
        _looksLikeBillNumberLine(line) ||
        _isPaymentLine(line) ||
        _isDiscountLine(line);
  }

  bool _isMetadataLine(String line) {
    return _metadataPattern.hasMatch(line);
  }

  bool _isPaymentLine(String line) {
    return _paymentPattern.hasMatch(line);
  }

  bool _isDiscountLine(String line) {
    return _discountPattern.hasMatch(line);
  }

  bool _hasDate(String line) {
    return _datePattern.hasMatch(line) || _isoDatePattern.hasMatch(line);
  }

  bool _looksLikeBillNumberLine(String line) {
    return _billLinePattern.hasMatch(line);
  }

  bool _hasTotalKeyword(String line) {
    return _totalPattern.hasMatch(line);
  }

  String? _cleanItemName(String value) {
    final cleaned =
        value
            .replaceAll(
              RegExp(r'\b(?:eur|euro|mwst|ust|inkl)\b', caseSensitive: false),
              ' ',
            )
            .replaceAll(RegExp(r'\s+[A-D]\s*$', caseSensitive: false), ' ')
            .replaceAll(RegExp(r'[*#;:]+'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

    if (cleaned.length < 2 ||
        RegExp(r'^[0-9.,/\-\s]+$').hasMatch(cleaned) ||
        _isMetadataLine(cleaned) ||
        _hasTotalKeyword(cleaned)) {
      return null;
    }
    return cleaned;
  }

  String _cleanMerchantLine(String value) {
    return value
        .replaceAll(RegExp(r'[*#;:]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _looksLikeProductNumber(String value) {
    return value.length > 2;
  }

  double _parsePrice(String value) {
    var normalized = value.trim();
    final lastComma = normalized.lastIndexOf(',');
    final lastDot = normalized.lastIndexOf('.');

    if (lastComma >= 0 && lastDot >= 0) {
      final decimalIndex = lastComma > lastDot ? lastComma : lastDot;
      final whole = normalized
          .substring(0, decimalIndex)
          .replaceAll(RegExp(r'[,.]'), '');
      final cents = normalized.substring(decimalIndex + 1);
      normalized = '$whole.$cents';
    } else if (lastComma >= 0) {
      normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
    } else {
      normalized = normalized.replaceAll(',', '');
    }

    return double.tryParse(normalized) ?? 0;
  }

  double? _sumItems(List<ReceiptItem> items) {
    if (items.isEmpty) {
      return null;
    }
    final sum = items.fold<double>(0, (total, item) => total + item.totalPrice);
    return _roundMoney(sum);
  }

  double _roundMoney(double value) {
    return (value * 100).roundToDouble() / 100;
  }

  String _titleCase(String value) {
    return value
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) {
          if (part.length == 1) {
            return part.toUpperCase();
          }
          if (part == part.toUpperCase() && part.length <= 4) {
            return part;
          }
          return part[0].toUpperCase() + part.substring(1).toLowerCase();
        })
        .join(' ');
  }

  String _normalize(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  static final _pricePattern = RegExp(
    r'([0-9]{1,4}(?:[.,][0-9]{3})*[,.][0-9]{2})',
  );
  static final _datePattern = RegExp(
    r'\b([0-2]?\d|3[01])[./-](0?[1-9]|1[0-2])(?:[./-]((?:20)?\d{2}))?\b',
  );
  static final _isoDatePattern = RegExp(
    r'\b(20\d{2})[-/](0?[1-9]|1[0-2])[-/]([0-2]?\d|3[01])\b',
  );
  static final _totalPattern = RegExp(
    r'\b(total|summe|gesamt|gesamtbetrag|betrag|endbetrag|zu zahlen|zahlbetrag|zahlung|kartenbetrag)\b',
    caseSensitive: false,
  );
  static final _billLinePattern = RegExp(
    r'\b(bon|beleg|rechnung|rechnungsnr|rechnungsnummer|receipt|bill|terminal|trace|ref|referenz|transaktion)\b',
    caseSensitive: false,
  );
  static final _paymentPattern = RegExp(
    r'\b(bar|cash|karte|visa|mastercard|maestro|bankomat|gegeben|retour|wechselgeld)\b',
    caseSensitive: false,
  );
  static final _discountPattern = RegExp(
    r'\b(aktion|rabatt|coupon|gutschein|discount|abzug)\b',
    caseSensitive: false,
  );
  static final _metadataPattern = RegExp(
    r'\b(mwst|ust|steuer|datum|uhrzeit|adresse|tel|telefon|uid|www|http|danke|kasse|bedienung|filiale|pos)\b',
    caseSensitive: false,
  );
}

class _QuantityResult {
  const _QuantityResult(this.quantity, this.name);

  final int quantity;
  final String name;
}

class _ReceiptTime {
  const _ReceiptTime(this.hour, this.minute);

  final int hour;
  final int minute;
}

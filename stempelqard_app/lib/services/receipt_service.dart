import '../models/receipt.dart';
import '../models/stamp_card.dart';
import 'api_client.dart';
import 'stamp_card_backend_mapper.dart';

class ReceiptService {
  ReceiptService({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<StampApplyResult> submitReceipt({
    required List<StampCard> currentCards,
    required Receipt receipt,
  }) async {
    final merchantSlug =
        receipt.merchantSlug ?? _merchantSlugFromReceipt(receipt);
    final response = await _apiClient.post(
      '/receipts',
      body: {
        if (receipt.merchantId != null) 'merchantId': receipt.merchantId,
        if (receipt.merchantId == null && merchantSlug != null)
          'merchantSlug': merchantSlug,
        if (receipt.merchantSelectedManually) 'merchantSelectedManually': true,
        if (receipt.qrCode != null) 'qrPayload': receipt.qrCode!.payload,
        if (receipt.qrCode?.format != null) 'qrFormat': receipt.qrCode!.format,
        if (receipt.billNumber != null) 'billNumber': receipt.billNumber,
        'rawText': receipt.rawText,
        if (receipt.total != null) 'total': receipt.total,
        if (receipt.issuedAt != null)
          'scannedAt': receipt.issuedAt!.toUtc().toIso8601String(),
        'items':
            receipt.items
                .map(
                  (item) => {
                    'name': item.name,
                    'quantity': item.quantity,
                    'unitPrice': item.unitPrice,
                    'totalPrice': item.totalPrice,
                    if (item.userEdited) 'userEdited': true,
                  },
                )
                .toList(),
      },
    );

    var cards = [...currentCards];
    final results = <StampResult>[];
    if (response['duplicate'] == true) {
      return StampApplyResult(
        cards: cards,
        results: const [
          StampResult(
            card: null,
            addedStamps: 0,
            message: 'Rechnung wurde bereits erfasst',
          ),
        ],
      );
    }

    final stampResults = response['stampResults'] as List<dynamic>? ?? const [];
    for (final item in stampResults) {
      final data = item as Map<String, dynamic>;
      final updated = stampCardFromBackend(
        data['stampCard'] as Map<String, dynamic>,
      );
      final quantity = data['quantity'] as int? ?? 1;
      final merged = mergeStampCardUpdate(
        currentCards: cards,
        updated: updated,
        addedStamps: quantity,
        message: '${updated.productName}: $quantity Stempel',
      );
      cards = merged.cards;
      results.addAll(merged.results);
    }

    if (results.isEmpty) {
      final qrVerification =
          response['qrVerification'] as Map<String, dynamic>?;
      final qrMismatch = qrVerification?['status'] == 'mismatch';
      final dateValidation =
          response['receiptDateValidation'] as Map<String, dynamic>?;
      final receiptStampingDisabled =
          response['receiptStampingDisabled'] == true;
      return StampApplyResult(
        cards: cards,
        results: [
          StampResult(
            card: null,
            addedStamps: 0,
            message: _noStampMessage(
              qrMismatch: qrMismatch,
              dateValidation: dateValidation,
              receiptStampingDisabled: receiptStampingDisabled,
            ),
          ),
        ],
      );
    }

    return StampApplyResult(cards: cards, results: results);
  }

  String? _merchantSlugFromReceipt(Receipt receipt) {
    final text =
        '${receipt.merchantName ?? ''}\n${receipt.rawText}'.toLowerCase();
    const hints = {
      'kaffeeplatz': ['kaffeeplatz'],
      'marktbar': ['marktbar'],
      'baecker27': ['baecker 27', 'baecker27', 'b\u00e4cker 27'],
      'mur-kaffee': ['mur kaffee', 'mur-kaffee'],
      'schlossberg-bistro': ['schlossberg bistro', 'schlossberg-bistro'],
      'billa-theodor-koerner': [
        'billa',
        'theodor-koerner',
        'theodor-k\u00f6rner',
        'theodor koerner',
        'theodor k\u00f6rner',
      ],
      'thermen-baeckerei': ['thermen baeckerei', 'thermen-baeckerei'],
      'loipersdorf-snack': ['loipersdorf snack', 'loipersdorf-snack'],
    };

    for (final entry in hints.entries) {
      if (entry.value.any(text.contains)) {
        return entry.key;
      }
    }
    return null;
  }

  String _noStampMessage({
    required bool qrMismatch,
    required Map<String, dynamic>? dateValidation,
    required bool receiptStampingDisabled,
  }) {
    if (receiptStampingDisabled) {
      return 'Diese Stempelkarte akzeptiert keine Rechnungs-Stempel';
    }
    final dateStatus = dateValidation?['status'] as String?;
    if (dateStatus == 'missing') {
      return 'Kein Rechnungsdatum erkannt, keine Stempel vergeben';
    }
    if (dateStatus == 'too_old') {
      return 'Rechnung ist aelter als 24 Stunden, keine Stempel vergeben';
    }
    if (dateStatus == 'future') {
      return 'Rechnungsdatum liegt in der Zukunft, keine Stempel vergeben';
    }
    if (dateStatus == 'mismatch') {
      return 'QR-Datum passt nicht zur OCR, keine Stempel vergeben';
    }
    if (qrMismatch) {
      return 'QR-Code passt nicht zur OCR, keine Stempel vergeben';
    }
    return 'Rechnung gespeichert, keine passenden Karten gefunden';
  }
}

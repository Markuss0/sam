import 'package:flutter/material.dart';

import '../models/nfc_tag_scan.dart';
import '../models/receipt.dart';
import '../models/stamp_card.dart';
import '../theme/app_theme.dart';
import 'api_client.dart';

class StampCardService {
  StampCardService({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<List<StampCard>> fetchStampCards() async {
    final response = await _apiClient.get('/stamp-cards');
    final cards = response['stampCards'] as List<dynamic>;
    return cards
        .map((item) => _cardFromBackend(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<StampApplyResult> applyNfcStamp({
    required List<StampCard> currentCards,
    required NfcTagScan scan,
  }) async {
    final response = await _apiClient.post(
      '/nfc/scan',
      body: {'payload': scan.payload},
    );
    final updated = _cardFromBackend(
      response['stampCard'] as Map<String, dynamic>,
    );
    return _mergeSingleCard(
      currentCards: currentCards,
      updated: updated,
      addedStamps: 1,
      message:
          updated.isComplete
              ? '${updated.productName}: Karte voll'
              : '${updated.productName}: 1 neuer Stempel',
    );
  }

  Future<StampApplyResult> applyReceipt({
    required List<StampCard> currentCards,
    required Receipt receipt,
  }) async {
    final merchantSlug = _merchantSlugFromReceipt(receipt);
    final response = await _apiClient.post(
      '/receipts',
      body: {
        if (merchantSlug != null) 'merchantSlug': merchantSlug,
        if (receipt.billNumber != null) 'billNumber': receipt.billNumber,
        'rawText': receipt.rawText,
        'total': receipt.total,
        'scannedAt':
            (receipt.issuedAt ?? receipt.scannedAt).toUtc().toIso8601String(),
        'items':
            receipt.items
                .map(
                  (item) => {
                    'name': item.name,
                    'quantity': item.quantity,
                    'unitPrice': item.unitPrice,
                    'totalPrice': item.totalPrice,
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
      final updated = _cardFromBackend(
        data['stampCard'] as Map<String, dynamic>,
      );
      final quantity = data['quantity'] as int? ?? 1;
      final merged = _mergeSingleCard(
        currentCards: cards,
        updated: updated,
        addedStamps: quantity,
        message: '${updated.productName}: $quantity Stempel',
      );
      cards = merged.cards;
      results.addAll(merged.results);
    }

    if (results.isEmpty) {
      return StampApplyResult(
        cards: cards,
        results: const [
          StampResult(
            card: null,
            addedStamps: 0,
            message: 'Rechnung gespeichert, keine passenden Karten gefunden',
          ),
        ],
      );
    }

    return StampApplyResult(cards: cards, results: results);
  }

  Future<StampApplyResult> redeemStampCard({
    required List<StampCard> currentCards,
    required StampCard card,
  }) async {
    final response = await _apiClient.post('/stamp-cards/${card.id}/redeem');
    final updated = _cardFromBackend(
      response['stampCard'] as Map<String, dynamic>,
    );
    final cards = [...currentCards];
    final index = cards.indexWhere((item) => item.id == updated.id);
    if (index == -1) {
      cards.insert(0, updated);
    } else {
      cards[index] = updated;
    }
    return StampApplyResult(
      cards: cards,
      results: [
        StampResult(
          card: updated,
          addedStamps: 0,
          message: '${updated.productName}: Karte eingeloest',
        ),
      ],
    );
  }

  StampApplyResult _mergeSingleCard({
    required List<StampCard> currentCards,
    required StampCard updated,
    required int addedStamps,
    required String message,
  }) {
    final cards = [...currentCards];
    final index = cards.indexWhere((card) => card.id == updated.id);
    final wasCreated = index == -1;
    if (wasCreated) {
      cards.insert(0, updated);
    } else {
      cards[index] = updated;
    }
    return StampApplyResult(
      cards: cards,
      results: [
        StampResult(
          card: updated,
          addedStamps: addedStamps,
          message: message,
          wasCreated: wasCreated,
        ),
      ],
    );
  }

  StampCard _cardFromBackend(Map<String, dynamic> json) {
    final merchant = json['merchant'] as Map<String, dynamic>;
    final product = json['product'] as Map<String, dynamic>;
    final productName = product['name'] as String;
    final color = _colorFor(productName);
    return StampCard(
      id: json['id'] as String,
      merchantId: merchant['slug'] as String? ?? merchant['id'] as String,
      merchantName: merchant['name'] as String,
      productName: productName,
      description: 'Automatisch vom Backend verwaltet.',
      status: json['status'] as String? ?? 'active',
      stampCount: json['stampCount'] as int,
      stampGoal: json['stampGoal'] as int,
      backgroundColor: color,
      foregroundColor: Colors.white,
      icon: _iconFor(productName),
    );
  }

  String? _merchantSlugFromReceipt(Receipt receipt) {
    final text = receipt.rawText.toLowerCase();
    if (text.contains('kaffeeplatz')) {
      return 'kaffeeplatz';
    }
    if (text.contains('marktbar')) {
      return 'marktbar';
    }
    if (text.contains('baecker') || text.contains('bäcker')) {
      return 'baecker27';
    }
    return null;
  }

  Color _colorFor(String value) {
    final colors = [appGold, appCoral, appMint, appSky];
    return colors[_normalize(value).hashCode.abs() % colors.length];
  }

  IconData _iconFor(String value) {
    final normalized = _normalize(value);
    if (normalized.contains('kaffee') ||
        normalized.contains('coffee') ||
        normalized.contains('cappuccino') ||
        normalized.contains('espresso')) {
      return Icons.local_cafe_rounded;
    }
    if (normalized.contains('croissant') || normalized.contains('brot')) {
      return Icons.bakery_dining_rounded;
    }
    if (normalized.contains('burger') || normalized.contains('menue')) {
      return Icons.lunch_dining_rounded;
    }
    return Icons.local_activity_rounded;
  }

  String _normalize(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}

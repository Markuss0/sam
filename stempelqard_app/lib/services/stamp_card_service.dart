import 'package:flutter/material.dart';

import '../models/nfc_tag_scan.dart';
import '../models/receipt.dart';
import '../models/stamp_card.dart';
import '../theme/app_theme.dart';

class StampCardService {
  Future<List<StampCard>> fetchStampCards() async {
    await Future<void>.delayed(const Duration(milliseconds: 260));
    return const [
      StampCard(
        id: 'kaffeeplatz-cappuccino',
        merchantId: 'kaffeeplatz',
        merchantName: 'Kaffeeplatz',
        productName: 'Cappuccino',
        description: 'Jeder Cappuccino bringt dich naeher zum Gratiskaffee.',
        stampCount: 6,
        stampGoal: 10,
        backgroundColor: appCoral,
        foregroundColor: Colors.white,
        icon: Icons.local_cafe_rounded,
        isFavorite: true,
      ),
      StampCard(
        id: 'marktbar-lunch',
        merchantId: 'marktbar',
        merchantName: 'Marktbar',
        productName: 'Mittagsmenue',
        description: 'Sammle Stempel fuer dein naechstes Lunch.',
        stampCount: 3,
        stampGoal: 8,
        backgroundColor: appMint,
        foregroundColor: Colors.white,
        icon: Icons.lunch_dining_rounded,
      ),
      StampCard(
        id: 'baecker27-croissant',
        merchantId: 'baecker27',
        merchantName: 'Baecker 27',
        productName: 'Croissant',
        description: 'Fruehstuecksstempel fuer Gebaeck und Kaffee.',
        stampCount: 4,
        stampGoal: 6,
        backgroundColor: appGold,
        foregroundColor: Colors.white,
        icon: Icons.bakery_dining_rounded,
      ),
    ];
  }

  Future<StampApplyResult> applyNfcStamp({
    required List<StampCard> currentCards,
    required NfcTagScan scan,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 320));

    final merchantId = _normalize(scan.merchantId ?? 'kaffeeplatz');
    final product = scan.productName ?? 'Cappuccino';
    final index = _findCardIndex(currentCards, merchantId, product);

    if (index == -1) {
      final created = _newCard(
        merchantId: merchantId,
        merchantName: _merchantName(merchantId),
        productName: _titleCase(product),
        stampCount: 1,
      );
      return StampApplyResult(
        cards: [...currentCards, created],
        results: [
          StampResult(
            card: created,
            addedStamps: 1,
            message: '${created.productName}: 1 neuer Stempel',
            wasCreated: true,
          ),
        ],
      );
    }

    final cards = [...currentCards];
    final oldCard = cards[index];
    final nextCount = (oldCard.stampCount + 1).clamp(0, oldCard.stampGoal);
    final updated = oldCard.copyWith(stampCount: nextCount);
    cards[index] = updated;

    return StampApplyResult(
      cards: cards,
      results: [
        StampResult(
          card: updated,
          addedStamps: 1,
          message:
              updated.isComplete
                  ? '${updated.productName}: Karte voll'
                  : '${updated.productName}: 1 neuer Stempel',
        ),
      ],
    );
  }

  Future<StampApplyResult> applyReceipt({
    required List<StampCard> currentCards,
    required Receipt receipt,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 380));
    var cards = [...currentCards];
    final results = <StampResult>[];

    for (final item in receipt.items) {
      final index = _findCardIndex(cards, null, item.name);
      if (index == -1) {
        final created = _newCard(
          merchantId: 'receipt',
          merchantName: 'Rechnung',
          productName: item.name,
          stampCount: item.quantity,
        );
        cards = [...cards, created];
        results.add(
          StampResult(
            card: created,
            addedStamps: item.quantity,
            message: '${item.name}: ${item.quantity} Stempel',
            wasCreated: true,
          ),
        );
      } else {
        final oldCard = cards[index];
        final nextCount = (oldCard.stampCount + item.quantity).clamp(
          0,
          oldCard.stampGoal,
        );
        final updated = oldCard.copyWith(stampCount: nextCount);
        cards[index] = updated;
        results.add(
          StampResult(
            card: updated,
            addedStamps: item.quantity,
            message: '${item.name}: ${item.quantity} Stempel',
          ),
        );
      }
    }

    return StampApplyResult(cards: cards, results: results);
  }

  int _findCardIndex(
    List<StampCard> cards,
    String? merchantId,
    String productName,
  ) {
    final normalizedProduct = _normalize(productName);
    for (var i = 0; i < cards.length; i++) {
      final card = cards[i];
      final sameMerchant =
          merchantId == null || _normalize(card.merchantId) == merchantId;
      final sameProduct =
          _normalize(card.productName).contains(normalizedProduct) ||
          normalizedProduct.contains(_normalize(card.productName));
      if (sameMerchant && sameProduct) {
        return i;
      }
    }
    return -1;
  }

  StampCard _newCard({
    required String merchantId,
    required String merchantName,
    required String productName,
    required int stampCount,
  }) {
    final color = _colorFor(productName);
    return StampCard(
      id: '$merchantId-${_normalize(productName)}',
      merchantId: merchantId,
      merchantName: merchantName,
      productName: productName,
      description: 'Automatisch aus Scan erstellt.',
      stampCount: stampCount.clamp(0, 10),
      stampGoal: 10,
      backgroundColor: color,
      foregroundColor: Colors.white,
      icon: _iconFor(productName),
    );
  }

  Color _colorFor(String value) {
    final colors = [appSky, appMint, appGold, appCoral];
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
    return Icons.stars_rounded;
  }

  String _merchantName(String merchantId) {
    return switch (merchantId) {
      'kaffeeplatz' => 'Kaffeeplatz',
      'marktbar' => 'Marktbar',
      'baecker27' => 'Baecker 27',
      _ => _titleCase(merchantId),
    };
  }

  String _titleCase(String value) {
    return value
        .split(RegExp(r'[\s_-]+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase())
        .join(' ');
  }

  String _normalize(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}

import 'package:flutter/material.dart';

import '../models/stamp_card.dart';
import '../theme/app_theme.dart';

StampCard stampCardFromBackend(Map<String, dynamic> json) {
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
    stampNfcEnabled: product['stampNfcEnabled'] as bool? ?? true,
    stampReceiptsEnabled: product['stampReceiptsEnabled'] as bool? ?? true,
    backgroundColor: color,
    foregroundColor: Colors.white,
    icon: _iconFor(productName),
  );
}

StampApplyResult mergeStampCardUpdate({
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

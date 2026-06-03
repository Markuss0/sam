import 'package:flutter/material.dart';

class StampCard {
  const StampCard({
    required this.id,
    required this.merchantId,
    required this.merchantName,
    required this.productName,
    required this.description,
    required this.status,
    required this.stampCount,
    required this.stampGoal,
    this.stampNfcEnabled = true,
    this.stampReceiptsEnabled = true,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.icon,
    this.points = 0,
  });

  final String id;
  final String merchantId;
  final String merchantName;
  final String productName;
  final String description;
  final String status;
  final int stampCount;
  final int stampGoal;
  final bool stampNfcEnabled;
  final bool stampReceiptsEnabled;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData icon;
  final int points;

  bool get isComplete => status == 'complete' || stampCount >= stampGoal;
  bool get isRedeemed => status == 'redeemed';
  bool get canRedeem => status == 'complete';

  StampCard copyWith({
    String? id,
    String? merchantId,
    String? merchantName,
    String? productName,
    String? description,
    String? status,
    int? stampCount,
    int? stampGoal,
    bool? stampNfcEnabled,
    bool? stampReceiptsEnabled,
    Color? backgroundColor,
    Color? foregroundColor,
    IconData? icon,
    int? points,
  }) {
    return StampCard(
      id: id ?? this.id,
      merchantId: merchantId ?? this.merchantId,
      merchantName: merchantName ?? this.merchantName,
      productName: productName ?? this.productName,
      description: description ?? this.description,
      status: status ?? this.status,
      stampCount: stampCount ?? this.stampCount,
      stampGoal: stampGoal ?? this.stampGoal,
      stampNfcEnabled: stampNfcEnabled ?? this.stampNfcEnabled,
      stampReceiptsEnabled: stampReceiptsEnabled ?? this.stampReceiptsEnabled,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      foregroundColor: foregroundColor ?? this.foregroundColor,
      icon: icon ?? this.icon,
      points: points ?? this.points,
    );
  }
}

class StampApplyResult {
  const StampApplyResult({required this.cards, required this.results});

  final List<StampCard> cards;
  final List<StampResult> results;
}

class StampResult {
  const StampResult({
    required this.card,
    required this.addedStamps,
    required this.message,
    this.wasCreated = false,
  });

  final StampCard? card;
  final int addedStamps;
  final String message;
  final bool wasCreated;
}

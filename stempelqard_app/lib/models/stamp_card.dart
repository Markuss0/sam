import 'package:flutter/material.dart';

class StampCard {
  const StampCard({
    required this.id,
    required this.merchantId,
    required this.merchantName,
    required this.productName,
    required this.description,
    required this.stampCount,
    required this.stampGoal,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.icon,
    this.isFavorite = false,
    this.points = 0,
  });

  final String id;
  final String merchantId;
  final String merchantName;
  final String productName;
  final String description;
  final int stampCount;
  final int stampGoal;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData icon;
  final bool isFavorite;
  final int points;

  bool get isComplete => stampCount >= stampGoal;

  StampCard copyWith({
    String? id,
    String? merchantId,
    String? merchantName,
    String? productName,
    String? description,
    int? stampCount,
    int? stampGoal,
    Color? backgroundColor,
    Color? foregroundColor,
    IconData? icon,
    bool? isFavorite,
    int? points,
  }) {
    return StampCard(
      id: id ?? this.id,
      merchantId: merchantId ?? this.merchantId,
      merchantName: merchantName ?? this.merchantName,
      productName: productName ?? this.productName,
      description: description ?? this.description,
      stampCount: stampCount ?? this.stampCount,
      stampGoal: stampGoal ?? this.stampGoal,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      foregroundColor: foregroundColor ?? this.foregroundColor,
      icon: icon ?? this.icon,
      isFavorite: isFavorite ?? this.isFavorite,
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

  final StampCard card;
  final int addedStamps;
  final String message;
  final bool wasCreated;
}

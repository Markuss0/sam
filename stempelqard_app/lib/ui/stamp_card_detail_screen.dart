import 'package:flutter/material.dart';

import '../models/stamp_card.dart';
import '../theme/app_theme.dart';

class StampCardDetailScreen extends StatelessWidget {
  const StampCardDetailScreen({
    super.key,
    required this.card,
    required this.onRedeem,
  });

  final StampCard card;
  final Future<void> Function(StampCard card) onRedeem;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: card.backgroundColor,
      appBar: AppBar(
        backgroundColor: card.backgroundColor,
        foregroundColor: card.foregroundColor,
        title: Text(card.merchantName),
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(card.icon, size: 62, color: card.foregroundColor),
              const SizedBox(height: 18),
              Text(
                card.productName,
                style: TextStyle(
                  color: card.foregroundColor,
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                card.description,
                style: TextStyle(
                  color: card.foregroundColor.withValues(alpha: 0.84),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 28),
              Expanded(
                child: GridView.builder(
                  itemCount: card.stampGoal,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemBuilder: (context, index) {
                    final filled = index < card.stampCount;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color:
                            filled
                                ? card.foregroundColor
                                : card.foregroundColor.withValues(alpha: 0.16),
                        border: Border.all(
                          color: card.foregroundColor.withValues(alpha: 0.38),
                        ),
                      ),
                      child:
                          filled
                              ? Icon(card.icon, color: card.backgroundColor)
                              : null,
                    );
                  },
                ),
              ),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed:
                      card.canRedeem
                          ? () async {
                            await onRedeem(card);
                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                          }
                          : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: appInk,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: card.foregroundColor.withValues(
                      alpha: 0.18,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.redeem_rounded),
                  label: Text(card.isRedeemed ? 'Eingeloest' : 'Einloesen'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

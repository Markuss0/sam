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
              const SizedBox(height: 14),
              _MethodPills(card: card),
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

class _MethodPills extends StatelessWidget {
  const _MethodPills({required this.card});

  final StampCard card;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MethodPill(
            icon: Icons.nfc_rounded,
            label: 'NFC',
            enabled: card.stampNfcEnabled,
            card: card,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MethodPill(
            icon: Icons.receipt_long_rounded,
            label: 'Rechnung',
            enabled: card.stampReceiptsEnabled,
            card: card,
          ),
        ),
      ],
    );
  }
}

class _MethodPill extends StatelessWidget {
  const _MethodPill({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.card,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final StampCard card;

  @override
  Widget build(BuildContext context) {
    final color =
        enabled
            ? card.foregroundColor
            : card.foregroundColor.withValues(alpha: 0.5);
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: card.foregroundColor.withValues(alpha: enabled ? 0.18 : 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              enabled ? label : '$label aus',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../models/stamp_card.dart';

class StampCardTile extends StatelessWidget {
  const StampCardTile({super.key, required this.card, required this.onTap});

  final StampCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rowCount = (card.stampGoal / 5).ceil();
    return Material(
      color: card.backgroundColor,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 172 + (rowCount - 1) * 38,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: card.foregroundColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(card.icon, color: card.foregroundColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            card.merchantName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: card.foregroundColor,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            card.productName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: card.foregroundColor.withValues(
                                alpha: 0.82,
                              ),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: card.foregroundColor,
                    ),
                  ],
                ),
                const Spacer(),
                SizedBox(
                  height: rowCount * 34,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: card.stampGoal,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 5,
                          crossAxisSpacing: 9,
                          mainAxisSpacing: 9,
                          childAspectRatio: 1,
                        ),
                    itemBuilder: (context, index) {
                      final filled = index < card.stampCount;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              filled
                                  ? card.foregroundColor
                                  : card.foregroundColor.withValues(
                                    alpha: 0.16,
                                  ),
                          border: Border.all(
                            color: card.foregroundColor.withValues(alpha: 0.42),
                          ),
                        ),
                        child:
                            filled
                                ? Icon(
                                  card.icon,
                                  size: 17,
                                  color: card.backgroundColor,
                                )
                                : null,
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${card.stampCount}/${card.stampGoal}',
                  style: TextStyle(
                    color: card.foregroundColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _methodText(card),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: card.foregroundColor.withValues(alpha: 0.78),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _methodText(StampCard card) {
  if (card.stampNfcEnabled && card.stampReceiptsEnabled) {
    return 'NFC + Rechnung';
  }
  if (card.stampNfcEnabled) {
    return 'Nur NFC';
  }
  if (card.stampReceiptsEnabled) {
    return 'Nur Rechnung';
  }
  return 'Stempel pausiert';
}

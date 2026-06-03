import 'package:flutter/material.dart';

import '../models/merchant.dart';
import '../models/stamp_card.dart';
import '../theme/app_theme.dart';
import 'widgets/merchant_logo.dart';

class MerchantDetailScreen extends StatelessWidget {
  const MerchantDetailScreen({
    super.key,
    required this.merchant,
    required this.stampCards,
  });

  final Merchant merchant;
  final List<StampCard> stampCards;

  @override
  Widget build(BuildContext context) {
    final merchantCards = stampCards
        .where((card) => card.merchantId == merchant.id)
        .toList(growable: false);
    final rewards = _activeRewards(merchant);

    return Scaffold(
      backgroundColor: appPaper,
      appBar: AppBar(title: Text(merchant.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          _MerchantHeader(merchant: merchant),
          const SizedBox(height: 18),
          _SectionTitle(
            icon: Icons.place_rounded,
            title: 'Adresse',
            trailing: merchant.city,
          ),
          const SizedBox(height: 8),
          _InfoBox(
            child: Text(
              _addressText(merchant),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: appInk,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const _SectionTitle(
            icon: Icons.schedule_rounded,
            title: 'Oeffnungszeiten',
          ),
          const SizedBox(height: 8),
          _OpeningHoursBox(hours: merchant.openingHours),
          const SizedBox(height: 18),
          const _SectionTitle(
            icon: Icons.verified_rounded,
            title: 'Stempelarten',
          ),
          const SizedBox(height: 8),
          _StampMethodsBox(merchant: merchant),
          const SizedBox(height: 18),
          const _SectionTitle(
            icon: Icons.grid_view_rounded,
            title: 'Stempelkarten',
          ),
          const SizedBox(height: 8),
          if (merchant.products.isEmpty)
            const _EmptySection(text: 'Keine Stempelkarten verfuegbar')
          else
            ...merchant.products.map(
              (product) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ProductCard(
                  merchant: merchant,
                  product: product,
                  card: _matchingCard(product, merchantCards),
                ),
              ),
            ),
          const SizedBox(height: 8),
          const _SectionTitle(
            icon: Icons.card_giftcard_rounded,
            title: 'Belohnungen',
          ),
          const SizedBox(height: 8),
          if (rewards.isEmpty)
            const _EmptySection(text: 'Keine Belohnungen verfuegbar')
          else
            ...rewards.map(
              (reward) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _RewardCard(reward: reward),
              ),
            ),
        ],
      ),
    );
  }

  StampCard? _matchingCard(
    MerchantProduct product,
    List<StampCard> merchantCards,
  ) {
    for (final card in merchantCards) {
      if (_normalize(card.productName) == _normalize(product.name)) {
        return card;
      }
    }
    return null;
  }
}

class _MerchantHeader extends StatelessWidget {
  const _MerchantHeader({required this.merchant});

  final Merchant merchant;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: appInk,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: appCoral,
              borderRadius: BorderRadius.circular(8),
            ),
            child: MerchantLogo(
              name: merchant.name,
              logoUrl: merchant.logoUrl,
              size: 54,
              backgroundColor: appCoral,
              foregroundColor: appInk,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  merchant.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  merchant.active ? 'Aktiv' : 'Inaktiv',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title, this.trailing});

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: appInk, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: appInk,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: appInk.withValues(alpha: 0.64),
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}

class _OpeningHoursBox extends StatelessWidget {
  const _OpeningHoursBox({required this.hours});

  final List<MerchantOpeningHour> hours;

  @override
  Widget build(BuildContext context) {
    if (hours.isEmpty) {
      return const _EmptySection(text: 'Keine Oeffnungszeiten verfuegbar');
    }

    final sorted = [...hours]
      ..sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));
    final today = DateTime.now().weekday;

    return _InfoBox(
      child: Column(
        children: [
          for (var index = 0; index < sorted.length; index++) ...[
            _OpeningHourRow(
              hour: sorted[index],
              highlighted: sorted[index].dayOfWeek == today,
            ),
            if (index < sorted.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _OpeningHourRow extends StatelessWidget {
  const _OpeningHourRow({required this.hour, required this.highlighted});

  final MerchantOpeningHour hour;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final color = highlighted ? appCoral : appInk;
    return Row(
      children: [
        SizedBox(
          width: 34,
          child: Text(
            _dayLabel(hour.dayOfWeek),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            hour.closed
                ? 'Geschlossen'
                : '${_formatTime(hour.opensAt)} - ${_formatTime(hour.closesAt)}',
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: appInk,
              fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _StampMethodsBox extends StatelessWidget {
  const _StampMethodsBox({required this.merchant});

  final Merchant merchant;

  @override
  Widget build(BuildContext context) {
    return _InfoBox(
      child: Row(
        children: [
          Expanded(
            child: _StampMethodPill(
              icon: Icons.nfc_rounded,
              label: 'NFC',
              enabled: merchant.stampNfcEnabled,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StampMethodPill(
              icon: Icons.receipt_long_rounded,
              label: 'Rechnung',
              enabled: merchant.stampReceiptsEnabled,
            ),
          ),
        ],
      ),
    );
  }
}

class _StampMethodPill extends StatelessWidget {
  const _StampMethodPill({
    required this.icon,
    required this.label,
    required this.enabled,
  });

  final IconData icon;
  final String label;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? appInk : appInk.withValues(alpha: 0.42);
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color:
            enabled
                ? appGold.withValues(alpha: 0.22)
                : appInk.withValues(alpha: 0.06),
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.merchant,
    required this.product,
    required this.card,
  });

  final Merchant merchant;
  final MerchantProduct product;
  final StampCard? card;

  @override
  Widget build(BuildContext context) {
    final progress =
        card == null
            ? 0.0
            : (card!.stampCount / card!.stampGoal).clamp(0.0, 1.0);
    final countText =
        card == null
            ? '0/${product.stampGoal}'
            : '${card!.stampCount}/${card!.stampGoal}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: appCoral,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.local_activity_rounded, color: appInk),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: appInk,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                countText,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: appInk,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 8,
              value: progress,
              backgroundColor: appGold.withValues(alpha: 0.22),
              color: appCoral,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${product.stampGoal} Stempel bis zur Belohnung',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: appInk.withValues(alpha: 0.68),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StampMethodPill(
                  icon: Icons.nfc_rounded,
                  label: 'NFC',
                  enabled: merchant.stampNfcEnabled && product.stampNfcEnabled,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StampMethodPill(
                  icon: Icons.receipt_long_rounded,
                  label: 'Rechnung',
                  enabled:
                      merchant.stampReceiptsEnabled &&
                      product.stampReceiptsEnabled,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({required this.reward});

  final MerchantReward reward;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: appGold.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.card_giftcard_rounded, color: appInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reward.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: appInk,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  reward.description ?? '${reward.requiredStamps} Stempel',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: appInk.withValues(alpha: 0.68),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return _InfoBox(
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: appInk.withValues(alpha: 0.68),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

List<MerchantReward> _activeRewards(Merchant merchant) {
  return merchant.products
      .expand((product) => product.rewards)
      .where((reward) => reward.active)
      .toList(growable: false);
}

String _addressText(Merchant merchant) {
  if (merchant.address.isEmpty) {
    return merchant.city;
  }
  if (merchant.city.isEmpty) {
    return merchant.address;
  }
  return '${merchant.address}, ${merchant.city}';
}

String _dayLabel(int dayOfWeek) {
  return switch (dayOfWeek) {
    1 => 'Mo',
    2 => 'Di',
    3 => 'Mi',
    4 => 'Do',
    5 => 'Fr',
    6 => 'Sa',
    7 => 'So',
    _ => '--',
  };
}

String _formatTime(String? value) {
  if (value == null || value.isEmpty) {
    return '--:--';
  }
  return value.length >= 5 ? value.substring(0, 5) : value;
}

String _normalize(String value) {
  return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

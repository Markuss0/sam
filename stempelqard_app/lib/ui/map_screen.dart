import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/merchant.dart';
import '../theme/app_theme.dart';

class MapScreen extends StatelessWidget {
  const MapScreen({super.key, required this.merchants});

  final List<Merchant> merchants;

  @override
  Widget build(BuildContext context) {
    final center =
        merchants.isEmpty
            ? const LatLng(48.2082, 16.3738)
            : LatLng(merchants.first.latitude, merchants.first.longitude);

    return Column(
      children: [
        Expanded(
          child: FlutterMap(
            options: MapOptions(initialCenter: center, initialZoom: 13),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'at.sam.app',
              ),
              MarkerLayer(
                markers:
                    merchants.map((merchant) {
                      return Marker(
                        point: LatLng(merchant.latitude, merchant.longitude),
                        width: 54,
                        height: 54,
                        child: _MerchantMarker(merchant: merchant),
                      );
                    }).toList(),
              ),
            ],
          ),
        ),
        Container(
          color: appPaper,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemBuilder: (context, index) {
                final merchant = merchants[index];
                return _MerchantChip(merchant: merchant);
              },
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemCount: merchants.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _MerchantMarker extends StatelessWidget {
  const _MerchantMarker({required this.merchant});

  final Merchant merchant;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: merchant.name,
      child: Container(
        decoration: BoxDecoration(
          color: appCoral,
          shape: BoxShape.circle,
          border: Border.all(color: appPaper, width: 3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 10,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: const Icon(Icons.storefront_rounded, color: appInk, size: 25),
      ),
    );
  }
}

class _MerchantChip extends StatelessWidget {
  const _MerchantChip({required this.merchant});

  final Merchant merchant;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: appSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: appGold.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: appCoral,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.storefront_rounded, color: appInk),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  merchant.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: appInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${merchant.address}, ${merchant.city}',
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

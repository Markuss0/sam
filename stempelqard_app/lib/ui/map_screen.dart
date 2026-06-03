import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/merchant.dart';
import '../models/stamp_card.dart';
import '../theme/app_theme.dart';
import 'merchant_detail_screen.dart';
import 'widgets/merchant_logo.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.merchants,
    required this.stampCards,
    required this.enableLocationSorting,
  });

  final List<Merchant> merchants;
  final List<StampCard> stampCards;
  final bool enableLocationSorting;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  LatLng? _userLocation;
  Merchant? _selectedMerchant;
  String? _locationMessage;
  bool _loadingLocation = false;

  @override
  void initState() {
    super.initState();
    if (widget.enableLocationSorting) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadUserLocation(moveMap: true),
      );
    }
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = _selectedMerchant;
    if (selected == null) {
      return;
    }
    final stillVisible = widget.merchants.any(
      (merchant) => merchant.id == selected.id,
    );
    if (!stillVisible) {
      _selectedMerchant = null;
    }

    if (!widget.enableLocationSorting && _userLocation != null) {
      _userLocation = null;
    } else if (widget.enableLocationSorting &&
        !oldWidget.enableLocationSorting &&
        _userLocation == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadUserLocation(moveMap: true),
      );
    }
  }

  Future<void> _loadUserLocation({bool moveMap = false}) async {
    if (_loadingLocation || !widget.enableLocationSorting) {
      return;
    }

    setState(() {
      _loadingLocation = true;
      _locationMessage = null;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() => _locationMessage = 'Standortdienste sind aus');
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        if (mounted) {
          setState(() => _locationMessage = 'Standort nicht erlaubt');
        }
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _locationMessage = 'Standort dauerhaft gesperrt');
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final location = LatLng(position.latitude, position.longitude);
      if (!mounted) {
        return;
      }

      setState(() {
        _userLocation = location;
        _locationMessage = null;
      });
      if (moveMap) {
        _mapController.move(location, 13.2);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _locationMessage = 'Standort nicht verfuegbar');
      }
    } finally {
      if (mounted) {
        setState(() => _loadingLocation = false);
      }
    }
  }

  void _selectMerchant(_MerchantDistance item, {bool moveMap = true}) {
    setState(() => _selectedMerchant = item.merchant);
    if (moveMap) {
      _mapController.move(
        LatLng(item.merchant.latitude, item.merchant.longitude),
        14.6,
      );
    }
  }

  void _openMerchantDetail(_MerchantDistance item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => MerchantDetailScreen(
              merchant: item.merchant,
              stampCards: widget.stampCards,
            ),
      ),
    );
  }

  List<_MerchantDistance> _sortedMerchants() {
    final userLocation = _userLocation;
    final items =
        widget.merchants
            .where(
              (merchant) =>
                  merchant.active &&
                  merchant.latitude != 0 &&
                  merchant.longitude != 0,
            )
            .map((merchant) {
              final distanceMeters =
                  userLocation == null
                      ? null
                      : Geolocator.distanceBetween(
                        userLocation.latitude,
                        userLocation.longitude,
                        merchant.latitude,
                        merchant.longitude,
                      );
              return _MerchantDistance(
                merchant: merchant,
                distanceMeters: distanceMeters,
              );
            })
            .toList();

    items.sort((a, b) {
      final aDistance = a.distanceMeters;
      final bDistance = b.distanceMeters;
      if (aDistance != null && bDistance != null) {
        return aDistance.compareTo(bDistance);
      }
      if (aDistance != null) {
        return -1;
      }
      if (bDistance != null) {
        return 1;
      }
      return a.merchant.name.compareTo(b.merchant.name);
    });

    return items;
  }

  @override
  Widget build(BuildContext context) {
    final items = _sortedMerchants();
    if (items.isEmpty) {
      return const _EmptyMap();
    }

    final center = _centerFor(items);
    final zoom = items.length <= 2 ? 12.5 : 7.2;
    final selectedItem = _selectedItem(items);

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: zoom,
                  onTap: (_, __) => setState(() => _selectedMerchant = null),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'at.sam.app',
                  ),
                  MarkerLayer(
                    markers: [
                      for (final item in items)
                        Marker(
                          point: LatLng(
                            item.merchant.latitude,
                            item.merchant.longitude,
                          ),
                          width: 54,
                          height: 54,
                          child: _MerchantMarker(
                            merchant: item.merchant,
                            selected: item.merchant.id == _selectedMerchant?.id,
                            onTap: () => _selectMerchant(item, moveMap: false),
                          ),
                        ),
                      if (_userLocation != null)
                        Marker(
                          point: _userLocation!,
                          width: 34,
                          height: 34,
                          child: const _UserLocationMarker(),
                        ),
                    ],
                  ),
                ],
              ),
              Positioned(
                top: 12,
                right: 12,
                child:
                    widget.enableLocationSorting
                        ? IconButton.filled(
                          onPressed:
                              _loadingLocation
                                  ? null
                                  : () => _loadUserLocation(moveMap: true),
                          tooltip: 'Standort',
                          style: IconButton.styleFrom(
                            backgroundColor: appInk,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: appInk.withValues(
                              alpha: 0.44,
                            ),
                            fixedSize: const Size.square(46),
                          ),
                          icon:
                              _loadingLocation
                                  ? const SizedBox(
                                    width: 19,
                                    height: 19,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.3,
                                      color: Colors.white,
                                    ),
                                  )
                                  : const Icon(Icons.my_location_rounded),
                        )
                        : const SizedBox.shrink(),
              ),
              if (_locationMessage != null)
                Positioned(
                  top: 14,
                  left: 12,
                  right: 70,
                  child: _LocationMessage(message: _locationMessage!),
                ),
              if (selectedItem != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: _MerchantDetails(
                    item: selectedItem,
                    onOpen: () => _openMerchantDetail(selectedItem),
                  ),
                ),
            ],
          ),
        ),
        Container(
          color: appPaper,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: SizedBox(
            height: 138,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemBuilder: (context, index) {
                final item = items[index];
                return _MerchantChip(
                  item: item,
                  selected: item.merchant.id == _selectedMerchant?.id,
                  onTap: () => _selectMerchant(item),
                );
              },
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemCount: items.length,
            ),
          ),
        ),
      ],
    );
  }

  _MerchantDistance? _selectedItem(List<_MerchantDistance> items) {
    final selected = _selectedMerchant;
    if (selected == null) {
      return null;
    }
    for (final item in items) {
      if (item.merchant.id == selected.id) {
        return item;
      }
    }
    return null;
  }

  LatLng _centerFor(List<_MerchantDistance> items) {
    if (items.isEmpty) {
      return const LatLng(47.6965, 15.8122);
    }

    final latitude = items.fold<double>(
      0,
      (sum, item) => sum + item.merchant.latitude,
    );
    final longitude = items.fold<double>(
      0,
      (sum, item) => sum + item.merchant.longitude,
    );

    return LatLng(latitude / items.length, longitude / items.length);
  }
}

class _MerchantMarker extends StatelessWidget {
  const _MerchantMarker({
    required this.merchant,
    required this.selected,
    required this.onTap,
  });

  final Merchant merchant;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: merchant.name,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.all(selected ? 4 : 3),
          decoration: BoxDecoration(
            color: selected ? appInk : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: appPaper, width: selected ? 4 : 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 10,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: MerchantLogo(
            name: merchant.name,
            logoUrl: merchant.logoUrl,
            size: selected ? 38 : 42,
            shape: BoxShape.circle,
            backgroundColor: appCoral,
            foregroundColor: appInk,
          ),
        ),
      ),
    );
  }
}

class _UserLocationMarker extends StatelessWidget {
  const _UserLocationMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: appInk, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: const Center(
        child: Icon(Icons.near_me_rounded, color: appInk, size: 17),
      ),
    );
  }
}

class _LocationMessage extends StatelessWidget {
  const _LocationMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_off_rounded, color: appInk, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: appInk,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MerchantDetails extends StatelessWidget {
  const _MerchantDetails({required this.item, required this.onOpen});

  final _MerchantDistance item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final merchant = item.merchant;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: appGold.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: MerchantLogo(
              name: merchant.name,
              logoUrl: merchant.logoUrl,
              size: 46,
              backgroundColor: appCoral,
              foregroundColor: appInk,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        merchant.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(
                          color: appInk,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (item.distanceMeters != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        _formatDistance(item.distanceMeters),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: appCoral,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _addressText(merchant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: appInk.withValues(alpha: 0.68),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _rewardText(merchant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: appInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            onPressed: onOpen,
            tooltip: 'Details',
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _MerchantChip extends StatelessWidget {
  const _MerchantChip({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _MerchantDistance item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final merchant = item.merchant;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 238,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: appSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? appInk : appGold.withValues(alpha: 0.32),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: selected ? appInk : appGold.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(8),
              ),
              child: MerchantLogo(
                name: merchant.name,
                logoUrl: merchant.logoUrl,
                size: 42,
                backgroundColor: selected ? appInk : appCoral,
                foregroundColor: selected ? Colors.white : appInk,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          merchant.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(
                            context,
                          ).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: appInk,
                          ),
                        ),
                      ),
                      if (item.distanceMeters != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          _formatDistance(item.distanceMeters),
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(
                            color: appCoral,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _addressText(merchant),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: appInk.withValues(alpha: 0.68),
                    ),
                  ),
                  if (merchant.products.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      _rewardText(merchant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: appInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyMap extends StatelessWidget {
  const _EmptyMap();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.map_rounded, color: appGold, size: 64),
            const SizedBox(height: 10),
            Text(
              'Keine Haendlerstandorte',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: appInk,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MerchantDistance {
  const _MerchantDistance({
    required this.merchant,
    required this.distanceMeters,
  });

  final Merchant merchant;
  final double? distanceMeters;
}

String _formatDistance(double? meters) {
  if (meters == null) {
    return '';
  }
  if (meters < 1000) {
    return '${meters.round()} m';
  }
  final kilometers = meters / 1000;
  final decimals = kilometers < 10 ? 1 : 0;
  return '${kilometers.toStringAsFixed(decimals).replaceAll('.', ',')} km';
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

String _rewardText(Merchant merchant) {
  for (final product in merchant.products) {
    for (final reward in product.rewards) {
      if (reward.active) {
        return '${reward.requiredStamps} Stempel: ${reward.title}';
      }
    }
  }

  final productNames = merchant.products
      .where((product) => product.active)
      .map((product) => product.name)
      .join(', ');
  return productNames.isEmpty ? 'Aktiv' : productNames;
}

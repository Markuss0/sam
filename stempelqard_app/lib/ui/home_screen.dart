import 'package:flutter/material.dart';

import '../models/receipt.dart';
import '../models/stamp_card.dart';
import '../services/nfc_scanner_service.dart';
import '../state/stempelqard_state.dart';
import '../theme/app_theme.dart';
import 'bill_scanner_screen.dart';
import 'map_screen.dart';
import 'profile_settings_screen.dart';
import 'stamp_card_detail_screen.dart';
import 'widgets/nfc_status_pill.dart';
import 'widgets/stamp_card_tile.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.appState});

  final StempelqardState appState;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.appState.startNfc();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      widget.appState.stopNfc();
    }
  }

  Future<void> _openBillScanner() async {
    await widget.appState.stopNfc();
    if (!mounted) {
      return;
    }

    final receipt = await Navigator.of(context).push<Receipt>(
      MaterialPageRoute(
        builder:
            (_) => BillScannerScreen(
              ocrService: widget.appState.ocrService,
              receiptParserService: widget.appState.receiptParserService,
              merchants: widget.appState.merchants,
            ),
      ),
    );

    if (!mounted) {
      return;
    }

    if (receipt != null) {
      try {
        final result = await widget.appState.applyReceipt(receipt);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(_receiptMessage(result))));
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(error.toString())));
        }
      }
    }
    await widget.appState.startNfc();
  }

  String _receiptMessage(StampApplyResult result) {
    final updatedCards =
        result.results
            .where((item) => item.card != null && item.addedStamps > 0)
            .length;
    if (updatedCards == 0) {
      if (result.results.isNotEmpty) {
        return result.results.first.message;
      }
      return 'Keine Stempel erkannt';
    }
    if (updatedCards == 1) {
      return '1 Karte aktualisiert';
    }
    return '$updatedCards Karten aktualisiert';
  }

  Future<void> _redeemCard(StampCard card) async {
    try {
      final result = await widget.appState.redeemStampCard(card);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.results.first.message)));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProfileSettingsScreen(appState: widget.appState),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final state = widget.appState;
        return Scaffold(
          body: SafeArea(
            child:
                _selectedTab == 0
                    ? _CardsTab(
                      state: state,
                      onSettings: _openSettings,
                      onCardTap: (card) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder:
                                (_) => StampCardDetailScreen(
                                  card: card,
                                  onRedeem: _redeemCard,
                                ),
                          ),
                        );
                      },
                    )
                    : _MapTab(state: state, onSettings: _openSettings),
          ),
          bottomNavigationBar: _BottomNav(
            selectedTab: _selectedTab,
            onTabSelected: (index) => setState(() => _selectedTab = index),
            onCameraTap: _openBillScanner,
          ),
        );
      },
    );
  }
}

class _CardsTab extends StatelessWidget {
  const _CardsTab({
    required this.state,
    required this.onCardTap,
    required this.onSettings,
  });

  final StempelqardState state;
  final ValueChanged<StampCard> onCardTap;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _Header(
            status: state.nfcStatus,
            statusText: state.nfcMessage,
            lastActivity: state.lastActivity,
            title: 'Stempelkarten',
            showSort: true,
            onSettings: onSettings,
          ),
        ),
        if (state.isLoading)
          const SliverFillRemaining(
            child: Center(child: CircularProgressIndicator()),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            sliver: SliverList.separated(
              itemBuilder: (context, index) {
                final card = state.stampCards[index];
                return StampCardTile(card: card, onTap: () => onCardTap(card));
              },
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemCount: state.stampCards.length,
            ),
          ),
      ],
    );
  }
}

class _MapTab extends StatelessWidget {
  const _MapTab({required this.state, required this.onSettings});

  final StempelqardState state;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Header(
          status: state.nfcStatus,
          statusText: state.nfcMessage,
          lastActivity: state.lastActivity,
          title: 'Karte',
          showSort: false,
          onSettings: onSettings,
        ),
        Expanded(
          child:
              state.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : MapScreen(
                    merchants: state.merchants,
                    stampCards: state.stampCards,
                    enableLocationSorting: state.useLocationForMap,
                  ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.status,
    required this.statusText,
    required this.lastActivity,
    required this.title,
    required this.showSort,
    required this.onSettings,
  });

  final NfcListenStatus status;
  final String statusText;
  final String? lastActivity;
  final String title;
  final bool showSort;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'SAM',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                    color: appInk,
                  ),
                ),
              ),
              IconButton(
                onPressed: onSettings,
                tooltip: 'Profil',
                icon: const Icon(Icons.person_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: NfcStatusPill(status: status, text: statusText)),
            ],
          ),
          if (lastActivity != null) ...[
            const SizedBox(height: 10),
            Text(
              lastActivity!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: appInk.withValues(alpha: 0.72),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: appInk,
                ),
              ),
              const Spacer(),
              if (showSort)
                IconButton(
                  onPressed: () {},
                  tooltip: 'Sortieren',
                  icon: const Icon(Icons.tune_rounded),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.selectedTab,
    required this.onTabSelected,
    required this.onCameraTap,
  });

  final int selectedTab;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onCameraTap;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        height: 78,
        decoration: const BoxDecoration(
          color: appPaper,
          border: Border(top: BorderSide(color: Color(0xFFE7E0D8))),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _NavItem(
              icon: Icons.grid_view_rounded,
              selected: selectedTab == 0,
              onPressed: () => onTabSelected(0),
            ),
            IconButton.filled(
              onPressed: onCameraTap,
              tooltip: 'Rechnung scannen',
              style: IconButton.styleFrom(
                backgroundColor: appInk,
                foregroundColor: Colors.white,
                fixedSize: const Size.square(54),
              ),
              icon: const Icon(Icons.photo_camera_rounded),
            ),
            _NavItem(
              icon: Icons.map_rounded,
              selected: selectedTab == 1,
              onPressed: () => onTabSelected(1),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: selected ? appCoral : appInk.withValues(alpha: 0.52),
        fixedSize: const Size.square(46),
      ),
      icon: Icon(icon),
    );
  }
}

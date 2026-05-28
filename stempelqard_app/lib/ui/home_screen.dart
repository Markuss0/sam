import 'package:flutter/material.dart';

import '../models/receipt.dart';
import '../services/nfc_scanner_service.dart';
import '../state/stempelqard_state.dart';
import '../theme/app_theme.dart';
import 'bill_scanner_screen.dart';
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
            ),
      ),
    );

    if (!mounted) {
      return;
    }

    if (receipt != null) {
      final result = await widget.appState.applyReceipt(receipt);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_receiptMessage(result.results.length))),
        );
      }
    }
    await widget.appState.startNfc();
  }

  String _receiptMessage(int itemCount) {
    if (itemCount == 1) {
      return '1 Karte aktualisiert';
    }
    return '$itemCount Karten aktualisiert';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final state = widget.appState;
        return Scaffold(
          body: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _Header(
                    displayName: state.user?.displayName ?? '',
                    status: state.nfcStatus,
                    statusText: state.nfcMessage,
                    lastActivity: state.lastActivity,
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
                        return StampCardTile(
                          card: card,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder:
                                    (_) => StampCardDetailScreen(card: card),
                              ),
                            );
                          },
                        );
                      },
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemCount: state.stampCards.length,
                    ),
                  ),
              ],
            ),
          ),
          bottomNavigationBar: _BottomNav(onCameraTap: _openBillScanner),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.displayName,
    required this.status,
    required this.statusText,
    required this.lastActivity,
  });

  final String displayName;
  final NfcListenStatus status;
  final String statusText;
  final String? lastActivity;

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
                  'StempelQaRd',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                    color: appInk,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {},
                tooltip: 'Profil',
                icon: const Icon(Icons.person_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: NfcStatusPill(status: status, text: statusText)),
              const SizedBox(width: 10),
              if (displayName.isNotEmpty)
                Text(
                  displayName,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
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
                'Stempelkarten',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: appInk,
                ),
              ),
              const Spacer(),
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
  const _BottomNav({required this.onCameraTap});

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
            _NavItem(icon: Icons.grid_view_rounded, selected: true),
            _NavItem(icon: Icons.favorite_border_rounded),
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
            _NavItem(icon: Icons.place_outlined),
            _NavItem(icon: Icons.person_outline_rounded),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, this.selected = false});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () {},
      style: IconButton.styleFrom(
        foregroundColor: selected ? appCoral : appInk.withValues(alpha: 0.52),
        fixedSize: const Size.square(46),
      ),
      icon: Icon(icon),
    );
  }
}

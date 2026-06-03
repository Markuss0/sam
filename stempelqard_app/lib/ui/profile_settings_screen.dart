import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../services/nfc_scanner_service.dart';
import '../state/stempelqard_state.dart';
import '../theme/app_theme.dart';
import 'widgets/nfc_status_pill.dart';

class ProfileSettingsScreen extends StatelessWidget {
  const ProfileSettingsScreen({super.key, required this.appState});

  final StempelqardState appState;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final user = appState.user;
        return Scaffold(
          backgroundColor: appPaper,
          appBar: AppBar(title: const Text('Profil')),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                _AccountPanel(user: user),
                const SizedBox(height: 18),
                _SectionTitle(
                  icon: Icons.privacy_tip_rounded,
                  title: 'Datenschutz',
                ),
                const SizedBox(height: 8),
                _SettingsPanel(
                  children: [
                    _SwitchRow(
                      icon: Icons.location_on_rounded,
                      title: 'Standortsortierung',
                      subtitle: 'Haendler nach Entfernung sortieren',
                      value: appState.useLocationForMap,
                      onChanged: appState.setUseLocationForMap,
                    ),
                    const _SettingsDivider(),
                    _SwitchRow(
                      icon: Icons.qr_code_rounded,
                      title: 'QR-Pruefung',
                      subtitle: 'QR-Daten fuer Duplikatcheck senden',
                      value: appState.sendReceiptQrPayload,
                      onChanged: appState.setSendReceiptQrPayload,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _SectionTitle(icon: Icons.nfc_rounded, title: 'NFC'),
                const SizedBox(height: 8),
                _NfcPanel(appState: appState),
                const SizedBox(height: 18),
                _SettingsPanel(
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      leading: const Icon(Icons.logout_rounded, color: appInk),
                      title: Text(
                        'Abmelden',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: appInk,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onTap: () async {
                        Navigator.of(context).pop();
                        await appState.logout();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AccountPanel extends StatelessWidget {
  const _AccountPanel({required this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final displayName =
        user?.profile?.displayName ?? user?.displayName ?? 'SAM';
    final email = user?.email ?? '';
    final locale = user?.profile?.locale ?? 'de-AT';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: appInk,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: appCoral,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                _initials(displayName),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: appInk,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.74),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  locale,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.62),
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

class _NfcPanel extends StatelessWidget {
  const _NfcPanel({required this.appState});

  final StempelqardState appState;

  @override
  Widget build(BuildContext context) {
    final canStart = switch (appState.nfcStatus) {
      NfcListenStatus.stopped ||
      NfcListenStatus.error => appState.isAuthenticated,
      NfcListenStatus.unsupported ||
      NfcListenStatus.starting ||
      NfcListenStatus.listening => false,
    };
    final canPause =
        appState.nfcStatus == NfcListenStatus.listening ||
        appState.nfcStatus == NfcListenStatus.starting;

    return _SettingsPanel(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NfcStatusPill(
                status: appState.nfcStatus,
                text: appState.nfcMessage,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: canPause ? appState.stopNfc : null,
                        icon: const Icon(Icons.pause_rounded),
                        label: const Text('Pausieren'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: canStart ? appState.startNfc : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Starten'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const _SettingsDivider(),
        const _HelpRow(
          icon: Icons.touch_app_rounded,
          title: 'Tag kurz ans Handy halten',
        ),
        const _SettingsDivider(),
        const _HelpRow(
          icon: Icons.screen_lock_portrait_rounded,
          title: 'SAM muss geoeffnet sein',
        ),
        const _SettingsDivider(),
        const _HelpRow(
          icon: Icons.signal_cellular_alt_rounded,
          title: 'Online fuer Backend-Pruefung',
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: appInk, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: appInk,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(children: children),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      secondary: Icon(icon, color: appInk),
      title: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: appInk,
          fontWeight: FontWeight.w800,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: appInk.withValues(alpha: 0.66),
          fontWeight: FontWeight.w600,
        ),
      ),
      activeColor: appInk,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    );
  }
}

class _HelpRow extends StatelessWidget {
  const _HelpRow({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: Icon(icon, color: appInk),
      title: Text(
        title,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: appInk,
          fontWeight: FontWeight.w700,
        ),
      ),
      dense: true,
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, color: appInk.withValues(alpha: 0.08));
  }
}

String _initials(String value) {
  final parts = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) {
    return 'S';
  }
  final first = parts.first[0];
  final second = parts.length > 1 ? parts.last[0] : '';
  return '$first$second'.toUpperCase();
}

import 'package:flutter/material.dart';

import '../../services/nfc_scanner_service.dart';
import '../../theme/app_theme.dart';

class NfcStatusPill extends StatelessWidget {
  const NfcStatusPill({super.key, required this.status, required this.text});

  final NfcListenStatus status;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      NfcListenStatus.listening => appMint,
      NfcListenStatus.starting => appGold,
      NfcListenStatus.unsupported => appSky,
      NfcListenStatus.error => appCoral,
      NfcListenStatus.stopped => appInk,
    };

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.nfc_rounded, size: 20, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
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

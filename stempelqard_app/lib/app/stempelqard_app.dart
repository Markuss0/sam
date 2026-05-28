import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/merchant_service.dart';
import '../services/nfc_scanner_service.dart';
import '../services/ocr_service.dart';
import '../services/receipt_parser_service.dart';
import '../services/stamp_card_service.dart';
import '../state/stempelqard_state.dart';
import '../theme/app_theme.dart';
import '../ui/home_screen.dart';

class StempelqardApp extends StatefulWidget {
  const StempelqardApp({super.key});

  @override
  State<StempelqardApp> createState() => _StempelqardAppState();
}

class _StempelqardAppState extends State<StempelqardApp> {
  late final StempelqardState appState;

  @override
  void initState() {
    super.initState();
    appState = StempelqardState(
      authService: AuthService(),
      merchantService: MerchantService(),
      nfcScannerService: NfcScannerService(),
      ocrService: OcrService(),
      receiptParserService: ReceiptParserService(),
      stampCardService: StampCardService(),
    );
    appState.bootstrap();
  }

  @override
  void dispose() {
    appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StempelQaRd',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: HomeScreen(appState: appState),
    );
  }
}

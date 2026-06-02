import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/api_client.dart';
import '../services/merchant_service.dart';
import '../services/nfc_scanner_service.dart';
import '../services/nfc_stamp_service.dart';
import '../services/ocr_service.dart';
import '../services/receipt_parser_service.dart';
import '../services/receipt_service.dart';
import '../services/stamp_card_service.dart';
import '../state/stempelqard_state.dart';
import '../theme/app_theme.dart';
import '../ui/home_screen.dart';
import '../ui/login_screen.dart';

class StempelqardApp extends StatefulWidget {
  const StempelqardApp({super.key});

  @override
  State<StempelqardApp> createState() => _StempelqardAppState();
}

class _StempelqardAppState extends State<StempelqardApp> {
  late final StempelqardState appState;
  late final ApiClient apiClient;

  @override
  void initState() {
    super.initState();
    apiClient = ApiClient();
    appState = StempelqardState(
      authService: AuthService(apiClient: apiClient),
      merchantService: MerchantService(apiClient: apiClient),
      nfcScannerService: NfcScannerService(),
      nfcStampService: NfcStampService(apiClient: apiClient),
      ocrService: OcrService(),
      receiptParserService: ReceiptParserService(),
      receiptService: ReceiptService(apiClient: apiClient),
      stampCardService: StampCardService(apiClient: apiClient),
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
      title: 'SAM',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: AnimatedBuilder(
        animation: appState,
        builder: (context, _) {
          if (!appState.authReady) {
            return const _StartupScreen();
          }
          if (!appState.isAuthenticated) {
            return LoginScreen(appState: appState);
          }
          return HomeScreen(appState: appState);
        },
      ),
    );
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

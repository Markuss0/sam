import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/merchant.dart';
import '../models/nfc_tag_scan.dart';
import '../models/receipt.dart';
import '../models/stamp_card.dart';
import '../services/auth_service.dart';
import '../services/merchant_service.dart';
import '../services/nfc_scanner_service.dart';
import '../services/ocr_service.dart';
import '../services/receipt_parser_service.dart';
import '../services/stamp_card_service.dart';

class StempelqardState extends ChangeNotifier {
  StempelqardState({
    required this.authService,
    required this.merchantService,
    required this.nfcScannerService,
    required this.ocrService,
    required this.receiptParserService,
    required this.stampCardService,
  });

  final AuthService authService;
  final MerchantService merchantService;
  final NfcScannerService nfcScannerService;
  final OcrService ocrService;
  final ReceiptParserService receiptParserService;
  final StampCardService stampCardService;

  AppUser? user;
  List<StampCard> stampCards = const [];
  List<Merchant> merchants = const [];
  NfcListenStatus nfcStatus = NfcListenStatus.stopped;
  String nfcMessage = 'NFC startet';
  String? lastActivity;
  bool isLoading = true;

  Future<void> bootstrap() async {
    isLoading = true;
    notifyListeners();
    final results = await Future.wait<Object>([
      authService.currentUser(),
      stampCardService.fetchStampCards(),
      merchantService.fetchNearbyMerchants(),
    ]);
    user = results[0] as AppUser;
    stampCards = results[1] as List<StampCard>;
    merchants = results[2] as List<Merchant>;
    isLoading = false;
    notifyListeners();
    await startNfc();
  }

  Future<void> startNfc() async {
    if (nfcStatus == NfcListenStatus.starting ||
        nfcStatus == NfcListenStatus.listening) {
      return;
    }

    nfcStatus = NfcListenStatus.starting;
    nfcMessage = 'NFC startet';
    notifyListeners();

    final result = await nfcScannerService.startListening(
      onScan: _handleNfcScan,
      onSessionNote: (message) {
        nfcStatus = NfcListenStatus.stopped;
        nfcMessage = message;
        notifyListeners();
      },
    );

    nfcStatus = result.status;
    nfcMessage = switch (result.status) {
      NfcListenStatus.listening => 'Bereit fuer Stempel',
      NfcListenStatus.unsupported => 'NFC nicht verfuegbar',
      NfcListenStatus.error => 'NFC Fehler',
      NfcListenStatus.starting => 'NFC startet',
      NfcListenStatus.stopped => 'NFC pausiert',
    };
    if (result.message != null && result.message!.isNotEmpty) {
      nfcMessage = result.message!;
    }
    notifyListeners();
  }

  Future<void> stopNfc() async {
    await nfcScannerService.stopListening();
    nfcStatus = NfcListenStatus.stopped;
    nfcMessage = 'NFC pausiert';
    notifyListeners();
  }

  Future<StampApplyResult> applyReceipt(Receipt receipt) async {
    final result = await stampCardService.applyReceipt(
      currentCards: stampCards,
      receipt: receipt,
    );
    stampCards = result.cards;
    lastActivity = _activityText(result);
    notifyListeners();
    return result;
  }

  Future<void> _handleNfcScan(NfcTagScan scan) async {
    final result = await stampCardService.applyNfcStamp(
      currentCards: stampCards,
      scan: scan,
    );
    stampCards = result.cards;
    lastActivity = _activityText(result);
    notifyListeners();
  }

  String _activityText(StampApplyResult result) {
    if (result.results.isEmpty) {
      return 'Keine Stempel erkannt';
    }
    if (result.results.length == 1) {
      return result.results.first.message;
    }
    final count = result.results.fold<int>(
      0,
      (value, item) => value + item.addedStamps,
    );
    return '$count Stempel hinzugefuegt';
  }

  @override
  void dispose() {
    nfcScannerService.stopListening();
    super.dispose();
  }
}

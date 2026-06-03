import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/merchant.dart';
import '../models/nfc_tag_scan.dart';
import '../models/receipt.dart';
import '../models/stamp_card.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/merchant_service.dart';
import '../services/nfc_scanner_service.dart';
import '../services/nfc_stamp_service.dart';
import '../services/ocr_service.dart';
import '../services/receipt_parser_service.dart';
import '../services/receipt_service.dart';
import '../services/stamp_card_service.dart';

class StempelqardState extends ChangeNotifier {
  StempelqardState({
    required this.authService,
    required this.merchantService,
    required this.nfcScannerService,
    required this.nfcStampService,
    required this.ocrService,
    required this.receiptParserService,
    required this.receiptService,
    required this.stampCardService,
  });

  final AuthService authService;
  final MerchantService merchantService;
  final NfcScannerService nfcScannerService;
  final NfcStampService nfcStampService;
  final OcrService ocrService;
  final ReceiptParserService receiptParserService;
  final ReceiptService receiptService;
  final StampCardService stampCardService;

  AppUser? user;
  List<StampCard> stampCards = const [];
  List<Merchant> merchants = const [];
  NfcListenStatus nfcStatus = NfcListenStatus.stopped;
  String nfcMessage = 'NFC startet';
  String? lastActivity;
  String? authError;
  bool authReady = false;
  bool isLoading = false;
  bool isAuthenticating = false;
  bool useLocationForMap = true;
  bool sendReceiptQrPayload = true;

  static const _useLocationForMapKey = 'sam.privacy.useLocationForMap';
  static const _sendReceiptQrPayloadKey = 'sam.privacy.sendReceiptQrPayload';

  bool get isAuthenticated => user != null;

  Future<void> bootstrap() async {
    isLoading = true;
    notifyListeners();

    try {
      await _loadPrivacySettings();
      final session = await authService.restoreSession();
      user = session?.user;
      if (session == null) {
        stampCards = const [];
        merchants = const [];
        authReady = true;
        isLoading = false;
        notifyListeners();
        return;
      }

      await _loadAuthenticatedData();
      await startNfc();
    } finally {
      authReady = true;
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> login({required String email, required String password}) async {
    await _authenticate(
      () => authService.login(email: email, password: password),
    );
  }

  Future<void> loginWithGoogle() async {
    await _authenticate(authService.loginWithGoogle);
  }

  Future<void> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    await _authenticate(
      () => authService.register(
        email: email,
        password: password,
        displayName: displayName,
      ),
    );
  }

  Future<void> logout() async {
    await stopNfc();
    await authService.logout();
    user = null;
    stampCards = const [];
    merchants = const [];
    lastActivity = null;
    authError = null;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (!isAuthenticated) {
      return;
    }
    isLoading = true;
    notifyListeners();
    try {
      await _loadAuthenticatedData();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setUseLocationForMap(bool value) async {
    useLocationForMap = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useLocationForMapKey, value);
  }

  Future<void> setSendReceiptQrPayload(bool value) async {
    sendReceiptQrPayload = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sendReceiptQrPayloadKey, value);
  }

  Future<void> _authenticate(Future<AuthSession> Function() action) async {
    isAuthenticating = true;
    authError = null;
    notifyListeners();
    try {
      final session = await action();
      user = session.user;
      await _loadAuthenticatedData();
      await startNfc();
    } on ApiException catch (error) {
      authError = error.message;
      rethrow;
    } finally {
      isAuthenticating = false;
      notifyListeners();
    }
  }

  Future<void> _loadAuthenticatedData() async {
    final results = await Future.wait<Object>([
      stampCardService.fetchStampCards(),
      merchantService.fetchNearbyMerchants(),
    ]);
    stampCards = results[0] as List<StampCard>;
    merchants = results[1] as List<Merchant>;
  }

  Future<void> startNfc() async {
    if (!isAuthenticated ||
        nfcStatus == NfcListenStatus.starting ||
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
    final submittedReceipt =
        sendReceiptQrPayload ? receipt : receipt.copyWith(clearQrCode: true);
    final result = await receiptService.submitReceipt(
      currentCards: stampCards,
      receipt: submittedReceipt,
    );
    stampCards = result.cards;
    lastActivity = _activityText(result);
    notifyListeners();
    return result;
  }

  Future<StampApplyResult> redeemStampCard(StampCard card) async {
    final result = await stampCardService.redeemStampCard(
      currentCards: stampCards,
      card: card,
    );
    stampCards = result.cards;
    lastActivity = _activityText(result);
    notifyListeners();
    return result;
  }

  Future<void> _handleNfcScan(NfcTagScan scan) async {
    try {
      final result = await nfcStampService.applyScan(
        currentCards: stampCards,
        scan: scan,
      );
      stampCards = result.cards;
      lastActivity = _activityText(result);
    } on ApiException catch (error) {
      lastActivity = error.message;
    }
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

  Future<void> _loadPrivacySettings() async {
    final prefs = await SharedPreferences.getInstance();
    useLocationForMap = prefs.getBool(_useLocationForMapKey) ?? true;
    sendReceiptQrPayload = prefs.getBool(_sendReceiptQrPayloadKey) ?? true;
  }

  @override
  void dispose() {
    nfcScannerService.stopListening();
    super.dispose();
  }
}

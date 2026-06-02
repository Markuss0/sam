import '../models/nfc_tag_scan.dart';
import '../models/stamp_card.dart';
import 'api_client.dart';
import 'stamp_card_backend_mapper.dart';

class NfcStampService {
  NfcStampService({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<StampApplyResult> applyScan({
    required List<StampCard> currentCards,
    required NfcTagScan scan,
  }) async {
    final response = await _apiClient.post(
      '/nfc/scan',
      body: {'payload': scan.payload},
    );
    final updated = stampCardFromBackend(
      response['stampCard'] as Map<String, dynamic>,
    );
    return mergeStampCardUpdate(
      currentCards: currentCards,
      updated: updated,
      addedStamps: 1,
      message:
          updated.isComplete
              ? '${updated.productName}: Karte voll'
              : '${updated.productName}: 1 neuer Stempel',
    );
  }
}

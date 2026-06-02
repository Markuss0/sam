import '../models/stamp_card.dart';
import 'api_client.dart';
import 'stamp_card_backend_mapper.dart';

class StampCardService {
  StampCardService({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<List<StampCard>> fetchStampCards() async {
    final response = await _apiClient.get('/stamp-cards');
    final cards = response['stampCards'] as List<dynamic>;
    return cards
        .map((item) => stampCardFromBackend(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<StampApplyResult> redeemStampCard({
    required List<StampCard> currentCards,
    required StampCard card,
  }) async {
    final response = await _apiClient.post('/stamp-cards/${card.id}/redeem');
    final updated = stampCardFromBackend(
      response['stampCard'] as Map<String, dynamic>,
    );
    final cards = [...currentCards];
    final index = cards.indexWhere((item) => item.id == updated.id);
    if (index == -1) {
      cards.insert(0, updated);
    } else {
      cards[index] = updated;
    }
    return StampApplyResult(
      cards: cards,
      results: [
        StampResult(
          card: updated,
          addedStamps: 0,
          message: '${updated.productName}: Karte eingeloest',
        ),
      ],
    );
  }
}

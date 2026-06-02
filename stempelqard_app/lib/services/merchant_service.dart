import '../models/merchant.dart';
import 'api_client.dart';

class MerchantService {
  MerchantService({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<List<Merchant>> fetchNearbyMerchants() async {
    final response = await _apiClient.get('/merchants');
    final merchants = response['merchants'] as List<dynamic>;
    return merchants
        .map((item) => Merchant.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<MerchantProduct>> fetchMerchantProducts(String idOrSlug) async {
    final response = await _apiClient.get('/merchants/$idOrSlug/products');
    final products = response['products'] as List<dynamic>;
    return products
        .map((item) => MerchantProduct.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }
}

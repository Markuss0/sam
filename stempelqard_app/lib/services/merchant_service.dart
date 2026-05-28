import '../models/merchant.dart';

class MerchantService {
  final List<Merchant> _mockMerchants = const [
    Merchant(id: 'kaffeeplatz', name: 'Kaffeeplatz', city: 'Wien'),
    Merchant(id: 'marktbar', name: 'Marktbar', city: 'Graz'),
    Merchant(id: 'baecker27', name: 'Baecker 27', city: 'Linz'),
  ];

  Future<List<Merchant>> fetchNearbyMerchants() async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    return List<Merchant>.unmodifiable(_mockMerchants);
  }

  Future<Merchant?> findMerchant(String idOrName) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final normalized = _normalize(idOrName);
    for (final merchant in _mockMerchants) {
      if (_normalize(merchant.id) == normalized ||
          _normalize(merchant.name) == normalized) {
        return merchant;
      }
    }
    return null;
  }

  String _normalize(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}

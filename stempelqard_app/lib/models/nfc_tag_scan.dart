class NfcTagScan {
  const NfcTagScan({
    required this.tagId,
    required this.payload,
    required this.data,
    required this.scannedAt,
  });

  final String tagId;
  final String payload;
  final Map<String, String> data;
  final DateTime scannedAt;

  String? get merchantId =>
      data['merchant'] ?? data['merchantId'] ?? data['local'] ?? data['lokal'];

  String? get productName =>
      data['product'] ?? data['productId'] ?? data['item'] ?? data['produkt'];
}

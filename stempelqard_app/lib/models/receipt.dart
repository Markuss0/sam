class Receipt {
  const Receipt({
    required this.id,
    required this.rawText,
    required this.items,
    required this.scannedAt,
    this.billNumber,
    this.issuedAt,
    this.total,
  });

  final String id;
  final String rawText;
  final List<ReceiptItem> items;
  final DateTime scannedAt;
  final String? billNumber;
  final DateTime? issuedAt;
  final double? total;
}

class ReceiptItem {
  const ReceiptItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
  });

  final String name;
  final int quantity;
  final double unitPrice;
  final double totalPrice;
}

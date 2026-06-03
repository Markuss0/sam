class Receipt {
  const Receipt({
    required this.id,
    required this.rawText,
    required this.items,
    required this.scannedAt,
    this.qrCode,
    this.merchantId,
    this.merchantSlug,
    this.merchantName,
    this.merchantSelectedManually = false,
    this.billNumber,
    this.issuedAt,
    this.total,
  });

  final String id;
  final String rawText;
  final List<ReceiptItem> items;
  final DateTime scannedAt;
  final ReceiptQrCode? qrCode;
  final String? merchantId;
  final String? merchantSlug;
  final String? merchantName;
  final bool merchantSelectedManually;
  final String? billNumber;
  final DateTime? issuedAt;
  final double? total;

  Receipt copyWith({
    String? id,
    String? rawText,
    List<ReceiptItem>? items,
    DateTime? scannedAt,
    ReceiptQrCode? qrCode,
    String? merchantId,
    String? merchantSlug,
    String? merchantName,
    bool? merchantSelectedManually,
    String? billNumber,
    DateTime? issuedAt,
    double? total,
    bool clearQrCode = false,
  }) {
    return Receipt(
      id: id ?? this.id,
      rawText: rawText ?? this.rawText,
      items: items ?? this.items,
      scannedAt: scannedAt ?? this.scannedAt,
      qrCode: clearQrCode ? null : qrCode ?? this.qrCode,
      merchantId: merchantId ?? this.merchantId,
      merchantSlug: merchantSlug ?? this.merchantSlug,
      merchantName: merchantName ?? this.merchantName,
      merchantSelectedManually:
          merchantSelectedManually ?? this.merchantSelectedManually,
      billNumber: billNumber ?? this.billNumber,
      issuedAt: issuedAt ?? this.issuedAt,
      total: total ?? this.total,
    );
  }
}

class ReceiptQrCode {
  const ReceiptQrCode({required this.payload, this.format});

  final String payload;
  final String? format;
}

class ReceiptItem {
  const ReceiptItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    this.userEdited = false,
  });

  final String name;
  final int quantity;
  final double unitPrice;
  final double totalPrice;
  final bool userEdited;

  ReceiptItem copyWith({
    String? name,
    int? quantity,
    double? unitPrice,
    double? totalPrice,
    bool? userEdited,
  }) {
    return ReceiptItem(
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      totalPrice: totalPrice ?? this.totalPrice,
      userEdited: userEdited ?? this.userEdited,
    );
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:stempelqard_app/services/receipt_parser_service.dart';

void main() {
  test('parses merchant, bill number, date, total, and item fields', () async {
    final receipt = await ReceiptParserService().parseText('''
Kaffeeplatz
Bon Nr: A-12345
02.06.2026 12:15
2x Cappuccino 3,90 7,80
1 Espresso 2,80
Gesamt 10,60
''');

    expect(receipt.merchantName, 'Kaffeeplatz');
    expect(receipt.billNumber, 'A-12345');
    expect(receipt.issuedAt?.year, 2026);
    expect(receipt.issuedAt?.month, 6);
    expect(receipt.issuedAt?.day, 2);
    expect(receipt.issuedAt?.hour, 12);
    expect(receipt.issuedAt?.minute, 15);
    expect(receipt.total, closeTo(10.60, 0.001));
    expect(receipt.items, hasLength(2));
    expect(receipt.items[0].name, 'Cappuccino');
    expect(receipt.items[0].quantity, 2);
    expect(receipt.items[0].unitPrice, closeTo(3.90, 0.001));
    expect(receipt.items[0].totalPrice, closeTo(7.80, 0.001));
    expect(receipt.items[1].name, 'Espresso');
    expect(receipt.items[1].quantity, 1);
    expect(receipt.items[1].unitPrice, closeTo(2.80, 0.001));
    expect(receipt.items[1].totalPrice, closeTo(2.80, 0.001));
  });

  test('uses item sum as total fallback', () async {
    final receipt = await ReceiptParserService().parseText('''
Mur Kaffee
Rechnung 8842
2026-06-02 09:03
Flat White 4.20
Croissant 2 2.10 4.20
''');

    expect(receipt.merchantName, 'Mur Kaffee');
    expect(receipt.billNumber, '8842');
    expect(receipt.issuedAt?.year, 2026);
    expect(receipt.total, closeTo(8.40, 0.001));
    expect(receipt.items, hasLength(2));
    expect(receipt.items[1].name, 'Croissant');
    expect(receipt.items[1].quantity, 2);
    expect(receipt.items[1].unitPrice, closeTo(2.10, 0.001));
    expect(receipt.items[1].totalPrice, closeTo(4.20, 0.001));
  });

  test('parses BILLA receipt item names without tax codes', () async {
    final receipt = await ReceiptParserService().parseText('''
BILLA
Billa AG
8010 Graz
THEODOR KOERNER-STR. 122
Datum: 03.06.2026 Zeit: 18:45
Kellys Riffel Chips Bacon B 2.99
EXTREM AKTION -1.50
Pepsi Zero C 1.19
PFANDARTIKEL D 0.25
Summe EUR 12.41
Filiale: 06809 Kassa: 2 Bon-Nr: 6445
''');

    expect(receipt.merchantName, 'Billa');
    expect(receipt.billNumber, '6445');
    expect(receipt.issuedAt?.year, 2026);
    expect(receipt.issuedAt?.month, 6);
    expect(receipt.issuedAt?.day, 3);
    expect(receipt.issuedAt?.hour, 18);
    expect(receipt.issuedAt?.minute, 45);
    expect(receipt.total, closeTo(12.41, 0.001));
    expect(receipt.items.map((item) => item.name), contains('Pepsi Zero'));
    expect(
      receipt.items.map((item) => item.name),
      isNot(contains('Extrem Aktion -')),
    );
  });

  test('does not create fallback demo items', () async {
    final receipt = await ReceiptParserService().parseText('''
Kaffeeplatz
Danke fuer Ihren Besuch
''');

    expect(receipt.merchantName, 'Kaffeeplatz');
    expect(receipt.billNumber, isNull);
    expect(receipt.total, isNull);
    expect(receipt.items, isEmpty);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_world_app/models/quotation_item.dart';

void main() {
  test('QuotationItem isGstInclusive and serialization test', () {
    final item = QuotationItem(
      name: 'BANQUET CHAIR (INC GST)',
      price: 1650.0,
      quantity: 10,
      isGstInclusive: true,
    );

    expect(item.isGstInclusive, true);
    final json = item.toJson();
    expect(json['isGstInclusive'], true);

    final restored = QuotationItem.fromJson(json);
    expect(restored.isGstInclusive, true);

    // Test legacy detection from name
    final legacyItem = QuotationItem.fromJson({
      'name': 'STEAM IRON (INC GST)',
      'price': 1400.0,
      'quantity': 2,
    });
    expect(legacyItem.isGstInclusive, true);

    // Test unpacking Web JSON description metadata (MRP, discountPercent, isGstInclusive)
    final webSyncedItem = QuotationItem.fromJson({
      'name': 'CHAFING DISH',
      'price': 4500.0,
      'quantity': 2,
      'gstRate': 18,
      'description': '{"mrp":5000,"discountPercent":10,"isGstInclusive":true,"gstInclusiveText":"18% Inc. GST"}',
    });
    expect(webSyncedItem.mrp, 5000.0);
    expect(webSyncedItem.discountPercent, 10.0);
    expect(webSyncedItem.isGstInclusive, true);
    expect(webSyncedItem.gstInclusiveText, '18% Inc. GST');
  });
}

import 'dart:convert';

class QuotationItem {
  static int _nextLocalKey = 1;
  static String generateLocalKey() => 'item_${_nextLocalKey++}';

  final String localKey;
  String? id;
  int? productId;
  int serialNumber;
  String name;
  String? sku;
  String? category;
  String? section;
  String? specification;
  String? size;
  double quantity;
  String unit;
  double price;
  double gstRate;
  String? gstText;
  bool isGstAdded;
  bool isGstInclusive;
  String? gstInclusiveText;
  double netAmount;
  double gstAmount;
  double grossAmount;
  double installationCharge;
  String? imageUrl;
  String? description;
  String? hsnCode;
  double? purchasePrice;
  double? marginPercent;
  double? mrp;
  double? discountPercent;

  QuotationItem({
    String? localKey,
    this.id,
    this.productId,
    this.serialNumber = 1,
    this.name = '',
    this.sku,
    this.category,
    this.section,
    this.specification,
    this.size,
    this.quantity = 1.0,
    this.unit = 'Pcs',
    this.price = 0.0,
    this.gstRate = 18.0,
    this.gstText,
    this.isGstAdded = false,
    this.isGstInclusive = false,
    this.gstInclusiveText,
    this.netAmount = 0.0,
    this.gstAmount = 0.0,
    this.grossAmount = 0.0,
    this.installationCharge = 0.0,
    this.imageUrl,
    this.description,
    this.hsnCode,
    this.purchasePrice,
    this.marginPercent,
    this.mrp,
    this.discountPercent,
  }) : localKey = localKey ?? generateLocalKey();

  /// Recalculates mathematical row values matching Hotel World web logic:
  /// NET. AMT = QTY * PRICE
  /// GST AMT = shouldAdd ? (NET. AMT * GST% / 100) : 0
  /// GROSS AMT = NET. AMT + GST AMT + INSTALLATION
  void recalculate({bool? overrideGstAdded}) {
    if (overrideGstAdded != null) {
      isGstAdded = overrideGstAdded;
    }
    netAmount = double.parse((quantity * price).toStringAsFixed(2));
    if (isGstAdded && !isGstInclusive && gstRate > 0) {
      gstAmount = double.parse(((netAmount * gstRate) / 100).toStringAsFixed(2));
    } else {
      gstAmount = 0.0;
    }
    grossAmount = double.parse((netAmount + (isGstInclusive ? 0 : gstAmount) + installationCharge).toStringAsFixed(2));
  }

  factory QuotationItem.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> descMeta = {};
    final rawDesc = json['description']?.toString();
    if (rawDesc != null && rawDesc.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(rawDesc);
        if (decoded is Map) {
          descMeta = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    final parsedGstAmount = double.tryParse(json['gstAmount']?.toString() ?? '0') ?? 0;
    final parsedIsInclusive = json['isGstInclusive'] == true ||
        descMeta['isGstInclusive'] == true ||
        RegExp(r'\binc[\s.]*gst\b', caseSensitive: false).hasMatch(json['name']?.toString() ?? '') ||
        RegExp(r'\b(inc[\s.]*gst|inclusive)\b', caseSensitive: false).hasMatch(json['gstText']?.toString() ?? descMeta['gstText']?.toString() ?? '');

    final parsedGstRate = double.tryParse(
          json['gstRate']?.toString() ?? descMeta['gstRate']?.toString() ?? '18',
        ) ??
        18.0;

    final parsedIsAdded = json['isGstAdded'] != null
        ? json['isGstAdded'] == true
        : (descMeta['isGstAdded'] != null
            ? descMeta['isGstAdded'] == true
            : (!parsedIsInclusive && parsedGstAmount > 0));

    final item = QuotationItem(
      id: json['id']?.toString(),
      productId: json['productId'] != null ? int.tryParse(json['productId'].toString()) : null,
      serialNumber: int.tryParse(json['serialNumber']?.toString() ?? '1') ?? 1,
      name: json['name']?.toString() ?? '',
      sku: json['sku']?.toString(),
      category: json['category']?.toString(),
      section: json['section']?.toString(),
      specification: json['specification']?.toString(),
      size: json['size']?.toString(),
      quantity: double.tryParse(json['quantity']?.toString() ?? '1') ?? 1.0,
      unit: json['unit']?.toString() ?? 'Pcs',
      price: double.tryParse(json['price']?.toString() ?? '0') ?? 0.0,
      gstRate: parsedGstRate,
      gstText: json['gstText']?.toString() ?? descMeta['gstText']?.toString(),
      isGstAdded: parsedIsAdded,
      isGstInclusive: parsedIsInclusive,
      gstInclusiveText: json['gstInclusiveText']?.toString() ?? descMeta['gstInclusiveText']?.toString(),
      netAmount: double.tryParse(json['netAmount']?.toString() ?? '0') ?? 0.0,
      gstAmount: parsedGstAmount,
      grossAmount: double.tryParse(json['grossAmount']?.toString() ?? '0') ?? 0.0,
      installationCharge: double.tryParse(json['installationCharge']?.toString() ?? '0') ?? 0.0,
      imageUrl: json['imageUrl']?.toString(),
      description: descMeta.isNotEmpty ? descMeta['note']?.toString() : rawDesc,
      hsnCode: json['hsnCode']?.toString(),
      purchasePrice: double.tryParse(json['purchasePrice']?.toString() ?? json['purchaseCost']?.toString() ?? ''),
      marginPercent: double.tryParse(json['marginPercent']?.toString() ?? ''),
      mrp: double.tryParse(json['mrp']?.toString() ?? descMeta['mrp']?.toString() ?? ''),
      discountPercent: double.tryParse(json['discountPercent']?.toString() ?? descMeta['discountPercent']?.toString() ?? ''),
    );
    return item;
  }

  static String? _clamp(String? value, int maxLen) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.length > maxLen ? trimmed.substring(0, maxLen) : trimmed;
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'productId': productId,
      'serialNumber': serialNumber,
      'name': _clamp(name, 490) ?? 'Equipment Item',
      'sku': _clamp(sku, 95),
      'category': _clamp(category, 195),
      'section': _clamp(section, 195),
      'specification': specification,
      'size': _clamp(size, 95),
      'quantity': quantity,
      'unit': _clamp(unit, 45) ?? 'Pcs',
      'price': price,
      if (mrp != null) 'mrp': mrp,
      if (discountPercent != null) 'discountPercent': discountPercent,
      'purchasePrice': purchasePrice,
      'marginPercent': marginPercent,
      'gstRate': gstRate,
      if (gstText != null) 'gstText': gstText,
      'isGstAdded': isGstAdded,
      'isGstInclusive': isGstInclusive,
      if (gstInclusiveText != null) 'gstInclusiveText': gstInclusiveText,
      'netAmount': netAmount,
      'gstAmount': gstAmount,
      'grossAmount': grossAmount,
      'installationCharge': installationCharge,
      'imageUrl': imageUrl,
      'description': description,
      'hsnCode': _clamp(hsnCode, 45),
    };
  }

  QuotationItem copyWith({
    String? localKey,
    String? id,
    int? productId,
    int? serialNumber,
    String? name,
    String? sku,
    String? category,
    String? section,
    String? specification,
    String? size,
    double? quantity,
    String? unit,
    double? price,
    double? gstRate,
    String? gstText,
    bool? isGstAdded,
    bool? isGstInclusive,
    String? gstInclusiveText,
    double? netAmount,
    double? gstAmount,
    double? grossAmount,
    double? installationCharge,
    String? imageUrl,
    String? description,
    String? hsnCode,
    double? purchasePrice,
    double? marginPercent,
    double? mrp,
    bool clearMrp = false,
    double? discountPercent,
    bool clearDiscount = false,
  }) {
    return QuotationItem(
      localKey: localKey ?? this.localKey,
      id: id ?? this.id,
      productId: productId ?? this.productId,
      serialNumber: serialNumber ?? this.serialNumber,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      category: category ?? this.category,
      section: section ?? this.section,
      specification: specification ?? this.specification,
      size: size ?? this.size,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      price: price ?? this.price,
      gstRate: gstRate ?? this.gstRate,
      gstText: gstText ?? this.gstText,
      isGstAdded: isGstAdded ?? this.isGstAdded,
      isGstInclusive: isGstInclusive ?? this.isGstInclusive,
      gstInclusiveText: gstInclusiveText ?? this.gstInclusiveText,
      netAmount: netAmount ?? this.netAmount,
      gstAmount: gstAmount ?? this.gstAmount,
      grossAmount: grossAmount ?? this.grossAmount,
      installationCharge: installationCharge ?? this.installationCharge,
      imageUrl: imageUrl ?? this.imageUrl,
      description: description ?? this.description,
      hsnCode: hsnCode ?? this.hsnCode,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      marginPercent: marginPercent ?? this.marginPercent,
      mrp: clearMrp ? null : (mrp ?? this.mrp),
      discountPercent: clearDiscount ? null : (discountPercent ?? this.discountPercent),
    );
  }
}


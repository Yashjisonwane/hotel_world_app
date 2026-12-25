class InquiryItem {
  final int? productId;
  final String name;
  final String? sku;
  final String? category;
  final double quantity;
  final String unit;
  final String? size;
  final String? spec;
  final String? imageUrl;

  InquiryItem({
    this.productId,
    required this.name,
    this.sku,
    this.category,
    this.quantity = 1.0,
    this.unit = 'Pcs',
    this.size,
    this.spec,
    this.imageUrl,
  });

  factory InquiryItem.fromJson(Map<String, dynamic> json) {
    return InquiryItem(
      productId: int.tryParse(json['productId']?.toString() ?? ''),
      name: json['name']?.toString() ?? '',
      sku: json['sku']?.toString(),
      category: json['category']?.toString(),
      quantity: double.tryParse(json['quantity']?.toString() ?? '1') ?? 1.0,
      unit: json['unit']?.toString() ?? 'Pcs',
      size: json['size']?.toString(),
      spec: json['spec']?.toString() ?? json['specification']?.toString(),
      imageUrl: json['imageUrl']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (productId != null) 'productId': productId,
      'name': name,
      if (sku != null) 'sku': sku,
      if (category != null) 'category': category,
      'quantity': quantity,
      'unit': unit,
      if (size != null) 'size': size,
      if (spec != null) 'spec': spec,
      if (imageUrl != null) 'imageUrl': imageUrl,
    };
  }
}

class CustomerInquiry {
  final String id;
  final String refId;
  final String customerName;
  final String customerPhone;
  final String? customerCity;
  final String? customerAddress;
  final String? remarks;
  final String status; // NEW, CONTACTED, QUOTED, CLOSED
  final DateTime createdAt;
  final List<InquiryItem> items;

  CustomerInquiry({
    required this.id,
    required this.refId,
    required this.customerName,
    required this.customerPhone,
    this.customerCity,
    this.customerAddress,
    this.remarks,
    this.status = 'NEW',
    required this.createdAt,
    this.items = const [],
  });

  factory CustomerInquiry.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] is List ? (json['items'] as List) : [];
    final items = rawItems
        .whereType<Map>()
        .map((e) => InquiryItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    DateTime parsedCreated;
    try {
      parsedCreated = json['createdAt'] != null
          ? DateTime.parse(json['createdAt'].toString())
          : DateTime.now();
    } catch (_) {
      parsedCreated = DateTime.now();
    }

    return CustomerInquiry(
      id: json['id']?.toString() ?? '',
      refId: json['refId']?.toString() ?? json['id']?.toString() ?? '',
      customerName: json['customerName']?.toString() ?? 'Walk-in Customer',
      customerPhone: json['customerPhone']?.toString() ?? '',
      customerCity: json['customerCity']?.toString(),
      customerAddress: json['customerAddress']?.toString(),
      remarks: json['remarks']?.toString(),
      status: (json['status']?.toString() ?? 'NEW').toUpperCase(),
      createdAt: parsedCreated,
      items: items,
    );
  }
}

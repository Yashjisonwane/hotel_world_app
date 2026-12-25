class Product {
  final int id;
  final String itemCode;
  final String name;
  final String category;
  final double sellingPrice;
  final double? purchasePrice;
  final double? mrp;
  final String unit;
  final double taxRate;
  final String? hsnCode;
  final String? imageUrl;
  final String? description;
  final String? specification;
  final String? size;
  final String? sourceFile;
  final bool inStock;
  final bool showInShowroom;

  Product({
    required this.id,
    required this.itemCode,
    required this.name,
    this.category = 'General',
    this.sellingPrice = 0.0,
    this.purchasePrice,
    this.mrp,
    this.unit = 'Pcs',
    this.taxRate = 18.0,
    this.hsnCode,
    this.imageUrl,
    this.description,
    this.specification,
    this.size,
    this.sourceFile,
    this.inStock = true,
    this.showInShowroom = true,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      itemCode: json['itemCode']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'General',
      sellingPrice: double.tryParse(json['sellingPrice']?.toString() ?? json['sellingRate']?.toString() ?? json['price']?.toString() ?? '0') ?? 0.0,
      purchasePrice: json['purchasePrice'] != null ? double.tryParse(json['purchasePrice'].toString()) : null,
      mrp: json['mrp'] != null ? double.tryParse(json['mrp'].toString()) : null,
      unit: json['unit']?.toString() ?? 'Pcs',
      taxRate: double.tryParse(json['taxRate']?.toString() ?? '18') ?? 18.0,
      hsnCode: json['hsnCode']?.toString(),
      imageUrl: json['imageUrl']?.toString(),
      description: json['description']?.toString(),
      specification: json['specification']?.toString() ?? json['description']?.toString(),
      size: json['size']?.toString(),
      sourceFile: json['sourceFile']?.toString(),
      inStock: json['inStock'] != false,
      showInShowroom: json['showInShowroom'] != false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id > 0) 'id': id,
      'itemCode': itemCode,
      'name': name,
      'category': category,
      'sellingPrice': sellingPrice,
      'purchasePrice': purchasePrice,
      'mrp': mrp,
      'unit': unit,
      'taxRate': taxRate,
      'hsnCode': hsnCode,
      'imageUrl': imageUrl,
      'description': description,
      'specification': specification,
      'size': size,
      'sourceFile': sourceFile,
      'inStock': inStock,
      'showInShowroom': showInShowroom,
    };
  }

  Product copyWith({
    int? id,
    String? itemCode,
    String? name,
    String? category,
    double? sellingPrice,
    double? purchasePrice,
    double? mrp,
    String? unit,
    double? taxRate,
    String? hsnCode,
    String? imageUrl,
    String? description,
    String? specification,
    String? size,
    String? sourceFile,
    bool? inStock,
    bool? showInShowroom,
  }) {
    return Product(
      id: id ?? this.id,
      itemCode: itemCode ?? this.itemCode,
      name: name ?? this.name,
      category: category ?? this.category,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      mrp: mrp ?? this.mrp,
      unit: unit ?? this.unit,
      taxRate: taxRate ?? this.taxRate,
      hsnCode: hsnCode ?? this.hsnCode,
      imageUrl: imageUrl ?? this.imageUrl,
      description: description ?? this.description,
      specification: specification ?? this.specification,
      size: size ?? this.size,
      sourceFile: sourceFile ?? this.sourceFile,
      inStock: inStock ?? this.inStock,
      showInShowroom: showInShowroom ?? this.showInShowroom,
    );
  }
}

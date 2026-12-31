import 'quotation_item.dart';
import 'company_settings.dart';

class Quotation {
  final String id;
  final String quotationNumber;
  final DateTime date;
  final String? customerId;
  final String customerName;
  final String? customerPhone;
  final String? customerEmail;
  final String? customerAddress;
  final String? customerGstin;
  final String presentationMode; // 'STANDARD', 'COMPACT', 'MACHINERY', 'DETAILED'
  final String quotationType; // 'STANDARD', 'MACHINERY'
  final double totalNet;
  final double totalGst;
  final double installationCharges;
  final double deliveryCharges;
  final double packingCharges;
  final double previousCharges;
  final String packingChargeLabel;
  final String deliveryChargeLabel;
  final String previousChargeLabel;
  final double overallDiscount;
  final double finalAmount;
  final String? preparedBy;
  final String? preparedByPhone;
  final String? rateGivenBy;
  final String? rateGivenByPhone;
  final String rateGivenByLabel;
  final String documentTitle; // 'QUOTATION', 'ESTIMATE', 'PROFORMA INVOICE'
  final String? createdById;
  final String? createdByEmail;
  final String status; // 'DRAFT', 'ACTIVE', 'ISSUED', 'ACCEPTED', 'REJECTED'
  final String gstMode; // 'WITH_GST', 'DISPLAY_ONLY', 'WITHOUT_GST'
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<QuotationItem> items;
  final List<StandardTerm> terms;
  final String? bankAccountId;

  bool get hasGst =>
      gstMode == 'WITH_GST' ||
      gstMode == 'DISPLAY_ONLY' ||
      (gstMode != 'WITHOUT_GST' &&
          (totalGst > 0 || items.any((it) => it.isGstAdded && (it.gstAmount > 0 || it.gstRate > 0))));

  bool get showTaxBreakdownCols =>
      gstMode != 'WITHOUT_GST' &&
      (totalGst > 0 || items.any((it) => it.isGstAdded && !it.isGstInclusive && it.gstRate > 0));

  Quotation({
    required this.id,
    required this.quotationNumber,
    required this.date,
    this.customerId,
    this.customerName = 'Walk-in Customer',
    this.customerPhone,
    this.customerEmail,
    this.customerAddress,
    this.customerGstin,
    this.presentationMode = 'STANDARD',
    this.quotationType = 'STANDARD',
    this.totalNet = 0.0,
    this.totalGst = 0.0,
    this.installationCharges = 0.0,
    this.deliveryCharges = 0.0,
    this.packingCharges = 0.0,
    this.previousCharges = 0.0,
    this.packingChargeLabel = 'PACKING CHARGES',
    this.deliveryChargeLabel = 'DELIVERY CHARGES',
    this.previousChargeLabel = 'PREVIOUS CHARGES',
    this.overallDiscount = 0.0,
    this.finalAmount = 0.0,
    this.preparedBy,
    this.preparedByPhone,
    this.rateGivenBy,
    this.rateGivenByPhone,
    this.rateGivenByLabel = 'RATE GIVEN BY:',
    this.documentTitle = 'QUOTATION',
    this.createdById,
    this.createdByEmail,
    this.status = 'ACTIVE',
    this.gstMode = 'WITH_GST',
    this.createdAt,
    this.updatedAt,
    this.items = const [],
    this.terms = const [],
    this.bankAccountId,
  });

  factory Quotation.fromJson(Map<String, dynamic> json) {
    List<QuotationItem> parsedItems = [];
    if (json['items'] != null && json['items'] is List) {
      for (var item in (json['items'] as List)) {
        if (item is Map<String, dynamic>) {
          parsedItems.add(QuotationItem.fromJson(item));
        } else if (item is Map) {
          parsedItems.add(QuotationItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    DateTime parsedDate;
    try {
      parsedDate = json['date'] != null ? DateTime.parse(json['date'].toString()) : DateTime.now();
    } catch (_) {
      parsedDate = DateTime.now();
    }

    final rawTerms = json['terms'] ?? json['standardTerms'];
    final parsedTerms = <StandardTerm>[];
    if (rawTerms is List) {
      for (int i = 0; i < rawTerms.length; i++) {
        final t = rawTerms[i];
        if (t is Map) {
          parsedTerms.add(StandardTerm.fromJson(Map<String, dynamic>.from(t)));
        } else if (t != null) {
          final str = t.toString().replaceFirst(RegExp(r'^\d+\.\s*'), '').trim();
          final isRed = RegExp(r'EXTRA|FREIGHT|CHARGE', caseSensitive: false).hasMatch(str);
          parsedTerms.add(StandardTerm(
            id: 'term-$i',
            text: str.replaceFirst(RegExp(r'^NOTE\s*:\s*', caseSensitive: false), '').trim(),
            color: isRed ? '#ef4444' : '#ffffff',
            hasPrefix: !isRed,
          ));
        }
      }
    }

    return Quotation(
      id: json['id']?.toString() ?? '',
      quotationNumber: json['quotationNumber']?.toString() ?? '',
      date: parsedDate,
      customerId: json['customerId']?.toString(),
      customerName: json['customerName']?.toString() ?? 'Walk-in Customer',
      customerPhone: json['customerPhone']?.toString(),
      customerEmail: json['customerEmail']?.toString(),
      customerAddress: json['customerAddress']?.toString(),
      customerGstin: json['customerGstin']?.toString(),
      presentationMode: json['presentationMode']?.toString() ?? 'STANDARD',
      quotationType: json['quotationType']?.toString() ?? 'STANDARD',
      totalNet: double.tryParse(json['totalNet']?.toString() ?? '0') ?? 0.0,
      totalGst: double.tryParse(json['totalGst']?.toString() ?? '0') ?? 0.0,
      installationCharges: double.tryParse(json['installationCharges']?.toString() ?? '0') ?? 0.0,
      deliveryCharges: double.tryParse(json['deliveryCharges']?.toString() ?? '0') ?? 0.0,
      packingCharges: double.tryParse(json['packingCharges']?.toString() ?? '0') ?? 0.0,
      previousCharges: double.tryParse(json['previousCharges']?.toString() ?? '0') ?? 0.0,
      packingChargeLabel: json['packingChargeLabel']?.toString() ?? 'PACKING CHARGES',
      deliveryChargeLabel: json['deliveryChargeLabel']?.toString() ?? 'DELIVERY CHARGES',
      previousChargeLabel: json['previousChargeLabel']?.toString() ?? 'PREVIOUS CHARGES',
      overallDiscount: double.tryParse(json['overallDiscount']?.toString() ?? '0') ?? 0.0,
      finalAmount: double.tryParse(json['finalAmount']?.toString() ?? '0') ?? 0.0,
      preparedBy: json['preparedBy']?.toString(),
      preparedByPhone: json['preparedByPhone']?.toString(),
      rateGivenBy: json['rateGivenBy']?.toString(),
      rateGivenByPhone: json['rateGivenByPhone']?.toString(),
      rateGivenByLabel: (json['rateGivenByLabel']?.toString().trim().isNotEmpty ?? false)
          ? json['rateGivenByLabel'].toString().trim()
          : 'RATE GIVEN BY:',
      documentTitle: json['documentTitle']?.toString() ?? 'QUOTATION',
      createdById: json['createdById']?.toString(),
      createdByEmail: json['createdByEmail']?.toString(),
      status: json['status']?.toString() ?? 'ACTIVE',
      gstMode: () {
        final explicit = json['gstMode']?.toString();
        if (explicit == 'WITH_GST' || explicit == 'DISPLAY_ONLY' || explicit == 'WITHOUT_GST') {
          if (explicit == 'WITHOUT_GST' && parsedItems.any((it) => it.isGstAdded && it.gstRate > 0)) {
            return 'WITH_GST';
          }
          if (explicit == 'WITHOUT_GST' &&
              (json['quotationType']?.toString() == 'MACHINERY' || parsedItems.any((it) => (it.gstText ?? '').isNotEmpty)) &&
              parsedItems.any((it) => (it.gstText ?? '').isNotEmpty && it.gstRate > 0)) {
            return 'DISPLAY_ONLY';
          }
          return explicit!;
        }
        final hasAmt = (double.tryParse(json['totalGst']?.toString() ?? '0') ?? 0) > 0 ||
            parsedItems.any((it) => it.gstAmount > 0 || it.isGstAdded);
        if (hasAmt) return 'WITH_GST';
        if (parsedItems.any((it) => (it.gstText ?? '').isNotEmpty && it.gstRate > 0)) {
          return 'DISPLAY_ONLY';
        }
        return 'WITHOUT_GST';
      }(),
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
      updatedAt: json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'].toString()) : null,
      items: parsedItems,
      terms: parsedTerms,
      bankAccountId: json['bankAccountId']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'quotationNumber': quotationNumber,
      'date': date.toIso8601String(),
      'customerId': customerId,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'customerEmail': customerEmail,
      'customerAddress': customerAddress,
      'customerGstin': customerGstin,
      'presentationMode': presentationMode,
      'quotationType': quotationType,
      'totalNet': totalNet,
      'totalGst': totalGst,
      'installationCharges': installationCharges,
      'deliveryCharges': deliveryCharges,
      'packingCharges': packingCharges,
      'previousCharges': previousCharges,
      'packingChargeLabel': packingChargeLabel,
      'deliveryChargeLabel': deliveryChargeLabel,
      'previousChargeLabel': previousChargeLabel,
      'overallDiscount': overallDiscount,
      'finalAmount': finalAmount,
      'preparedBy': preparedBy,
      'preparedByPhone': preparedByPhone,
      'rateGivenBy': rateGivenBy,
      'rateGivenByPhone': rateGivenByPhone,
      'rateGivenByLabel': rateGivenByLabel,
      'documentTitle': documentTitle,
      'createdById': createdById,
      'createdByEmail': createdByEmail,
      'status': status,
      'gstMode': gstMode,
      'hasGst': hasGst,
      'gstEnabled': hasGst,
      'showGstColumns': hasGst,
      'items': items.map((e) => e.toJson()).toList(),
      if (terms.isNotEmpty) 'terms': terms.map((t) => t.toJson()).toList(),
      if (bankAccountId != null) 'bankAccountId': bankAccountId,
    };
  }
}


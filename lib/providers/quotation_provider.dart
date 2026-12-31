import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/quotation.dart';
import '../models/quotation_item.dart';
import '../models/customer.dart';
import '../models/product.dart';
import '../models/company_settings.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';

class QuotationProvider extends ChangeNotifier {
  final ApiService _apiService;
  List<Quotation> _quotations = [];
  List<Quotation> _deletedQuotations = [];
  bool _isLoading = false;
  bool _isFetching = false;
  String _selectedStatus = 'ALL';
  String _searchQuery = '';
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;

  // Active quotation state (for creating or editing)
  String? _editingQuotationId;
  String _quotationNumber = '';
  DateTime _quotationDate = DateTime.now();
  String? _customerId;
  String _customerName = 'Walk-in Customer';
  String _customerPhone = '';
  String _customerEmail = '';
  String _customerAddress = '';
  String _customerGstin = '';
  String _presentationMode = 'STANDARD';
  String _quotationType = 'STANDARD'; // 'STANDARD' or 'MACHINERY'
  String _documentTitle = 'QUOTATION';
  String? _preparedBy;
  String? _preparedByPhone;
  String? _rateGivenBy;
  String? _rateGivenByPhone;
  String _rateGivenByLabel = 'RATE GIVEN BY:';
  String _gstMode = 'WITH_GST'; // 'WITH_GST' or 'WITHOUT_GST'

  List<QuotationItem> _items = [];
  double _installationCharges = 0.0;
  double _packingCharges = 0.0;
  double _deliveryCharges = 0.0;
  double _previousCharges = 0.0;
  String _packingChargeLabel = 'PACKING CHARGES';
  String _deliveryChargeLabel = 'DELIVERY CHARGES';
  String _previousChargeLabel = 'PREVIOUS CHARGES';
  double _overallDiscount = 0.0;
  List<StandardTerm> _terms = [];
  String? _bankAccountId;

  QuotationProvider(this._apiService) {
    _loadFromCache();
    fetchQuotations(refresh: true);
  }

  void _loadFromCache() {
    try {
      final raw = StorageService.getString(StorageService.cacheQuotationsKey);
      if (raw != null && raw.isNotEmpty) {
        final List list = jsonDecode(raw);
        _quotations = list.map((item) => Quotation.fromJson(Map<String, dynamic>.from(item))).toList();
        _totalCount = _quotations.length;
      }
    } catch (_) {}
  }

  // Getters
  List<Quotation> get quotations => _quotations;
  List<Quotation> get deletedQuotations => _deletedQuotations;
  bool get isLoading => _isLoading;
  String get selectedStatus => _selectedStatus;
  int get totalCount => _totalCount;
  int get totalPages => _totalPages;

  void addItem(QuotationItem item) {
    _items.add(item);
    _reindexItems();
    notifyListeners();
  }

  void addItems(List<QuotationItem> newItems) {
    for (var it in newItems) {
      it.recalculate(overrideGstAdded: _gstMode == 'WITH_GST');
      _items.add(it);
    }
    _reindexItems();
    notifyListeners();
  }

  void insertItemsAfter(int index, List<QuotationItem> newItems) {
    int insertAt = index + 1;
    for (var it in newItems) {
      it.recalculate(overrideGstAdded: _gstMode == 'WITH_GST');
      if (insertAt <= _items.length) {
        _items.insert(insertAt, it);
        insertAt++;
      } else {
        _items.add(it);
      }
    }
    _reindexItems();
    notifyListeners();
  }

  void replaceItemsIfSingleBlank(List<QuotationItem> newItems) {
    if (newItems.isEmpty) return;
    final prepared = newItems.map((it) {
      final copy = it.copyWith(localKey: QuotationItem.generateLocalKey());
      copy.recalculate(overrideGstAdded: _gstMode == 'WITH_GST');
      return copy;
    }).toList();
    if (_items.isEmpty || (_items.length == 1 && _items[0].name.trim().isEmpty)) {
      _items = prepared;
    } else {
      _items = [..._items, ...prepared];
    }
    _reindexItems();
    notifyListeners();
  }

  void _reindexItems() {
    _items = [
      for (int i = 0; i < _items.length; i++)
        _items[i].copyWith(serialNumber: i + 1),
    ];
  }

  bool isValidSaveItem(QuotationItem it) {
    return it.name.trim().isNotEmpty ||
        it.price > 0 ||
        (it.specification != null && it.specification!.trim().isNotEmpty) ||
        it.installationCharge > 0;
  }

  List<QuotationItem> get validSaveItems => _items.where(isValidSaveItem).toList();

  String _generateNextQuotationNumber({String prefix = 'HW/26-27/'}) {
    final cleanPrefix = prefix.trim().isEmpty ? 'HW/26-27/' : prefix.trim();
    int maxSeq = 0;
    for (final q in _quotations) {
      final qNum = q.quotationNumber.trim();
      if (qNum.isEmpty) continue;
      if (qNum.startsWith(cleanPrefix)) {
        final rem = qNum.substring(cleanPrefix.length).replaceAll(RegExp(r'[^0-9]'), '');
        final parsed = int.tryParse(rem);
        if (parsed != null && parsed > maxSeq) maxSeq = parsed;
      } else {
        final match = RegExp(r'(\d+)$').firstMatch(qNum);
        if (match != null) {
          final parsed = int.tryParse(match.group(1)!);
          if (parsed != null && parsed > maxSeq) maxSeq = parsed;
        }
      }
    }
    final nextNum = maxSeq > 0 ? maxSeq + 1 : (_quotations.length + 1);
    return '$cleanPrefix${nextNum.toString().padLeft(4, '0')}';
  }

  // Active Quotation Getters
  String? get editingQuotationId => _editingQuotationId;
  String get quotationNumber => _quotationNumber;
  DateTime get quotationDate => _quotationDate;
  String? get customerId => _customerId;
  String get customerName => _customerName;
  String get customerPhone => _customerPhone;
  String get customerEmail => _customerEmail;
  String get customerAddress => _customerAddress;
  String get customerGstin => _customerGstin;
  String get presentationMode => _presentationMode;
  String get quotationType => _quotationType;
  String get documentTitle => _documentTitle;
  String? get preparedBy => _preparedBy;
  String? get preparedByPhone => _preparedByPhone;
  String? get rateGivenBy => _rateGivenBy;
  String? get rateGivenByPhone => _rateGivenByPhone;
  String get rateGivenByLabel => _rateGivenByLabel;
  String get gstMode => _gstMode;

  List<QuotationItem> get items => _items;
  double get packingCharges => _packingCharges;
  double get deliveryCharges => _deliveryCharges;
  double get previousCharges => _previousCharges;
  String get packingChargeLabel => _packingChargeLabel;
  String get deliveryChargeLabel => _deliveryChargeLabel;
  String get previousChargeLabel => _previousChargeLabel;
  double get overallDiscount => _overallDiscount;
  List<StandardTerm> get terms => _terms;
  String? get bankAccountId => _bankAccountId;

  // Calculations
  double get totalNetAmt {
    return _items.fold(0.0, (sum, it) => sum + it.netAmount);
  }

  double get totalGstAmt {
    return _items.fold(0.0, (sum, it) => sum + it.gstAmount);
  }

  double get quotationInstallationCharges => _installationCharges;

  double get totalInstallationAmt {
    return _items.fold(0.0, (sum, it) => sum + it.installationCharge) + _installationCharges;
  }

  double get totalGrossAmt {
    final sub = totalNetAmt + totalGstAmt + totalInstallationAmt + _packingCharges + _deliveryCharges + _previousCharges;
    return double.parse(sub.toStringAsFixed(2));
  }

  double get finalAmount {
    final net = totalGrossAmt - _overallDiscount;
    return net > 0 ? net.roundToDouble() : 0.0;
  }

  // ---------------- QUOTATION LIST METHODS ----------------
  Future<void> fetchQuotations({bool refresh = false}) async {
    if (_isFetching) return;
    _isFetching = true;

    if (refresh) {
      _currentPage = 1;
      if (_searchQuery.isNotEmpty) {
        _quotations = [];
      }
    }
    if (_quotations.isEmpty) {
      _isLoading = true;
      notifyListeners();
    }

    try {
      // Auto-sync any unsynced offline LOCAL- quotations before refreshing from server
      if (refresh) {
        final localPending = _quotations.where((q) => q.id.startsWith('LOCAL-')).toList();
        for (final localQ in localPending) {
          try {
            final payload = <String, dynamic>{
              'quotationNumber': localQ.quotationNumber,
              'date': localQ.date.toIso8601String(),
              'customerId': localQ.customerId,
              'customerName': localQ.customerName,
              'customerPhone': localQ.customerPhone,
              'customerEmail': localQ.customerEmail,
              'customerAddress': localQ.customerAddress,
              'customerGstin': localQ.customerGstin,
              'presentationMode': localQ.presentationMode,
              'quotationType': localQ.quotationType,
              'documentTitle': localQ.documentTitle,
              'preparedBy': localQ.preparedBy,
              'preparedByPhone': localQ.preparedByPhone,
              'rateGivenBy': localQ.rateGivenBy,
              'rateGivenByPhone': localQ.rateGivenByPhone,
              'rateGivenByLabel': localQ.rateGivenByLabel,
              'totalNet': localQ.totalNet,
              'totalGst': localQ.totalGst,
              'installationCharges': localQ.installationCharges,
              'deliveryCharges': localQ.deliveryCharges,
              'packingCharges': localQ.packingCharges,
              'previousCharges': localQ.previousCharges,
              'packingChargeLabel': localQ.packingChargeLabel,
              'deliveryChargeLabel': localQ.deliveryChargeLabel,
              'previousChargeLabel': localQ.previousChargeLabel,
              'overallDiscount': localQ.overallDiscount,
              'finalAmount': localQ.finalAmount,
              'status': localQ.status,
              'gstMode': localQ.gstMode,
              'hasGst': localQ.gstMode != 'WITHOUT_GST',
              'gstEnabled': localQ.gstMode != 'WITHOUT_GST',
              'showGstColumns': localQ.gstMode != 'WITHOUT_GST',
              'items': localQ.items.map((it) => it.toJson()).toList(),
              if (localQ.terms.isNotEmpty) 'terms': localQ.terms.map((t) => t.toJson()).toList(),
              if (localQ.bankAccountId != null) 'bankAccountId': localQ.bankAccountId,
            };
            final synced = await _apiService.saveQuotation(payload);
            final idx = _quotations.indexWhere((q) => q.id == localQ.id);
            if (idx != -1) {
              _quotations[idx] = synced;
            }
          } catch (_) {
            // Still offline; preserve locally below
          }
        }
      }

      final res = await _apiService.getQuotations(
        page: _currentPage,
        limit: 100,
        search: _searchQuery,
        status: _selectedStatus,
      );
      final List<Quotation> loaded = res['quotations'] as List<Quotation>;
      if (refresh || _currentPage <= 1) {
        final serverNums = loaded.map((q) => q.quotationNumber).toSet();
        final serverIds = loaded.map((q) => q.id).toSet();
        final stillUnsynced = _quotations
            .where((q) => q.id.startsWith('LOCAL-') && !serverNums.contains(q.quotationNumber) && !serverIds.contains(q.id))
            .toList();
        final seenIds = <String>{};
        final seenNums = <String>{};
        final merged = <Quotation>[];
        for (final q in [...stillUnsynced, ...loaded]) {
          if (seenIds.contains(q.id)) continue;
          if (q.quotationNumber.trim().isNotEmpty && seenNums.contains(q.quotationNumber.trim())) continue;
          seenIds.add(q.id);
          if (q.quotationNumber.trim().isNotEmpty) seenNums.add(q.quotationNumber.trim());
          merged.add(q);
        }
        _quotations = merged;
        if (_searchQuery.isEmpty && _selectedStatus == 'ALL') {
          StorageService.setString(
            StorageService.cacheQuotationsKey,
            jsonEncode(_quotations.map((q) => q.toJson()).toList()),
          );
        }
      } else {
        final existingIds = _quotations.map((q) => q.id).toSet();
        final existingNums = _quotations.map((q) => q.quotationNumber.trim()).where((s) => s.isNotEmpty).toSet();
        final fresh = loaded.where((q) => !existingIds.contains(q.id) && !existingNums.contains(q.quotationNumber.trim())).toList();
        if (fresh.isNotEmpty) {
          _quotations = [..._quotations, ...fresh];
        }
      }
      _totalCount = res['total'] ?? _quotations.length;
      _totalPages = res['totalPages'] ?? 1;
    } catch (_) {}

    _isFetching = false;
    _isLoading = false;
    notifyListeners();
  }

  Future<void> setStatusFilter(String status) async {
    _selectedStatus = status;
    await fetchQuotations(refresh: true);
  }

  Future<void> search(String query) async {
    _searchQuery = query;
    await fetchQuotations(refresh: true);
  }

  Future<void> fetchDeletedQuotations() async {
    try {
      final res = await _apiService.getQuotations(page: 1, limit: 150, status: 'DELETED');
      _deletedQuotations = (res['quotations'] as List<Quotation>);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> deleteQuotation(String id) async {
    try {
      final targetIdx = _quotations.indexWhere((q) => q.id == id || q.quotationNumber == id);
      final target = targetIdx != -1 ? _quotations[targetIdx] : null;
      await _apiService.deleteQuotation(id);
      _quotations.removeWhere((q) => q.id == id || q.quotationNumber == id);
      if (target != null && !_deletedQuotations.any((d) => d.id == target.id)) {
        _deletedQuotations.insert(0, target);
      }
      _totalCount = (_totalCount > 0) ? _totalCount - 1 : 0;
      StorageService.setString(
        StorageService.cacheQuotationsKey,
        jsonEncode(_quotations.map((q) => q.toJson()).toList()),
      );
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> restoreQuotation(String id) async {
    try {
      final restored = await _apiService.restoreQuotation(id);
      _deletedQuotations.removeWhere((q) => q.id == id || q.quotationNumber == id);
      if (restored != null) {
        _quotations.removeWhere((q) => q.id == restored.id);
        _quotations.insert(0, restored);
        _totalCount = _quotations.length;
        StorageService.setString(
          StorageService.cacheQuotationsKey,
          jsonEncode(_quotations.map((q) => q.toJson()).toList()),
        );
      } else {
        await fetchQuotations(refresh: true);
      }
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> permanentDeleteQuotation(String id) async {
    try {
      await _apiService.deleteQuotation(id, permanent: true);
      _deletedQuotations.removeWhere((q) => q.id == id || q.quotationNumber == id);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------------- CREATE / EDIT QUOTATION LOGIC ----------------
  void initNewQuotation({String prefix = 'HW/26-27/'}) {
    _editingQuotationId = null;
    _quotationNumber = _generateNextQuotationNumber(prefix: prefix);
    _quotationDate = DateTime.now();
    _customerId = null;
    _customerName = 'Walk-in Customer';
    _customerPhone = '';
    _customerEmail = '';
    _customerAddress = '';
    _customerGstin = '';
    _presentationMode = 'STANDARD';
    _quotationType = 'STANDARD';
    _documentTitle = 'QUOTATION';
    _preparedBy = null;
    _preparedByPhone = null;
    _rateGivenBy = null;
    _rateGivenByPhone = null;
    _rateGivenByLabel = 'RATE GIVEN BY:';
    _gstMode = 'WITH_GST';
    _items = [];
    _installationCharges = 0.0;
    _packingCharges = 0.0;
    _deliveryCharges = 0.0;
    _previousCharges = 0.0;
    _packingChargeLabel = 'PACKING CHARGES';
    _deliveryChargeLabel = 'DELIVERY CHARGES';
    _previousChargeLabel = 'PREVIOUS CHARGES';
    _overallDiscount = 0.0;
    _terms = [];
    _bankAccountId = null;

    // Pre-populate Row 1 (Ready to use immediately without clicking modals!)
    final firstRow = QuotationItem(
      serialNumber: 1,
      name: '',
      quantity: 1,
      unit: 'Pcs',
      price: 0.0,
      gstRate: 18.0,
      isGstAdded: true,
      section: null,
    );
    firstRow.recalculate();
    _items = [firstRow];

    notifyListeners();
    syncNextQuotationNumber(prefix: prefix);
  }

  Future<void> syncNextQuotationNumber({String prefix = 'HW/26-27/'}) async {
    final nextNum = await _apiService.fetchNextQuotationNumber(prefix: prefix);
    if (nextNum != null && nextNum.isNotEmpty && _editingQuotationId == null) {
      _quotationNumber = nextNum;
      notifyListeners();
    }
  }

  void loadQuotationForEdit(Quotation q) {
    _editingQuotationId = q.id;
    _quotationNumber = q.quotationNumber;
    _quotationDate = DateTime.now(); // Always set to current date when editing as requested
    _customerId = q.customerId;
    _customerName = q.customerName;
    _customerPhone = q.customerPhone ?? '';
    _customerEmail = q.customerEmail ?? '';
    _customerAddress = q.customerAddress ?? '';
    _customerGstin = q.customerGstin ?? '';
    _presentationMode = q.presentationMode;
    _quotationType = q.quotationType;
    _documentTitle = q.documentTitle;
    _preparedBy = q.preparedBy;
    _preparedByPhone = q.preparedByPhone;
    _rateGivenBy = q.rateGivenBy;
    _rateGivenByPhone = q.rateGivenByPhone;
    _rateGivenByLabel = q.rateGivenByLabel;
    final loadedItemsInst = q.items.fold(0.0, (s, it) => s + it.installationCharge);
    _installationCharges = (q.installationCharges - loadedItemsInst) > 0
        ? (q.installationCharges - loadedItemsInst)
        : 0.0;
    _packingCharges = q.packingCharges;
    _deliveryCharges = q.deliveryCharges;
    _previousCharges = q.previousCharges;
    _packingChargeLabel = q.packingChargeLabel;
    _deliveryChargeLabel = q.deliveryChargeLabel;
    _previousChargeLabel = q.previousChargeLabel;
    _overallDiscount = q.overallDiscount;
    _terms = q.terms.map((t) => StandardTerm(id: t.id, text: t.text, color: t.color, hasPrefix: t.hasPrefix)).toList();
    _bankAccountId = q.bankAccountId ?? BankAccount.detectSelectedBankId(_terms, BankAccount.defaultAccounts());

    // Correctly resolve gstMode FIRST before mapping/recalculating items!
    final isMach = q.quotationType == 'MACHINERY';
    final hasAddedItem = q.items.any((it) => it.isGstAdded && (it.gstAmount > 0 || it.gstRate > 0));
    final hasQuoteGst = q.gstMode == 'WITH_GST' || q.totalGst > 0 || hasAddedItem;
    if (hasQuoteGst) {
      _gstMode = 'WITH_GST';
    } else if (q.gstMode == 'DISPLAY_ONLY' || (isMach && q.gstMode != 'WITHOUT_GST' && q.items.any((it) => it.gstRate > 0))) {
      _gstMode = 'DISPLAY_ONLY';
    } else {
      _gstMode = 'WITHOUT_GST';
    }

    _items = q.items.map((it) {
      final copy = it.copyWith();
      if (_gstMode == 'WITHOUT_GST') {
        copy.isGstAdded = false;
        if (!copy.isGstInclusive) copy.gstRate = 0.0;
        copy.gstAmount = 0.0;
      }
      copy.recalculate(overrideGstAdded: _gstMode == 'WITHOUT_GST' ? false : copy.isGstAdded);
      return copy;
    }).toList();

    notifyListeners();
  }

  void setCustomer(Customer customer) {
    _customerId = customer.id;
    _customerName = customer.companyName;
    _customerPhone = customer.phone ?? '';
    _customerEmail = customer.email ?? '';
    _customerAddress = customer.billingAddress ?? '';
    _customerGstin = customer.gstin ?? '';
    notifyListeners();
  }

  void setCustomerDetails({
    required String name,
    String? phone,
    String? email,
    String? address,
    String? gstin,
  }) {
    _customerName = name;
    if (phone != null) _customerPhone = phone;
    if (email != null) _customerEmail = email;
    if (address != null) _customerAddress = address;
    if (gstin != null) _customerGstin = gstin;
    notifyListeners();
  }

  void toggleQuotationType() {
    _quotationType = _quotationType == 'MACHINERY' ? 'STANDARD' : 'MACHINERY';
    if (_quotationType != 'MACHINERY' && _gstMode == 'DISPLAY_ONLY') {
      setGstMode('WITH_GST');
      return;
    }
    notifyListeners();
  }

  void togglePresentationMode() {
    _presentationMode = _presentationMode == 'PHOTO' ? 'STANDARD' : 'PHOTO';
    notifyListeners();
  }

  void setPresentationMode(String mode) {
    _presentationMode = mode;
    notifyListeners();
  }

  void selectProductForItem(int index, Product prod) {
    if (index >= 0 && index < _items.length) {
      final prev = _items[index];
      final specResolved = (prod.specification != null && prod.specification!.isNotEmpty)
          ? prod.specification
          : ((prod.description != null && prod.description!.isNotEmpty) ? prod.description : prev.specification);
      final updated = prev.copyWith(
        productId: prod.id,
        name: prod.name,
        sku: prod.itemCode,
        category: prod.category,
        unit: prod.unit.isNotEmpty ? prod.unit : prev.unit,
        price: prod.sellingPrice > 0 ? prod.sellingPrice : prev.price,
        gstRate: _gstMode == 'WITHOUT_GST' ? 0.0 : prod.taxRate,
        imageUrl: (prod.imageUrl != null && prod.imageUrl!.isNotEmpty) ? prod.imageUrl : prev.imageUrl,
        specification: specResolved,
        size: (prod.size != null && prod.size!.isNotEmpty) ? prod.size : prev.size,
      );
      updated.recalculate();
      _items = [
        for (int i = 0; i < _items.length; i++)
          if (i == index) updated else _items[i],
      ];
      notifyListeners();
    }
  }

  void setQuotationMeta({
    String? quotationNumber,
    DateTime? date,
    String? documentTitle,
    String? presentationMode,
    String? quotationType,
    String? preparedBy,
    String? preparedByPhone,
    String? rateGivenBy,
    String? rateGivenByPhone,
    String? rateGivenByLabel,
  }) {
    if (quotationNumber != null) _quotationNumber = quotationNumber;
    if (date != null) _quotationDate = date;
    if (documentTitle != null) _documentTitle = documentTitle;
    if (presentationMode != null) _presentationMode = presentationMode;
    if (quotationType != null) _quotationType = quotationType;
    if (preparedBy != null) _preparedBy = preparedBy;
    if (preparedByPhone != null) _preparedByPhone = preparedByPhone;
    if (rateGivenBy != null) _rateGivenBy = rateGivenBy;
    if (rateGivenByPhone != null) _rateGivenByPhone = rateGivenByPhone;
    if (rateGivenByLabel != null) _rateGivenByLabel = rateGivenByLabel;
    notifyListeners();
  }

  void setGstMode(String mode) {
    _gstMode = mode;
    final shouldAdd = mode == 'WITH_GST';
    final isDisplayOnly = mode == 'DISPLAY_ONLY';
    _items = _items.map((it) {
      if (isDisplayOnly) {
        final copy = it.copyWith(
          isGstAdded: false,
          gstRate: (it.gstRate == 0 && !it.isGstInclusive) ? 18.0 : it.gstRate,
          gstAmount: 0.0,
        );
        copy.recalculate(overrideGstAdded: false);
        return copy;
      } else if (!shouldAdd) {
        final copy = it.copyWith(
          isGstAdded: false,
          gstRate: !it.isGstInclusive ? 0.0 : it.gstRate,
          gstAmount: 0.0,
        );
        copy.recalculate(overrideGstAdded: false);
        return copy;
      } else {
        final nextRate = it.gstRate == 0 ? 18.0 : it.gstRate;
        final copy = it.copyWith(
          gstRate: nextRate,
          isGstAdded: !it.isGstInclusive,
        );
        copy.recalculate(overrideGstAdded: !it.isGstInclusive);
        return copy;
      }
    }).toList();
    notifyListeners();
  }

  void addProductToItems(Product product) {
    final newItem = QuotationItem(
      productId: product.id,
      serialNumber: _items.length + 1,
      name: product.name,
      sku: product.itemCode,
      category: product.category,
      unit: product.unit,
      price: product.sellingPrice,
      gstRate: product.taxRate,
      isGstAdded: _gstMode == 'WITH_GST',
      imageUrl: product.imageUrl,
      description: product.description,
      hsnCode: product.hsnCode,
    );
    newItem.recalculate();
    _items.add(newItem);
    notifyListeners();
  }

  void addCustomItem({
    required String name,
    double quantity = 1.0,
    String unit = 'Pcs',
    double price = 0.0,
    double gstRate = 18.0,
    String? specification,
    String? size,
    double installationCharge = 0.0,
    String? imageUrl,
    String? section,
  }) {
    final newItem = QuotationItem(
      serialNumber: _items.length + 1,
      name: name,
      quantity: quantity,
      unit: unit,
      price: price,
      gstRate: gstRate,
      isGstAdded: _gstMode == 'WITH_GST',
      specification: specification,
      size: size,
      installationCharge: installationCharge,
      imageUrl: imageUrl,
      section: section,
    );
    newItem.recalculate();
    _items.add(newItem);
    notifyListeners();
  }

  void addNewBlankRow({String? section}) {
    final resolvedSec = section ??
        (_items.isNotEmpty
            ? _items.reversed
                .map((it) => (it.section ?? '').trim())
                .firstWhere((s) => s.isNotEmpty, orElse: () => '')
            : '');
    final newItem = QuotationItem(
      serialNumber: _items.length + 1,
      name: '',
      quantity: 1.0,
      unit: 'Pcs',
      price: 0.0,
      gstRate: _gstMode != 'WITHOUT_GST' ? 18.0 : 0.0,
      isGstAdded: _gstMode == 'WITH_GST',
      section: resolvedSec.isNotEmpty ? resolvedSec : null,
    );
    newItem.recalculate();
    _items.add(newItem);
    notifyListeners();
  }

  void insertBlankRowAfter(int index) {
    if (index < 0 || index >= _items.length) {
      addNewBlankRow();
      return;
    }
    final ref = _items[index];
    final refSec = (ref.section ?? '').trim();
    final newItem = QuotationItem(
      serialNumber: index + 2,
      name: '',
      quantity: 1.0,
      unit: 'Pcs',
      price: 0.0,
      gstRate: _gstMode != 'WITHOUT_GST' ? 18.0 : 0.0,
      isGstAdded: _gstMode == 'WITH_GST',
      section: refSec.isNotEmpty ? refSec : null,
    );
    newItem.recalculate();
    _items.insert(index + 1, newItem);
    _reindexItems();
    notifyListeners();
  }

  void moveItem(int index, int direction, {bool respectSections = false}) {
    if (index < 0 || index >= _items.length) return;
    int targetIdx = index + direction;
    if (respectSections) {
      final curSec = (_items[index].section ?? '').trim().toUpperCase();
      targetIdx = -1;
      for (int i = index + direction; i >= 0 && i < _items.length; i += direction) {
        if ((_items[i].section ?? '').trim().toUpperCase() == curSec) {
          targetIdx = i;
          break;
        }
      }
    }
    if (targetIdx < 0 || targetIdx >= _items.length) return;
    final next = [..._items];
    final tmp = next[index];
    next[index] = next[targetIdx];
    next[targetIdx] = tmp;
    _items = next;
    _reindexItems();
    notifyListeners();
  }

  void clearAllSections() {
    _items = _items
        .map((it) => QuotationItem(
              localKey: it.localKey,
              id: it.id,
              productId: it.productId,
              serialNumber: it.serialNumber,
              name: it.name,
              sku: it.sku,
              category: it.category,
              section: null,
              specification: it.specification,
              size: it.size,
              quantity: it.quantity,
              unit: it.unit,
              price: it.price,
              gstRate: it.gstRate,
              gstText: it.gstText,
              isGstAdded: it.isGstAdded,
              isGstInclusive: it.isGstInclusive,
              gstInclusiveText: it.gstInclusiveText,
              netAmount: it.netAmount,
              gstAmount: it.gstAmount,
              grossAmount: it.grossAmount,
              installationCharge: it.installationCharge,
              imageUrl: it.imageUrl,
              description: it.description,
              hsnCode: it.hsnCode,
              purchasePrice: it.purchasePrice,
              marginPercent: it.marginPercent,
              mrp: it.mrp,
              discountPercent: it.discountPercent,
            ))
        .toList();
    notifyListeners();
  }

  List<String> get machinerySections {
    final list = <String>[];
    for (var it in _items) {
      if (it.section != null && it.section!.trim().isNotEmpty) {
        final s = it.section!.trim().toUpperCase();
        if (!list.contains(s)) list.add(s);
      }
    }
    return list;
  }

  void renameSection(String oldName, String newName) {
    final target = newName.trim().toUpperCase();
    _items = _items.map((it) {
      final current = (it.section != null && it.section!.trim().isNotEmpty)
          ? it.section!.trim().toUpperCase()
          : '';
      if (current == oldName.toUpperCase()) {
        return QuotationItem(
          localKey: it.localKey,
          id: it.id,
          productId: it.productId,
          serialNumber: it.serialNumber,
          name: it.name,
          sku: it.sku,
          category: it.category,
          section: target.isNotEmpty ? target : null,
          specification: it.specification,
          size: it.size,
          quantity: it.quantity,
          unit: it.unit,
          price: it.price,
          gstRate: it.gstRate,
          gstText: it.gstText,
          isGstAdded: it.isGstAdded,
          isGstInclusive: it.isGstInclusive,
          gstInclusiveText: it.gstInclusiveText,
          netAmount: it.netAmount,
          gstAmount: it.gstAmount,
          grossAmount: it.grossAmount,
          installationCharge: it.installationCharge,
          imageUrl: it.imageUrl,
          description: it.description,
          hsnCode: it.hsnCode,
          purchasePrice: it.purchasePrice,
          marginPercent: it.marginPercent,
          mrp: it.mrp,
          discountPercent: it.discountPercent,
        );
      }
      return it;
    }).toList();
    notifyListeners();
  }

  void deleteSection(String sectionName) {
    final target = sectionName.trim().toUpperCase();
    _items = _items.map((it) {
      if ((it.section ?? '').trim().toUpperCase() == target) {
        return QuotationItem(
          localKey: it.localKey,
          id: it.id,
          productId: it.productId,
          serialNumber: it.serialNumber,
          name: it.name,
          sku: it.sku,
          category: it.category,
          section: null,
          specification: it.specification,
          size: it.size,
          quantity: it.quantity,
          unit: it.unit,
          price: it.price,
          gstRate: it.gstRate,
          gstText: it.gstText,
          isGstAdded: it.isGstAdded,
          isGstInclusive: it.isGstInclusive,
          gstInclusiveText: it.gstInclusiveText,
          netAmount: it.netAmount,
          gstAmount: it.gstAmount,
          grossAmount: it.grossAmount,
          installationCharge: it.installationCharge,
          imageUrl: it.imageUrl,
          description: it.description,
          hsnCode: it.hsnCode,
          purchasePrice: it.purchasePrice,
          marginPercent: it.marginPercent,
          mrp: it.mrp,
          discountPercent: it.discountPercent,
        );
      }
      return it;
    }).toList();
    notifyListeners();
  }

  void addSection(String sectionName) {
    addNewBlankRow(section: sectionName.trim().toUpperCase());
  }

  void updateItem(int index, QuotationItem updated) {
    if (index >= 0 && index < _items.length) {
      final nextItem = updated.copyWith(serialNumber: index + 1);
      nextItem.recalculate();
      _items = [
        for (int i = 0; i < _items.length; i++)
          if (i == index) nextItem else _items[i],
      ];
      notifyListeners();
    }
  }

  void removeItem(int index) {
    if (index >= 0 && index < _items.length) {
      _items = [
        for (int i = 0; i < _items.length; i++)
          if (i != index) _items[i],
      ];
      _reindexItems();
      notifyListeners();
    }
  }

  void setAdditionalCharges({
    double? packing,
    double? delivery,
    double? previous,
    double? installation,
    String? packingLabel,
    String? deliveryLabel,
    String? previousLabel,
    double? discount,
  }) {
    if (packing != null) _packingCharges = packing;
    if (delivery != null) _deliveryCharges = delivery;
    if (previous != null) _previousCharges = previous;
    if (installation != null) _installationCharges = installation;
    if (packingLabel != null) _packingChargeLabel = packingLabel;
    if (deliveryLabel != null) _deliveryChargeLabel = deliveryLabel;
    if (previousLabel != null) _previousChargeLabel = previousLabel;
    if (discount != null) _overallDiscount = discount;
    notifyListeners();
  }

  void initTermsIfEmpty(List<StandardTerm> defaults) {
    if (_terms.isEmpty && defaults.isNotEmpty) {
      _terms = defaults.map((t) => StandardTerm(id: t.id, text: t.text, color: t.color, hasPrefix: t.hasPrefix)).toList();
      _bankAccountId = BankAccount.detectSelectedBankId(_terms, BankAccount.defaultAccounts(), _bankAccountId);
    }
  }

  void toggleBankDetails(List<BankAccount> accounts) {
    final bankList = accounts.isNotEmpty ? accounts : BankAccount.defaultAccounts();
    final activeId = BankAccount.detectSelectedBankId(_terms, bankList, _bankAccountId);
    if (activeId != null) {
      _terms = BankAccount.applyBankToTerms(_terms, null);
      _bankAccountId = null;
    } else if (bankList.isNotEmpty) {
      _terms = BankAccount.applyBankToTerms(_terms, bankList.first);
      _bankAccountId = bankList.first.id;
    }
    notifyListeners();
  }

  void selectBankAccount(BankAccount bank) {
    _terms = BankAccount.applyBankToTerms(_terms, bank);
    _bankAccountId = bank.id;
    notifyListeners();
  }

  void addCustomTerm() {
    _terms = [
      ..._terms,
      StandardTerm(
        id: 'term-${DateTime.now().millisecondsSinceEpoch}-${_terms.length + 1}',
        text: 'NEW NOTE / CONDITION',
        color: '#ffffff',
        hasPrefix: true,
      ),
    ];
    notifyListeners();
  }

  void updateTermText(int index, String newText) {
    if (index < 0 || index >= _terms.length) return;
    final t = _terms[index];
    _terms[index] = StandardTerm(id: t.id, text: newText, color: t.color, hasPrefix: t.hasPrefix);
    notifyListeners();
  }

  void toggleTermPrefix(int index) {
    if (index < 0 || index >= _terms.length) return;
    final t = _terms[index];
    _terms[index] = StandardTerm(id: t.id, text: t.text, color: t.color, hasPrefix: !t.hasPrefix);
    notifyListeners();
  }

  void cycleTermColor(int index) {
    if (index < 0 || index >= _terms.length) return;
    final t = _terms[index];
    final cur = t.color.toLowerCase();
    final nextColor = cur == '#ffffff' ? '#E5A93C' : (cur == '#e5a93c' ? '#ef4444' : '#ffffff');
    _terms[index] = StandardTerm(id: t.id, text: t.text, color: nextColor, hasPrefix: t.hasPrefix);
    notifyListeners();
  }

  void deleteTerm(int index) {
    if (index < 0 || index >= _terms.length) return;
    _terms.removeAt(index);
    _bankAccountId = BankAccount.detectSelectedBankId(_terms, BankAccount.defaultAccounts());
    notifyListeners();
  }

  void resetTermsToDefault(List<StandardTerm> defaults) {
    _terms = defaults.map((t) => StandardTerm(id: t.id, text: t.text, color: t.color, hasPrefix: t.hasPrefix)).toList();
    _bankAccountId = BankAccount.detectSelectedBankId(_terms, BankAccount.defaultAccounts());
    notifyListeners();
  }

  /// Builds a complete in-memory Quotation model from active screen state
  Quotation buildCurrentQuotation() {
    final filtered = validSaveItems;
    final cleanItems = [
      for (int i = 0; i < filtered.length; i++)
        filtered[i].copyWith(serialNumber: i + 1),
    ];
    return Quotation(
      id: _editingQuotationId ?? 'LOCAL-${DateTime.now().millisecondsSinceEpoch}',
      quotationNumber: _quotationNumber,
      date: _quotationDate,
      customerId: _customerId,
      customerName: _customerName.trim().isEmpty ? 'Walk-in Customer' : _customerName.trim(),
      customerPhone: _customerPhone,
      customerEmail: _customerEmail,
      customerAddress: _customerAddress,
      customerGstin: _customerGstin,
      presentationMode: _presentationMode,
      quotationType: _quotationType,
      documentTitle: _documentTitle,
      preparedBy: _preparedBy,
      preparedByPhone: _preparedByPhone,
      rateGivenBy: _rateGivenBy,
      rateGivenByPhone: _rateGivenByPhone,
      rateGivenByLabel: _rateGivenByLabel,
      totalNet: totalNetAmt,
      totalGst: totalGstAmt,
      installationCharges: totalInstallationAmt,
      deliveryCharges: _deliveryCharges,
      packingCharges: _packingCharges,
      previousCharges: _previousCharges,
      packingChargeLabel: _packingChargeLabel,
      deliveryChargeLabel: _deliveryChargeLabel,
      previousChargeLabel: _previousChargeLabel,
      overallDiscount: _overallDiscount,
      finalAmount: finalAmount,
      status: 'ACTIVE',
      gstMode: _gstMode,
      items: cleanItems,
      terms: List<StandardTerm>.from(_terms),
      bankAccountId: _bankAccountId,
    );
  }

  /// Duplicates an existing quotation with a new quote number & date
  void duplicateQuotation(String quoteId, {String prefix = 'HW/26-27/'}) {
    final matchIdx = _quotations.indexWhere((q) => q.id == quoteId);
    if (matchIdx == -1) return;
    final original = _quotations[matchIdx];
    _editingQuotationId = null;
    _quotationNumber = _generateNextQuotationNumber(prefix: prefix);
    _quotationDate = DateTime.now();
    _customerId = original.customerId;
    _customerName = original.customerName;
    _customerPhone = original.customerPhone ?? '';
    _customerEmail = original.customerEmail ?? '';
    _customerAddress = original.customerAddress ?? '';
    _customerGstin = original.customerGstin ?? '';
    _presentationMode = original.presentationMode;
    _quotationType = original.quotationType;
    _documentTitle = original.documentTitle;
    _preparedBy = original.preparedBy ?? '';
    _preparedByPhone = original.preparedByPhone ?? '';
    _rateGivenBy = original.rateGivenBy ?? '';
    _rateGivenByPhone = original.rateGivenByPhone ?? '';
    _rateGivenByLabel = original.rateGivenByLabel;

    final isMachDup = original.quotationType == 'MACHINERY';
    final hasAddedDup = original.items.any((it) => it.isGstAdded && (it.gstAmount > 0 || it.gstRate > 0));
    final hasQuoteGst = original.gstMode == 'WITH_GST' || original.totalGst > 0 || hasAddedDup;
    if (hasQuoteGst) {
      _gstMode = 'WITH_GST';
    } else if (original.gstMode == 'DISPLAY_ONLY' || (isMachDup && original.gstMode != 'WITHOUT_GST' && original.items.any((it) => it.gstRate > 0))) {
      _gstMode = 'DISPLAY_ONLY';
    } else {
      _gstMode = 'WITHOUT_GST';
    }

    _deliveryCharges = original.deliveryCharges;
    _packingCharges = original.packingCharges;
    _previousCharges = original.previousCharges;
    final origItemsInst = original.items.fold(0.0, (s, it) => s + it.installationCharge);
    _installationCharges = (original.installationCharges - origItemsInst) > 0
        ? (original.installationCharges - origItemsInst)
        : 0.0;
    _deliveryChargeLabel = original.deliveryChargeLabel;
    _packingChargeLabel = original.packingChargeLabel;
    _previousChargeLabel = original.previousChargeLabel;
    _overallDiscount = original.overallDiscount;
    _terms = original.terms.map((t) => StandardTerm(id: t.id, text: t.text, color: t.color, hasPrefix: t.hasPrefix)).toList();
    _bankAccountId = original.bankAccountId ?? BankAccount.detectSelectedBankId(_terms, BankAccount.defaultAccounts());

    _items = original.items.map((it) {
      final copy = QuotationItem(
        localKey: QuotationItem.generateLocalKey(),
        id: null,
        productId: it.productId,
        serialNumber: it.serialNumber,
        name: it.name,
        sku: it.sku,
        category: it.category,
        section: it.section,
        specification: it.specification,
        size: it.size,
        quantity: it.quantity,
        unit: it.unit,
        price: it.price,
        gstRate: (_gstMode == 'WITHOUT_GST' && !it.isGstInclusive) ? 0.0 : it.gstRate,
        gstText: it.gstText,
        isGstAdded: _gstMode == 'WITHOUT_GST' ? false : it.isGstAdded,
        isGstInclusive: it.isGstInclusive,
        gstInclusiveText: it.gstInclusiveText,
        netAmount: it.netAmount,
        gstAmount: _gstMode == 'WITHOUT_GST' ? 0.0 : it.gstAmount,
        grossAmount: it.grossAmount,
        installationCharge: it.installationCharge,
        imageUrl: it.imageUrl,
        description: it.description,
        hsnCode: it.hsnCode,
        purchasePrice: it.purchasePrice,
        marginPercent: it.marginPercent,
        mrp: it.mrp,
        discountPercent: it.discountPercent,
      );
      copy.recalculate(overrideGstAdded: _gstMode == 'WITHOUT_GST' ? false : copy.isGstAdded);
      return copy;
    }).toList();

    notifyListeners();
    syncNextQuotationNumber(prefix: prefix);
  }

  Future<Quotation?> saveActiveQuotation({bool fallbackToLocal = true}) async {
    final saveItems = validSaveItems;
    if (saveItems.isEmpty) {
      return null;
    }

    if (_quotationNumber.trim().isEmpty ||
        (_editingQuotationId == null && _quotations.any((q) => q.quotationNumber.trim() == _quotationNumber.trim()))) {
      final serverNext = await _apiService.fetchNextQuotationNumber();
      _quotationNumber = (serverNext != null && serverNext.isNotEmpty) ? serverNext : _generateNextQuotationNumber();
    }

    _isLoading = true;
    notifyListeners();

    final localQuote = buildCurrentQuotation();

    try {
      final payload = <String, dynamic>{
        if (_editingQuotationId != null) 'id': _editingQuotationId,
        'quotationNumber': _quotationNumber,
        'date': _quotationDate.toIso8601String(),
        'customerId': _customerId,
        'customerName': _customerName.trim().isEmpty ? 'Walk-in Customer' : _customerName.trim(),
        'customerPhone': _customerPhone,
        'customerEmail': _customerEmail,
        'customerAddress': _customerAddress,
        'customerGstin': _customerGstin,
        'presentationMode': _presentationMode,
        'quotationType': _quotationType,
        'documentTitle': _documentTitle,
        'preparedBy': _preparedBy,
        'preparedByPhone': _preparedByPhone,
        'rateGivenBy': _rateGivenBy,
        'rateGivenByPhone': _rateGivenByPhone,
        'rateGivenByLabel': _rateGivenByLabel,
        'totalNet': totalNetAmt,
        'totalGst': totalGstAmt,
        'installationCharges': totalInstallationAmt,
        'deliveryCharges': _deliveryCharges,
        'packingCharges': _packingCharges,
        'previousCharges': _previousCharges,
        'packingChargeLabel': _packingChargeLabel,
        'deliveryChargeLabel': _deliveryChargeLabel,
        'previousChargeLabel': _previousChargeLabel,
        'overallDiscount': _overallDiscount,
        'finalAmount': finalAmount,
        'status': 'ACTIVE',
        'gstMode': _gstMode,
        'hasGst': _gstMode != 'WITHOUT_GST',
        'gstEnabled': _gstMode != 'WITHOUT_GST',
        'showGstColumns': _gstMode != 'WITHOUT_GST',
        'items': localQuote.items.map((it) => it.toJson()).toList(),
        if (_terms.isNotEmpty) 'terms': _terms.map((t) => t.toJson()).toList(),
        'bankAccountId': _bankAccountId,
      };

      final savedFromServer = await _apiService.saveQuotation(payload);
      // Guard against server returning downgraded WITHOUT_GST or losing per-item isGstAdded
      final saved = (_gstMode != 'WITHOUT_GST' && savedFromServer.gstMode == 'WITHOUT_GST')
          ? Quotation(
              id: savedFromServer.id,
              quotationNumber: savedFromServer.quotationNumber,
              date: savedFromServer.date,
              customerId: savedFromServer.customerId,
              customerName: savedFromServer.customerName,
              customerPhone: savedFromServer.customerPhone,
              customerEmail: savedFromServer.customerEmail,
              customerAddress: savedFromServer.customerAddress,
              customerGstin: savedFromServer.customerGstin,
              presentationMode: savedFromServer.presentationMode,
              quotationType: savedFromServer.quotationType,
              totalNet: localQuote.totalNet,
              totalGst: localQuote.totalGst,
              installationCharges: localQuote.installationCharges,
              deliveryCharges: localQuote.deliveryCharges,
              packingCharges: localQuote.packingCharges,
              previousCharges: localQuote.previousCharges,
              packingChargeLabel: localQuote.packingChargeLabel,
              deliveryChargeLabel: localQuote.deliveryChargeLabel,
              previousChargeLabel: localQuote.previousChargeLabel,
              overallDiscount: localQuote.overallDiscount,
              finalAmount: localQuote.finalAmount,
              preparedBy: savedFromServer.preparedBy,
              preparedByPhone: savedFromServer.preparedByPhone,
              rateGivenBy: savedFromServer.rateGivenBy,
              rateGivenByPhone: savedFromServer.rateGivenByPhone,
              rateGivenByLabel: savedFromServer.rateGivenByLabel,
              documentTitle: savedFromServer.documentTitle,
              createdById: savedFromServer.createdById,
              createdByEmail: savedFromServer.createdByEmail,
              status: savedFromServer.status,
              gstMode: _gstMode,
              createdAt: savedFromServer.createdAt,
              updatedAt: savedFromServer.updatedAt,
              items: localQuote.items,
              terms: localQuote.terms,
              bankAccountId: localQuote.bankAccountId,
            )
          : savedFromServer;
      _editingQuotationId = saved.id;
      _quotationNumber = saved.quotationNumber;
      final idx = _quotations.indexWhere((q) => q.id == saved.id || q.quotationNumber == saved.quotationNumber);
      if (idx != -1) {
        _quotations[idx] = saved;
      } else {
        _quotations.insert(0, saved);
        _totalCount++;
      }
      StorageService.setString(
        StorageService.cacheQuotationsKey,
        jsonEncode(_quotations.map((q) => q.toJson()).toList()),
      );

      _isLoading = false;
      notifyListeners();
      return saved;
    } catch (e) {
      _isLoading = false;
      if (fallbackToLocal) {
        // Offline / Connection error fallback: save locally so PDF generation & editing never block!
        final idx = _quotations.indexWhere((q) => q.id == localQuote.id || q.quotationNumber == localQuote.quotationNumber);
        if (idx != -1) {
          _quotations[idx] = localQuote;
        } else {
          _quotations.insert(0, localQuote);
          _totalCount++;
        }
        StorageService.setString(
          StorageService.cacheQuotationsKey,
          jsonEncode(_quotations.map((q) => q.toJson()).toList()),
        );
        notifyListeners();
        return localQuote;
      }
      notifyListeners();
      return null;
    }
  }
}

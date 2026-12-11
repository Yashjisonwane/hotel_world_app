import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/api_constants.dart';
import '../../../models/quotation_item.dart';
import '../../../models/product.dart';
import '../../../services/api_service.dart';
import '../../../services/paste_helper.dart';
import '../../../services/storage_service.dart';
import '../../../providers/product_provider.dart';

class InlineItemCard extends StatefulWidget {
  final QuotationItem item;
  final int index;
  final bool isMachinery;
  final bool isPhotoMode;
  final String gstMode; // 'WITH_GST', 'WITHOUT_GST'
  final ValueChanged<QuotationItem> onChanged;
  final VoidCallback onDelete;
  final VoidCallback? onInsertBelow;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final ValueChanged<String> onPhotoZoom;
  final void Function(List<QuotationItem> items)? onMultiItemPaste;
  final bool hasDiscountColumns;
  final bool showStandardSections;

  const InlineItemCard({
    super.key,
    required this.item,
    required this.index,
    required this.isMachinery,
    required this.isPhotoMode,
    required this.gstMode,
    required this.onChanged,
    required this.onDelete,
    this.onInsertBelow,
    this.onMoveUp,
    this.onMoveDown,
    required this.onPhotoZoom,
    this.onMultiItemPaste,
    this.hasDiscountColumns = false,
    this.showStandardSections = false,
  });

  @override
  State<InlineItemCard> createState() => _InlineItemCardState();
}

class _InlineItemCardState extends State<InlineItemCard> {
  late TextEditingController _nameCtrl;
  late TextEditingController _specCtrl;
  late TextEditingController _sizeCtrl;
  late TextEditingController _sectionCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _instCtrl;
  late TextEditingController _mrpCtrl;
  late TextEditingController _discCtrl;

  bool _showMarginTools = false;
  bool _isEditingMargin = false;
  final TextEditingController _customMarginCtrl = TextEditingController();

  bool _isEditingDisc = false;
  final TextEditingController _customDiscCtrl = TextEditingController();

  late String _unit;
  late double _gstRate;
  late bool _isGstAdded;
  String? _imageUrl;
  bool _isUploadingPhoto = false;

  // Search / Autocomplete state
  Timer? _debounceTimer;
  List<Product> _suggestions = [];
  List<String> _aiSuggestions = [];
  bool _showSuggestions = false;
  bool _isAiSearching = false;
  final FocusNode _nameFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.item.name);
    _specCtrl = TextEditingController(text: widget.item.specification ?? '');
    _sizeCtrl = TextEditingController(text: widget.item.size ?? '');
    _sectionCtrl = TextEditingController(text: widget.item.section ?? '');
    _qtyCtrl = TextEditingController(text: _formatNumber(widget.item.quantity));
    _priceCtrl = TextEditingController(
      text: widget.item.price > 0
          ? (widget.item.price == widget.item.price.roundToDouble()
              ? widget.item.price.toInt().toString()
              : widget.item.price.toStringAsFixed(2))
          : '',
    );
    _instCtrl = TextEditingController(
      text: widget.item.installationCharge > 0 ? widget.item.installationCharge.toStringAsFixed(0) : '',
    );
    final itMrp = (widget.item.mrp != null && widget.item.mrp! > 0)
        ? widget.item.mrp!
        : ((widget.item.discountPercent != null && widget.item.discountPercent! > 0) ? widget.item.price : 0.0);
    _mrpCtrl = TextEditingController(
      text: itMrp > 0 ? (itMrp == itMrp.roundToDouble() ? itMrp.toInt().toString() : itMrp.toStringAsFixed(2)) : '',
    );
    _discCtrl = TextEditingController(
      text: (widget.item.discountPercent != null && widget.item.discountPercent! > 0)
          ? (widget.item.discountPercent! == widget.item.discountPercent!.roundToDouble()
              ? widget.item.discountPercent!.toInt().toString()
              : widget.item.discountPercent!.toString())
          : '',
    );

    _unit = widget.item.unit.isNotEmpty ? widget.item.unit : 'Pcs';
    _gstRate = widget.item.gstRate;
    _isGstAdded = widget.item.isGstAdded;
    _imageUrl = widget.item.imageUrl;

    _nameFocusNode.addListener(() {
      if (_nameFocusNode.hasFocus) {
        if (_nameCtrl.text.trim().length >= 2) {
          _onNameChanged(_nameCtrl.text);
        }
      } else {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) setState(() => _showSuggestions = false);
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant InlineItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.name != widget.item.name && _nameCtrl.text != widget.item.name) {
      _nameCtrl.text = widget.item.name;
    }
    if (oldWidget.item.specification != widget.item.specification && _specCtrl.text != (widget.item.specification ?? '')) {
      _specCtrl.text = widget.item.specification ?? '';
    }
    if (oldWidget.item.size != widget.item.size && _sizeCtrl.text != (widget.item.size ?? '')) {
      _sizeCtrl.text = widget.item.size ?? '';
    }
    if (oldWidget.item.section != widget.item.section && _sectionCtrl.text != (widget.item.section ?? '')) {
      _sectionCtrl.text = widget.item.section ?? '';
    }
    if (oldWidget.item.unit != widget.item.unit) {
      _unit = widget.item.unit;
    }
    if (oldWidget.item.gstRate != widget.item.gstRate) {
      _gstRate = widget.item.gstRate;
    }
    if (oldWidget.item.isGstAdded != widget.item.isGstAdded) {
      _isGstAdded = widget.item.isGstAdded;
    }
    if (oldWidget.item.imageUrl != widget.item.imageUrl) {
      _imageUrl = widget.item.imageUrl;
    }
    if (oldWidget.item.mrp != widget.item.mrp) {
      final currentParsedMrp = double.tryParse(_mrpCtrl.text.trim());
      if (currentParsedMrp != widget.item.mrp) {
        final itMrp = widget.item.mrp ?? widget.item.price;
        _mrpCtrl.text = itMrp > 0
            ? (itMrp == itMrp.roundToDouble() ? itMrp.toInt().toString() : itMrp.toStringAsFixed(2))
            : '';
      }
    }
    if (oldWidget.item.discountPercent != widget.item.discountPercent) {
      final currentParsedDisc = double.tryParse(_discCtrl.text.trim());
      if (currentParsedDisc != widget.item.discountPercent) {
        _discCtrl.text = (widget.item.discountPercent != null && widget.item.discountPercent! > 0)
            ? (widget.item.discountPercent! == widget.item.discountPercent!.roundToDouble()
                ? widget.item.discountPercent!.toInt().toString()
                : widget.item.discountPercent!.toString())
            : '';
      }
    }
    if (oldWidget.item.price != widget.item.price) {
      final currentParsedPrice = double.tryParse(_priceCtrl.text.trim());
      if (currentParsedPrice != widget.item.price) {
        _priceCtrl.text = widget.item.price > 0
            ? (widget.item.price == widget.item.price.roundToDouble()
                ? widget.item.price.toInt().toString()
                : widget.item.price.toStringAsFixed(2))
            : '';
      }
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _nameFocusNode.dispose();
    _nameCtrl.dispose();
    _specCtrl.dispose();
    _sizeCtrl.dispose();
    _sectionCtrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _instCtrl.dispose();
    _mrpCtrl.dispose();
    _discCtrl.dispose();
    _customMarginCtrl.dispose();
    _customDiscCtrl.dispose();
    super.dispose();
  }

  String _formatNumber(double val) {
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    return val.toString();
  }

  void _notifyChange() {
    final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 1.0;
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0.0;
    final inst = double.tryParse(_instCtrl.text.trim()) ?? 0.0;
    final disc = double.tryParse(_discCtrl.text.trim());
    final mrpVal = double.tryParse(_mrpCtrl.text.trim());

    final isWithoutGst = widget.gstMode == 'WITHOUT_GST';

    final updated = widget.item.copyWith(
      serialNumber: widget.index + 1,
      name: _nameCtrl.text.trim(),
      specification: _specCtrl.text.trim().isNotEmpty ? _specCtrl.text.trim() : null,
      size: _sizeCtrl.text.trim().isNotEmpty ? _sizeCtrl.text.trim() : null,
      section: _sectionCtrl.text.trim().isNotEmpty ? _sectionCtrl.text.trim() : null,
      quantity: qty,
      unit: _unit,
      price: price,
      mrp: mrpVal,
      clearMrp: mrpVal == null,
      discountPercent: disc,
      clearDiscount: disc == null,
      gstRate: isWithoutGst ? 0.0 : _gstRate,
      isGstAdded: isWithoutGst ? false : _isGstAdded,
      isGstInclusive: isWithoutGst ? false : widget.item.isGstInclusive,
      installationCharge: inst,
      imageUrl: _imageUrl,
    );
    updated.recalculate(overrideGstAdded: isWithoutGst ? false : _isGstAdded);
    widget.onChanged(updated);
  }

  void _applyMultiRowPaste(String text) {
    final parsed = PasteHelper.parsePastedText(
      text,
      gstMode: widget.gstMode,
      isMachinery: widget.isMachinery,
      defaultSection: widget.item.section,
    );
    if (parsed.isEmpty) return;

    final first = parsed[0];
    setState(() {
      _nameCtrl.text = first.name;
      _qtyCtrl.text = _formatNumber(first.quantity);
      _unit = first.unit;
      if (first.price > 0) _priceCtrl.text = first.price.toStringAsFixed(2);
      if (first.specification != null && first.specification!.isNotEmpty) {
        _specCtrl.text = first.specification!;
      }
      if (first.size != null && first.size!.isNotEmpty) {
        _sizeCtrl.text = first.size!;
      }
      _suggestions = [];
      _aiSuggestions = [];
      _showSuggestions = false;
    });
    _notifyChange();

    if (parsed.length > 1) {
      widget.onMultiItemPaste?.call(parsed.sublist(1));
    }
  }

  Future<void> _handlePasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text != null && text.trim().isNotEmpty) {
        if (PasteHelper.isMultiRow(text)) {
          _applyMultiRowPaste(text);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('✓ Clipboard se samaan list jud gayi!'),
                backgroundColor: Color(0xFF15803D),
                duration: Duration(seconds: 2),
              ),
            );
          }
        } else {
          final parsed = PasteHelper.parsePastedText(
            text,
            gstMode: widget.gstMode,
            isMachinery: widget.isMachinery,
            defaultSection: widget.item.section,
          );
          if (parsed.isNotEmpty) {
            final first = parsed.first;
            setState(() {
              _nameCtrl.text = first.name;
              _qtyCtrl.text = _formatNumber(first.quantity);
              _unit = first.unit;
              if (first.price > 0) _priceCtrl.text = first.price.toStringAsFixed(2);
            });
            _notifyChange();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('✓ Samaan paste ho gaya!'),
                  backgroundColor: Color(0xFF15803D),
                  duration: Duration(seconds: 2),
                ),
              );
            }
          } else {
            _nameCtrl.text = text.trim();
            _notifyChange();
            _onNameChanged(text.trim());
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Clipboard khali hai! Pehle WhatsApp ya Notes se copy karein.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (_) {}
  }

  void _onNameChanged(String query) {
    if (PasteHelper.isMultiRow(query)) {
      _applyMultiRowPaste(query);
      return;
    }

    _notifyChange();

    _debounceTimer?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _suggestions = [];
        _aiSuggestions = [];
        _showSuggestions = false;
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 200), () async {
      final qLower = query.toLowerCase().trim();
      final localProducts = context.read<ProductProvider>().products;

      // 1. Instant local products check
      final localMatches = localProducts.where((p) {
        final name = p.name.toLowerCase();
        final sku = (p.itemCode).toLowerCase();
        final cat = p.category.toLowerCase();
        return name.contains(qLower) || sku.contains(qLower) || cat.contains(qLower);
      }).take(10).toList();

      if (mounted) {
        setState(() {
          _suggestions = localMatches;
          _isAiSearching = true;
          _showSuggestions = true;
        });
      }

      // 2. Query Hybrid AI Search API on backend
      try {
        final res = await ApiService().searchProductsAi(qLower, limit: 15);
        final aiProds = res['products'] as List<Product>;
        final aiSugg = res['aiSuggestions'] as List<String>;

        if (mounted && _nameCtrl.text.trim().toLowerCase() == qLower) {
          setState(() {
            _isAiSearching = false;
            _aiSuggestions = aiSugg;
            if (aiProds.isNotEmpty) {
              final Set<int> seen = _suggestions.map((p) => p.id).toSet();
              for (final p in aiProds) {
                if (!seen.contains(p.id)) {
                  _suggestions.add(p);
                  seen.add(p.id);
                }
              }
            }
            _showSuggestions = _nameCtrl.text.trim().isNotEmpty;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _isAiSearching = false;
            _showSuggestions = _nameCtrl.text.trim().isNotEmpty;
          });
        }
      }
    });
  }

  void _selectProduct(Product prod) {
    setState(() {
      _nameCtrl.text = prod.name;
      if (prod.sellingPrice > 0) {
        _priceCtrl.text = prod.sellingPrice.toStringAsFixed(2);
      }
      if (prod.unit.isNotEmpty) {
        _unit = prod.unit;
      }
      if (prod.taxRate > 0) {
        _gstRate = prod.taxRate;
      }
      if (prod.specification != null && prod.specification!.isNotEmpty) {
        _specCtrl.text = prod.specification!;
      } else if (prod.description != null && prod.description!.isNotEmpty) {
        _specCtrl.text = prod.description!;
      }
      if (prod.size != null && prod.size!.isNotEmpty) {
        _sizeCtrl.text = prod.size!;
      }
      if (prod.imageUrl != null && prod.imageUrl!.isNotEmpty) {
        _imageUrl = prod.imageUrl;
      }
      _suggestions = [];
      _showSuggestions = false;
    });

    widget.item.productId = prod.id;
    widget.item.sku = prod.itemCode;
    widget.item.category = prod.category;
    widget.item.hsnCode = prod.hsnCode;
    if (prod.purchasePrice != null && prod.purchasePrice! > 0) {
      widget.item.purchasePrice = prod.purchasePrice;
    }

    _notifyChange();
  }

  void _applyMarginPercent(double percent) {
    double base = widget.item.purchasePrice ?? (double.tryParse(_priceCtrl.text) ?? 0.0);
    if (base <= 0) return;
    double newPrice = base * (1 + percent / 100.0);
    newPrice = (newPrice * 100).roundToDouble() / 100.0;
    setState(() {
      _priceCtrl.text = newPrice.toStringAsFixed(2);
      widget.item.marginPercent = percent;
    });
    _notifyChange();
  }

  void _roundPriceToNearest() {
    double cur = double.tryParse(_priceCtrl.text) ?? 0.0;
    if (cur <= 0) return;
    double rounded = (cur / 10.0).roundToDouble() * 10.0;
    setState(() {
      _priceCtrl.text = rounded.toStringAsFixed(2);
    });
    _notifyChange();
  }

  void _applyDiscountPercent(double d) {
    final currentP = double.tryParse(_priceCtrl.text) ?? widget.item.price;
    if (currentP <= 0) return;
    final baseMrp = (widget.item.mrp != null && widget.item.mrp! > 0) ? widget.item.mrp! : currentP;
    final newNet = double.parse((baseMrp * (1 - d / 100.0)).toStringAsFixed(2));
    _mrpCtrl.text = baseMrp.toStringAsFixed(2);
    _discCtrl.text = (d == d.roundToDouble()) ? d.toInt().toString() : d.toString();
    _priceCtrl.text = newNet.toStringAsFixed(2);
    widget.onChanged(widget.item.copyWith(
      mrp: baseMrp,
      discountPercent: d,
      price: newNet,
    ));
    _notifyChange();
  }

  void _removeDiscount() {
    final baseRate = (widget.item.mrp != null && widget.item.mrp! > 0) ? widget.item.mrp! : widget.item.price;
    _discCtrl.text = '';
    _mrpCtrl.text = '';
    _priceCtrl.text = baseRate > 0 ? _formatNumber(baseRate) : '';
    final cleared = widget.item.copyWith(
      serialNumber: widget.index + 1,
      clearDiscount: true,
      clearMrp: true,
      price: baseRate,
    );
    cleared.recalculate(overrideGstAdded: widget.gstMode == 'WITHOUT_GST' ? false : _isGstAdded);
    widget.onChanged(cleared);
  }

  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;

      setState(() => _isUploadingPhoto = true);

      final file = File(picked.path);
      final api = ApiService();
      final uploadedUrl = await api.uploadProductPhoto(file);

      setState(() {
        _imageUrl = uploadedUrl ?? picked.path;
        _isUploadingPhoto = false;
      });

      _notifyChange();
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Photo attach nahi ho saki: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Photos strictly follow the user's toggle: when Photos is OFF, photo section is completely hidden.
    final showPhotoSection = widget.isPhotoMode;
    final rowTotal = widget.item.grossAmount;
    final isWithoutGst = widget.gstMode == 'WITHOUT_GST';
    final isNormal = (widget.item.section == null || widget.item.section!.trim().isEmpty) &&
                     (widget.item.specification == null || widget.item.specification!.trim().isEmpty);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // CARD HEADER (Exact matching Screenshot 3):
          // #1 (black badge), Code (if any), + Custom Item (amber badge), Delete (red button)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '#${widget.index + 1}',
                        style: const TextStyle(
                          color: AppColors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    if (widget.item.sku != null && widget.item.sku!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        'Code: ${widget.item.sku}',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                      ),
                    ],
                  ],
                ),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      // + Below Button
                      if (widget.onInsertBelow != null)
                        InkWell(
                          onTap: widget.onInsertBelow,
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.add, size: 12, color: Color(0xFF059669)),
                                SizedBox(width: 2),
                                Text(
                                  'Below',
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (widget.onMoveUp != null || widget.onMoveDown != null) ...[
                        InkWell(
                          onTap: widget.onMoveUp,
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Icon(
                              Icons.arrow_upward,
                              size: 12,
                              color: widget.onMoveUp != null ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: widget.onMoveDown,
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Icon(
                              Icons.arrow_downward,
                              size: 12,
                              color: widget.onMoveDown != null ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                            ),
                          ),
                        ),
                      ],
                      // + Custom Item Button (Screenshot 3)
                      InkWell(
                        onTap: () {
                          widget.item.productId = null;
                          if (_nameCtrl.text.isEmpty) {
                            _nameCtrl.text = 'Custom Product';
                            _notifyChange();
                          }
                        },
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.edit, size: 10, color: Color(0xFFB45309)),
                              SizedBox(width: 3),
                              Text(
                                '+ Custom',
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Delete Button (Screenshot 3)
                      InkWell(
                        onTap: widget.onDelete,
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            border: Border.all(color: const Color(0xFFFECACA)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.delete_outline, size: 13, color: Color(0xFFDC2626)),
                              SizedBox(width: 2),
                              Text(
                                'Delete',
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFDC2626)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Clear Normal Item vs Machinery Item Switcher (1-Tap Selection)
          if (widget.isMachinery)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _sectionCtrl.clear();
                            _specCtrl.clear();
                            _sizeCtrl.clear();
                          });
                          widget.onChanged(widget.item.copyWith(
                            section: '',
                            specification: '',
                            size: '',
                          ));
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isNormal ? const Color(0xFF2563EB) : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle, size: 12, color: isNormal ? Colors.white : Colors.transparent),
                              if (isNormal) const SizedBox(width: 4),
                              Text(
                                'Normal Item',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: isNormal ? Colors.white : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          if (_sectionCtrl.text.trim().isEmpty) {
                            setState(() {
                              _sectionCtrl.text = 'EQUIPMENT SECTION';
                            });
                          }
                          widget.onChanged(widget.item.copyWith(
                            section: _sectionCtrl.text.trim(),
                          ));
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: !isNormal ? const Color(0xFF7C3AED) : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle, size: 12, color: !isNormal ? Colors.white : Colors.transparent),
                              if (!isNormal) const SizedBox(width: 4),
                              Text(
                                'Machinery Item',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: !isNormal ? Colors.white : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // PRODUCT NAME / PARTICULAR Header with 📋 Paste Shortcut
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'PRODUCT NAME / PARTICULAR:',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF334155),
                        letterSpacing: 0.3,
                      ),
                    ),
                    InkWell(
                      onTap: _handlePasteFromClipboard,
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.content_paste_rounded, size: 12, color: Color(0xFF2563EB)),
                            SizedBox(width: 3),
                            Text(
                              'Paste List',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF2563EB)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _nameCtrl,
                  focusNode: _nameFocusNode,
                  onChanged: _onNameChanged,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                  decoration: InputDecoration(
                    hintText: 'Search product (Deep Fryer, Tandoor, Bhatti...)',
                    hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.normal),
                    prefixIcon: const Icon(Icons.search, size: 17, color: Color(0xFF94A3B8)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    filled: true,
                    fillColor: AppColors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF2563EB), width: 2),
                    ),
                  ),
                ),

                // AUTOCOMPLETE DROPDOWN (AI Suggestions + Catalogue Products)
                if (_showSuggestions && _nameCtrl.text.trim().isNotEmpty && (_suggestions.isNotEmpty || _aiSuggestions.isNotEmpty || _isAiSearching || _nameCtrl.text.trim().length >= 2))
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    constraints: const BoxConstraints(maxHeight: 280),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF2563EB), width: 1.8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.12),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // AI SEARCHING SPINNER BANNER (White-labeled)
                        if (_isAiSearching && _aiSuggestions.isEmpty && _suggestions.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            color: const Color(0xFFF5F3FF),
                            child: const Row(
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF7C3AED)),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Searching catalogue...',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
                                ),
                              ],
                            ),
                          ),

                        // AI SUGGESTIONS HEADER & QUICK-TAP CHIPS
                        if (_aiSuggestions.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: Color(0xFFF5F3FF),
                              border: Border(bottom: BorderSide(color: Color(0xFFDDD6FE))),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.auto_awesome, size: 13, color: Color(0xFF7C3AED)),
                                    SizedBox(width: 5),
                                    Text(
                                      'AI Suggestions:',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF6D28D9)),
                                    ),
                                    Spacer(),
                                    Text('Tap to search catalog', style: TextStyle(fontSize: 10, color: Color(0xFF8B5CF6))),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: _aiSuggestions.map((sug) {
                                    final upper = sug.toUpperCase();
                                    return InkWell(
                                      onTap: () {
                                        _nameCtrl.text = upper;
                                        _notifyChange();
                                        _onNameChanged(upper);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(color: const Color(0xFFC4B5FD)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.auto_awesome, size: 11, color: Color(0xFF7C3AED)),
                                            const SizedBox(width: 4),
                                            Text(
                                              upper,
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF5B21B6)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ),

                        // CATALOG PRODUCTS
                        if (_suggestions.isNotEmpty)
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              itemCount: _suggestions.length,
                              separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                              itemBuilder: (ctx, sIdx) {
                                final prod = _suggestions[sIdx];
                                return ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  title: Text(
                                    prod.name,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Color(0xFF0F172A)),
                                  ),
                                  subtitle: Text(
                                    [
                                      if (prod.itemCode.isNotEmpty) prod.itemCode,
                                      if (prod.category.isNotEmpty) prod.category,
                                    ].join(' • '),
                                    style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                                  ),
                                  trailing: Text(
                                    '₹${prod.sellingPrice > 0 ? prod.sellingPrice.toStringAsFixed(0) : "0"}',
                                    style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFD97706), fontSize: 12.5),
                                  ),
                                  onTap: () {
                                    setState(() {
                                      _aiSuggestions = [];
                                    });
                                    _selectProduct(prod);
                                  },
                                );
                              },
                            ),
                          ),

                        // EMPTY FALLBACK WITH DIRECT CUSTOM PRODUCT USE
                        if (!_isAiSearching && _suggestions.isEmpty && _aiSuggestions.isEmpty && _nameCtrl.text.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'No catalog items for "${_nameCtrl.text.trim()}"',
                                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontStyle: FontStyle.italic),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      _showSuggestions = false;
                                    });
                                    _notifyChange();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFFBFDBFE)),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.add, size: 13, color: Color(0xFF2563EB)),
                                        SizedBox(width: 4),
                                        Text('Keep as Custom Item', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),

                // STANDARD MODE OPTIONAL SECTION INPUT (when Sections Toggle is ON)
                if (!widget.isMachinery && (widget.showStandardSections || (widget.item.section ?? '').trim().isNotEmpty)) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3FF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFDDD6FE)),
                    ),
                    child: Row(
                      children: [
                        const Text('SECTION:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF6D28D9))),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _sectionCtrl,
                            textCapitalization: TextCapitalization.characters,
                            textAlign: TextAlign.center,
                            onChanged: (_) => _notifyChange(),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                            decoration: InputDecoration(
                              hintText: 'SECTION A / SECTION 2',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              isDense: true,
                              fillColor: AppColors.white,
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFC4B5FD))),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // MACHINERY EXTRA FIELDS
                if (widget.isMachinery && !isNormal) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('SECTION:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                        const SizedBox(height: 3),
                        TextField(
                          controller: _sectionCtrl,
                          textCapitalization: TextCapitalization.characters,
                          onChanged: (_) => _notifyChange(),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                          decoration: InputDecoration(
                            hintText: 'e.g. TANDOOR SECTION',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            isDense: true,
                            fillColor: AppColors.white,
                            filled: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text('TECHNICAL SPECIFICATIONS:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                        const SizedBox(height: 3),
                        TextField(
                          controller: _specCtrl,
                          maxLines: 2,
                          onChanged: (_) => _notifyChange(),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                          decoration: InputDecoration(
                            hintText: 'SS 304, 18 swg, burner, legs...',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            fillColor: AppColors.white,
                            filled: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('SIZE / DIMENSIONS:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                                  const SizedBox(height: 3),
                                  TextField(
                                    controller: _sizeCtrl,
                                    onChanged: (_) => _notifyChange(),
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                    decoration: InputDecoration(
                                      hintText: '36x36x34 HT',
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                      isDense: true,
                                      fillColor: AppColors.white,
                                      filled: true,
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('INSTALLATION (+₹):', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                                  const SizedBox(height: 3),
                                  TextField(
                                    controller: _instCtrl,
                                    keyboardType: TextInputType.number,
                                    onChanged: (_) => _notifyChange(),
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                    decoration: InputDecoration(
                                      hintText: '0',
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                      isDense: true,
                                      fillColor: AppColors.white,
                                      filled: true,
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else if (widget.isMachinery && isNormal) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            '✓ Normal Item (Specification box hidden)',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                          ),
                          InkWell(
                            onTap: () {
                              setState(() {
                                _sectionCtrl.text = 'EQUIPMENT SECTION';
                              });
                              widget.onChanged(widget.item.copyWith(section: 'EQUIPMENT SECTION'));
                            },
                            child: const Text(
                              '+ Add Specs',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF2563EB)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // PHOTO ATTACHMENT STRIP
                if (showPhotoSection) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: _imageUrl != null && _imageUrl!.isNotEmpty ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _imageUrl != null && _imageUrl!.isNotEmpty ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: _isUploadingPhoto
                        ? const Center(child: Padding(padding: EdgeInsets.all(4), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))))
                        : _imageUrl != null && _imageUrl!.isNotEmpty
                            ? Row(
                                children: [
                                  GestureDetector(
                                    onTap: () => widget.onPhotoZoom(_imageUrl!),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: AppColors.white,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: const Color(0xFF86EFAC)),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: (_imageUrl!.startsWith('data:image') && _imageUrl!.contains(','))
                                          ? (() {
                                              try {
                                                return Image.memory(
                                                  base64Decode(_imageUrl!.split(',').last),
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 18, color: Color(0xFF94A3B8)),
                                                );
                                              } catch (_) {
                                                return const Icon(Icons.broken_image, size: 18, color: Color(0xFF94A3B8));
                                              }
                                            })()
                                          : (_imageUrl!.startsWith('http') || _imageUrl!.startsWith('/uploads') || _imageUrl!.startsWith('uploads/'))
                                              ? Image.network(
                                                  ApiConstants.resolveImageUrl(_imageUrl, StorageService.getBackendUrl()),
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 18, color: Color(0xFF94A3B8)),
                                                )
                                              : Image.file(
                                                  File(_imageUrl!),
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 18, color: Color(0xFF94A3B8)),
                                                ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text('Photo Attached ✓', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF15803D))),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.camera_alt_outlined, size: 16, color: Color(0xFF2563EB)),
                                    onPressed: () => _pickAndUploadPhoto(ImageSource.camera),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close, size: 16, color: Color(0xFFDC2626)),
                                    onPressed: () {
                                      setState(() => _imageUrl = null);
                                      _notifyChange();
                                    },
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  const Icon(Icons.camera_alt, size: 14, color: Color(0xFF2563EB)),
                                  const SizedBox(width: 4),
                                  const Expanded(
                                    child: Text('Product Photo:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                                  ),
                                  InkWell(
                                    onTap: () => _pickAndUploadPhoto(ImageSource.camera),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF2563EB),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text('Camera', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () => _pickAndUploadPhoto(ImageSource.gallery),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        border: Border.all(color: const Color(0xFFCBD5E1)),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text('Gallery', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                                    ),
                                  ),
                                ],
                              ),
                  ),
                ],

                const SizedBox(height: 8),

                // 3-COLUMN ROW: QTY | UNIT FIRST, then (MRP | LESS % | NET RATE when discount active) or RATE
                if ((widget.item.discountPercent != null && widget.item.discountPercent! > 0) || (widget.item.mrp != null && widget.item.mrp! > 0 && widget.item.mrp != widget.item.price)) ...[
                  // 1. QTY & UNIT ROW (Always First)
                  Row(
                    children: [
                      // Qty
                      Expanded(
                        flex: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('QTY:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                            const SizedBox(height: 3),
                            SizedBox(
                              height: 38,
                              child: TextField(
                                controller: _qtyCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textAlign: TextAlign.center,
                                onChanged: (_) => _notifyChange(),
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                decoration: InputDecoration(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                                  isDense: true,
                                  fillColor: AppColors.white,
                                  filled: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Unit
                      Expanded(
                        flex: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('UNIT:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                            const SizedBox(height: 3),
                            Container(
                              height: 38,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: AppColors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: ['Pcs', 'Box', 'Ltr', 'Kg', 'Gm', 'Dzn', 'Pkt', 'Set', 'Nos', 'Mtr'].contains(_unit) ? _unit : 'Pcs',
                                  isExpanded: true,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                  items: ['Pcs', 'Box', 'Ltr', 'Kg', 'Gm', 'Dzn', 'Pkt', 'Set', 'Nos', 'Mtr']
                                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _unit = val);
                                      _notifyChange();
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // 2. DISCOUNT PRICING ROW: MRP | LESS % | NET RATE
                  Row(
                    children: [
                      // MRP
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('MRP (₹):', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                            const SizedBox(height: 3),
                            TextField(
                              controller: _mrpCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textAlign: TextAlign.right,
                              onChanged: (val) {
                                final mrpVal = double.tryParse(val.trim()) ?? 0.0;
                                final dVal = double.tryParse(_discCtrl.text.trim()) ?? 0.0;
                                if (mrpVal > 0 && dVal > 0) {
                                  final newNet = mrpVal * (1 - dVal / 100);
                                  _priceCtrl.text = newNet.toStringAsFixed(2);
                                }
                                _notifyChange();
                              },
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                              decoration: InputDecoration(
                                hintText: '0.00',
                                contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                isDense: true,
                                fillColor: AppColors.white,
                                filled: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),

                      // LESS %
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('LESS %:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFDC2626))),
                            const SizedBox(height: 3),
                            TextField(
                              controller: _discCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textAlign: TextAlign.center,
                              onChanged: (val) {
                                final dVal = double.tryParse(val.trim()) ?? 0.0;
                                final mrpVal = double.tryParse(_mrpCtrl.text.trim()) ?? (widget.item.mrp ?? widget.item.price);
                                if (dVal == 0.0 || val.trim().isEmpty) {
                                  _priceCtrl.text = mrpVal.toStringAsFixed(2);
                                  widget.onChanged(widget.item.copyWith(
                                    clearDiscount: true,
                                    clearMrp: true,
                                    discountPercent: 0,
                                    price: mrpVal,
                                  ));
                                } else {
                                  final newNet = mrpVal * (1 - dVal / 100);
                                  _priceCtrl.text = newNet.toStringAsFixed(2);
                                  _notifyChange();
                                }
                              },
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFFDC2626)),
                              decoration: InputDecoration(
                                prefixText: '−',
                                prefixStyle: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w900),
                                suffixText: '%',
                                suffixStyle: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w900, fontSize: 11),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                                isDense: true,
                                fillColor: const Color(0xFFFEF2F2),
                                filled: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFFCA5A5), width: 1.5)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFFCA5A5), width: 1.5)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),

                      // NET RATE (₹)
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('NET RATE (₹):', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF15803D))),
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      widget.item.isGstInclusive = !widget.item.isGstInclusive;
                                    });
                                    _notifyChange();
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: Checkbox(
                                          value: widget.item.isGstInclusive || RegExp(r'\binc[\s.]*gst\b', caseSensitive: false).hasMatch(widget.item.name),
                                          onChanged: (val) {
                                            setState(() {
                                              widget.item.isGstInclusive = val ?? false;
                                            });
                                            _notifyChange();
                                          },
                                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          activeColor: const Color(0xFF15803D),
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        'Inc. GST',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: (widget.item.isGstInclusive || RegExp(r'\binc[\s.]*gst\b', caseSensitive: false).hasMatch(widget.item.name))
                                              ? const Color(0xFF15803D)
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            TextField(
                              controller: _priceCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textAlign: TextAlign.right,
                              onChanged: (_) => _notifyChange(),
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                              decoration: InputDecoration(
                                hintText: '0.00',
                                contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                isDense: true,
                                fillColor: AppColors.white,
                                filled: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  // Standard Row: Qty | Unit | Unit Rate
                  Row(
                    children: [
                      // Qty
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('QTY:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                            const SizedBox(height: 3),
                            SizedBox(
                              height: 38,
                              child: TextField(
                                controller: _qtyCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textAlign: TextAlign.center,
                                onChanged: (_) => _notifyChange(),
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                decoration: InputDecoration(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                                  isDense: true,
                                  fillColor: AppColors.white,
                                  filled: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Unit
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('UNIT:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                            const SizedBox(height: 3),
                            Container(
                              height: 38,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: AppColors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: ['Pcs', 'Box', 'Ltr', 'Kg', 'Gm', 'Dzn', 'Pkt', 'Set', 'Nos', 'Mtr'].contains(_unit) ? _unit : 'Pcs',
                                  isExpanded: true,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                  items: ['Pcs', 'Box', 'Ltr', 'Kg', 'Gm', 'Dzn', 'Pkt', 'Set', 'Nos', 'Mtr']
                                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _unit = val);
                                      _notifyChange();
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Unit Rate (₹)
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('RATE (₹):', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF475569))),
                            const SizedBox(height: 3),
                            SizedBox(
                              height: 38,
                              child: TextField(
                                controller: _priceCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textAlign: TextAlign.right,
                                onChanged: (_) => _notifyChange(),
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                decoration: InputDecoration(
                                  hintText: '0.00',
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                  isDense: true,
                                  fillColor: AppColors.white,
                                  filled: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 8),

                // CLEAN COLLAPSIBLE MARGIN / DISCOUNT + INC. GST TOOLBAR
                Builder(
                  builder: (_) {
                    final showTools = _showMarginTools || _isEditingMargin || _isEditingDisc;
                    final hasDisc = (widget.item.discountPercent ?? 0) > 0;
                    final hasBuy = widget.item.purchasePrice != null && widget.item.purchasePrice! > 0;
                    final isIncGst = widget.item.isGstInclusive || RegExp(r'\binc[\s.]*gst\b', caseSensitive: false).hasMatch(widget.item.name);

                    return Container(
                      margin: const EdgeInsets.only(top: 2, bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Compact 1-Line Header Strip
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 5,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (hasBuy)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFEF3C7),
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: const Color(0xFFFDE68A)),
                                        ),
                                        child: Text(
                                          'Buy: ₹${widget.item.purchasePrice!.toStringAsFixed(0)}',
                                          style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
                                        ),
                                      ),
                                    if (hasDisc)
                                      InkWell(
                                        onTap: _removeDiscount,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEE2E2),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: const Color(0xFFFCA5A5)),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '−${(widget.item.discountPercent ?? 0).toStringAsFixed(0)}% (MRP ₹${(widget.item.mrp ?? widget.item.price).toStringAsFixed(0)})',
                                                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFB91C1C)),
                                              ),
                                              const SizedBox(width: 3),
                                              const Icon(Icons.close, size: 10, color: Color(0xFFB91C1C)),
                                            ],
                                          ),
                                        ),
                                      ),
                                    // Inc. GST Pill Toggle
                                    InkWell(
                                      onTap: () {
                                        setState(() {
                                          widget.item.isGstInclusive = !widget.item.isGstInclusive;
                                        });
                                        _notifyChange();
                                      },
                                      borderRadius: BorderRadius.circular(5),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: isIncGst ? const Color(0xFFECFDF5) : AppColors.white,
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(color: isIncGst ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isIncGst ? Icons.check_box : Icons.check_box_outline_blank,
                                              size: 13,
                                              color: isIncGst ? const Color(0xFF15803D) : const Color(0xFF64748B),
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              'Inc. GST',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: isIncGst ? const Color(0xFF15803D) : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: () => setState(() => _showMarginTools = !_showMarginTools),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: showTools ? const Color(0xFFEFF6FF) : AppColors.white,
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(color: showTools ? const Color(0xFF93C5FD) : const Color(0xFFCBD5E1)),
                                  ),
                                  child: Text(
                                    showTools ? 'Hide ▲' : '± Margin / Disc ▾',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: showTools ? const Color(0xFF1D4ED8) : const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          if (showTools) ...[
                            const SizedBox(height: 8),
                            // 1. MARGIN / MARKUP ROW
                            Wrap(
                              spacing: 5,
                              runSpacing: 5,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text('Margin:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1E40AF))),
                                if (_isEditingMargin)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text('+', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                                        const SizedBox(width: 2),
                                        SizedBox(
                                          width: 42,
                                          height: 22,
                                          child: TextField(
                                            controller: _customMarginCtrl,
                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                            textAlign: TextAlign.center,
                                            autofocus: true,
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8)),
                                            decoration: const InputDecoration(
                                              hintText: '18',
                                              isDense: true,
                                              contentPadding: EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                                              border: InputBorder.none,
                                            ),
                                          ),
                                        ),
                                        const Text('%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                                        const SizedBox(width: 4),
                                        InkWell(
                                          onTap: () {
                                            final val = double.tryParse(_customMarginCtrl.text.trim());
                                            if (val != null) _applyMarginPercent(val);
                                            setState(() => _isEditingMargin = false);
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(3)),
                                            child: const Icon(Icons.check, size: 12, color: Colors.white),
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        InkWell(
                                          onTap: () => setState(() => _isEditingMargin = false),
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(3)),
                                            child: const Icon(Icons.close, size: 12, color: Color(0xFF64748B)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else ...[
                                  for (final pct in [5.0, 10.0, 12.5, 15.0, 20.0])
                                    InkWell(
                                      onTap: () => _applyMarginPercent(pct),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEFF6FF),
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(color: const Color(0xFFBFDBFE)),
                                        ),
                                        child: Text(
                                          '+${pct % 1 == 0 ? pct.toInt().toString() : pct.toString()}%',
                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8)),
                                        ),
                                      ),
                                    ),
                                  InkWell(
                                    onTap: () {
                                      _customMarginCtrl.text = '';
                                      setState(() {
                                        _isEditingMargin = true;
                                        _isEditingDisc = false;
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.white,
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(color: const Color(0xFF93C5FD)),
                                      ),
                                      child: const Text('+% Custom', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: _roundPriceToNearest,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(color: const Color(0xFFFDE68A)),
                                      ),
                                      child: const Text('≈₹ Round', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFB45309))),
                                    ),
                                  ),
                                ],
                              ],
                            ),

                            const SizedBox(height: 6),

                            // 2. DISCOUNT ROW
                            Wrap(
                              spacing: 5,
                              runSpacing: 5,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text('Disc:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFDC2626))),
                                if (_isEditingDisc)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF2F2),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(color: const Color(0xFFEF4444), width: 1.5),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text('−', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
                                        const SizedBox(width: 2),
                                        SizedBox(
                                          width: 42,
                                          height: 22,
                                          child: TextField(
                                            controller: _customDiscCtrl,
                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                            textAlign: TextAlign.center,
                                            autofocus: true,
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626)),
                                            decoration: const InputDecoration(
                                              hintText: '10',
                                              isDense: true,
                                              contentPadding: EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                                              border: InputBorder.none,
                                            ),
                                          ),
                                        ),
                                        const Text('%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
                                        const SizedBox(width: 4),
                                        InkWell(
                                          onTap: () {
                                            final val = double.tryParse(_customDiscCtrl.text.trim());
                                            if (val != null && val > 0) {
                                              _applyDiscountPercent(val);
                                            } else if (val == 0) {
                                              _removeDiscount();
                                            }
                                            setState(() => _isEditingDisc = false);
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(3)),
                                            child: const Icon(Icons.check, size: 12, color: Colors.white),
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        InkWell(
                                          onTap: () => setState(() => _isEditingDisc = false),
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(3)),
                                            child: const Icon(Icons.close, size: 12, color: Color(0xFF64748B)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else ...[
                                  for (final d in [5.0, 10.0, 15.0, 20.0])
                                    InkWell(
                                      onTap: () => _applyDiscountPercent(d),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: (widget.item.discountPercent == d) ? const Color(0xFFDC2626) : const Color(0xFFFEF2F2),
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(color: const Color(0xFFFCA5A5)),
                                        ),
                                        child: Text(
                                          '-${d.toInt()}%',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: (widget.item.discountPercent == d) ? Colors.white : const Color(0xFFDC2626),
                                          ),
                                        ),
                                      ),
                                    ),
                                  InkWell(
                                    onTap: () {
                                      _customDiscCtrl.text = (widget.item.discountPercent != null && widget.item.discountPercent! > 0)
                                          ? ((widget.item.discountPercent == widget.item.discountPercent!.roundToDouble())
                                              ? widget.item.discountPercent!.toInt().toString()
                                              : widget.item.discountPercent!.toString())
                                          : '';
                                      setState(() {
                                        _isEditingDisc = true;
                                        _isEditingMargin = false;
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEE2E2),
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(color: const Color(0xFFF87171)),
                                      ),
                                      child: Text(
                                        (widget.item.discountPercent != null && ![5.0, 10.0, 15.0, 20.0].contains(widget.item.discountPercent))
                                            ? '-${widget.item.discountPercent! % 1 == 0 ? widget.item.discountPercent!.toInt() : widget.item.discountPercent}%'
                                            : '-% Custom',
                                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFB91C1C)),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),

                // ROW TOTAL BOX (Screenshot 3)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Optional GST rate selector + Bill me Add / Sirf Dikhana Pill Switch
                      if (!isWithoutGst)
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('GST: ', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                                  DropdownButtonHideUnderline(
                                    child: DropdownButton<double>(
                                      value: [0.0, 5.0, 12.0, 18.0, 28.0].contains(_gstRate) ? _gstRate : 18.0,
                                      isDense: true,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                      items: [0.0, 5.0, 12.0, 18.0, 28.0]
                                          .map((r) => DropdownMenuItem(value: r, child: Text(r == 0 ? (widget.item.isGstInclusive ? '0% inc.' : '0%') : '${r.toInt()}%')))
                                          .toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _gstRate = val;
                                            if (val == 0.0) {
                                              _isGstAdded = false;
                                            }
                                          });
                                          _notifyChange();
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              if (!widget.item.isGstInclusive)
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      InkWell(
                                        onTap: () {
                                          if (_gstRate == 0.0) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(
                                                content: Text('Pehle 5%, 12%, 18% ya 28% GST rate chunein!'),
                                                duration: Duration(seconds: 2),
                                              ),
                                            );
                                            return;
                                          }
                                          if (!_isGstAdded) {
                                            setState(() => _isGstAdded = true);
                                            _notifyChange();
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          color: _isGstAdded ? const Color(0xFF16A34A) : Colors.white,
                                          child: Text(
                                            '${_isGstAdded ? '✓ ' : ''}Bill me Add',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: _isGstAdded ? Colors.white : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Container(width: 1, height: 18, color: const Color(0xFFE2E8F0)),
                                      InkWell(
                                        onTap: () {
                                          if (_isGstAdded) {
                                            setState(() => _isGstAdded = false);
                                            _notifyChange();
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          color: !_isGstAdded ? const Color(0xFFD97706) : Colors.white,
                                          child: Text(
                                            '${!_isGstAdded ? '✓ ' : ''}Sirf Dikhana',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: !_isGstAdded ? Colors.white : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        )
                      else
                        const SizedBox.shrink(),

                      const SizedBox(width: 8),

                      // Row Total Value
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('Row Total:', style: TextStyle(fontSize: 9.5, color: Color(0xFF64748B))),
                          Text(
                            '₹ ${rowTotal.toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF047857)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

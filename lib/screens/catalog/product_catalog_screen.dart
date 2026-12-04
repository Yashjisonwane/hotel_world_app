import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import '../../constants/app_colors.dart';
import '../../constants/api_constants.dart';
import '../../models/product.dart';
import '../../services/pricing_engine.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/auth_provider.dart';

class ProductCatalogScreen extends StatefulWidget {
  const ProductCatalogScreen({super.key});

  @override
  State<ProductCatalogScreen> createState() => _ProductCatalogScreenState();
}

class _ProductCatalogScreenState extends State<ProductCatalogScreen> {
  final _searchCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 250) {
        context.read<ProductProvider>().loadMore();
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      context.read<ProductProvider>().search(query);
    });
  }

  Future<void> _forceRefreshCatalog(ProductProvider prodProv, String backendUrl) async {
    for (final p in prodProv.products) {
      final url = ApiConstants.resolveImageUrl(p.imageUrl, backendUrl);
      if (url.isNotEmpty) {
        await CachedNetworkImage.evictFromCache(url);
      }
    }
    await prodProv.fetchProducts(refresh: true);
  }

  void _showProductPhotoDialog(Product p, String backendUrl, AuthProvider auth) {
    final imgUrl = ApiConstants.resolveImageUrl(p.imageUrl, backendUrl);
    final canEdit = auth.isAdmin || auth.canManageCatalog;

    showDialog(
      context: context,
      builder: (dCtx) {
        bool isUploading = false;
        return StatefulBuilder(
          builder: (sCtx, setDState) {
            Future<void> pickAndUpload(ImageSource source) async {
              final picker = ImagePicker();
              final picked = await picker.pickImage(source: source, imageQuality: 85);
              if (picked == null) return;
              setDState(() => isUploading = true);
              final oldUrl = ApiConstants.resolveImageUrl(p.imageUrl, backendUrl);
              final ok = await context.read<ProductProvider>().saveProduct(
                    id: p.id,
                    name: p.name,
                    itemCode: p.itemCode,
                    category: p.category,
                    sellingPrice: p.sellingPrice,
                    purchasePrice: p.purchasePrice,
                    mrp: p.mrp,
                    unit: p.unit,
                    taxRate: p.taxRate,
                    description: p.description,
                    photoFile: File(picked.path),
                  );
              if (oldUrl.isNotEmpty) {
                await CachedNetworkImage.evictFromCache(oldUrl);
              }
              if (sCtx.mounted) setDState(() => isUploading = false);
              if (ok && mounted) {
                if (dCtx.mounted) Navigator.pop(dCtx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Product photo update ho gaya!'), backgroundColor: AppColors.success),
                );
              }
            }

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.pop(dCtx),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 260,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: isUploading
                            ? const Center(child: CircularProgressIndicator(color: AppColors.primary500))
                            : imgUrl.isNotEmpty
                                ? InteractiveViewer(
                                    minScale: 0.8,
                                    maxScale: 4.0,
                                    child: CachedNetworkImage(
                                      imageUrl: imgUrl,
                                      fit: BoxFit.contain,
                                      placeholder: (_, __) => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                      errorWidget: (_, __, ___) => const Center(
                                        child: Icon(Icons.broken_image_outlined, size: 48, color: AppColors.slate400),
                                      ),
                                    ),
                                  )
                                : const Center(
                                    child: Icon(Icons.image_not_supported_outlined, size: 48, color: AppColors.slate400),
                                  ),
                      ),
                    ),
                    if (canEdit) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: isUploading ? null : () => pickAndUpload(ImageSource.camera),
                              icon: const Icon(Icons.camera_alt_outlined, size: 16),
                              label: const Text('Camera', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFD97706),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isUploading ? null : () => pickAndUpload(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_outlined, size: 16),
                              label: const Text('Gallery', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          p.itemCode.isNotEmpty ? 'Code: ${p.itemCode}' : p.category,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(dCtx),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F172A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          ),
                          child: const Text('Close', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showPricingCalculatorSheet(Product product) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        int selectedRule = 1;
        // Rule 1 inputs
        double r1Multiplier = 30.0;
        double r1Margin = 15.0;
        // Rule 2 inputs
        double r2BuyDisc = 50.0;
        double r2SellDisc = 10.0;
        // Rule 3 inputs
        double r3CompDisc = 50.0;
        double r3Gst = 5.0;
        double r3Freight = 6.0;
        double r3Margin = 15.0;

        return StatefulBuilder(
          builder: (sCtx, setModalState) {
            Map<String, dynamic> calcResult;
            if (selectedRule == 1) {
              calcResult = PricingEngine.calculateRule1(
                code: product.itemCode,
                multiplier: r1Multiplier,
                marginRate: r1Margin,
              );
            } else if (selectedRule == 2) {
              calcResult = PricingEngine.calculateRule2(
                mrp: product.mrp ?? product.sellingPrice,
                buyingDiscount: r2BuyDisc,
                sellingDiscount: r2SellDisc,
              );
            } else {
              calcResult = PricingEngine.calculateRule3(
                mrp: product.mrp ?? product.sellingPrice,
                companyDiscount: r3CompDisc,
                gstRate: r3Gst,
                freightRate: r3Freight,
                marginRate: r3Margin,
              );
            }

            return Padding(
              padding: const EdgeInsets.all(20.0),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Pricing Engine Calculator', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    Text(product.name, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.slate700)),
                    Text('Item Code: ${product.itemCode} | MRP: ₹${product.mrp ?? 0}', style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                    const SizedBox(height: 14),

                    // Rule selector
                    Row(
                      children: [
                        _buildRuleTab(1, 'Rule 1 (Code)', selectedRule, () => setModalState(() => selectedRule = 1)),
                        const SizedBox(width: 6),
                        _buildRuleTab(2, 'Rule 2 (MRP)', selectedRule, () => setModalState(() => selectedRule = 2)),
                        const SizedBox(width: 6),
                        _buildRuleTab(3, 'Rule 3 (Co.)', selectedRule, () => setModalState(() => selectedRule = 3)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (selectedRule == 1) ...[
                      Text('Multiplier: ${r1Multiplier.toInt()}'),
                      Slider(
                        value: r1Multiplier,
                        min: 1,
                        max: 50,
                        divisions: 49,
                        activeColor: AppColors.primary500,
                        onChanged: (v) => setModalState(() => r1Multiplier = v),
                      ),
                      Text('Margin %: ${r1Margin.toInt()}%'),
                      Slider(
                        value: r1Margin,
                        min: 0,
                        max: 40,
                        divisions: 40,
                        activeColor: AppColors.primary500,
                        onChanged: (v) => setModalState(() => r1Margin = v),
                      ),
                    ] else if (selectedRule == 2) ...[
                      Text('Buying Discount %: ${r2BuyDisc.toInt()}%'),
                      Slider(
                        value: r2BuyDisc,
                        min: 10,
                        max: 70,
                        divisions: 60,
                        activeColor: AppColors.primary500,
                        onChanged: (v) => setModalState(() => r2BuyDisc = v),
                      ),
                      Text('Selling Discount %: ${r2SellDisc.toInt()}%'),
                      Slider(
                        value: r2SellDisc,
                        min: 0,
                        max: 40,
                        divisions: 40,
                        activeColor: AppColors.primary500,
                        onChanged: (v) => setModalState(() => r2SellDisc = v),
                      ),
                    ] else ...[
                      Text('Company Discount %: ${r3CompDisc.toInt()}%'),
                      Slider(
                        value: r3CompDisc,
                        min: 10,
                        max: 70,
                        divisions: 60,
                        activeColor: AppColors.primary500,
                        onChanged: (v) => setModalState(() => r3CompDisc = v),
                      ),
                      Text('Margin %: ${r3Margin.toInt()}%'),
                      Slider(
                        value: r3Margin,
                        min: 0,
                        max: 30,
                        divisions: 30,
                        activeColor: AppColors.primary500,
                        onChanged: (v) => setModalState(() => r3Margin = v),
                      ),
                    ],

                    const SizedBox(height: 14),
                    // Result box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.slate950,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            calcResult['summary'] ?? '',
                            style: const TextStyle(color: AppColors.slate300, fontSize: 12),
                          ),
                          const Divider(color: AppColors.slate700, height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Buying Cost (Cost)', style: TextStyle(color: AppColors.slate400, fontSize: 11)),
                                  Text(PricingEngine.formatCurrency((calcResult['buyingPrice'] as num?)?.toDouble() ?? 0.0),
                                      style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  const Text('Selling Rate (Final)', style: TextStyle(color: AppColors.primary400, fontSize: 11)),
                                  Text(PricingEngine.formatCurrency((calcResult['sellingPrice'] as num?)?.toDouble() ?? 0.0),
                                      style: const TextStyle(color: AppColors.primary400, fontWeight: FontWeight.bold, fontSize: 18)),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRuleTab(int ruleNum, String label, int current, VoidCallback onTap) {
    final isSelected = ruleNum == current;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary500 : AppColors.slate100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isSelected ? AppColors.slate950 : AppColors.slate700,
            ),
          ),
        ),
      ),
    );
  }

  void _showAddEditProductModal({Product? product}) {
    final nameCtrl = TextEditingController(text: product?.name ?? '');
    final codeCtrl = TextEditingController(text: product?.itemCode ?? '');
    final priceCtrl = TextEditingController(text: product != null && product.sellingPrice > 0 ? product.sellingPrice.toStringAsFixed(2) : '');
    final mrpCtrl = TextEditingController(text: product?.mrp != null ? product!.mrp!.toStringAsFixed(2) : '');
    final descCtrl = TextEditingController(text: product?.description ?? '');
    String category = product?.category ?? 'General';
    String unit = product?.unit ?? 'Pcs';
    double taxRate = product?.taxRate ?? 18.0;
    File? selectedPhoto;
    final backendUrl = context.read<SettingsProvider>().backendUrl;
    final existingImgUrl = ApiConstants.resolveImageUrl(product?.imageUrl, backendUrl);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dCtx, setMState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(dCtx).viewInsets.bottom + 20,
                left: 20,
                right: 20,
                top: 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product != null ? 'Edit Product' : 'Add New Product',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 14),

                    // Photo selector
                    Center(
                      child: InkWell(
                        onTap: () async {
                          final picker = ImagePicker();
                          final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
                          if (picked != null) {
                            setMState(() => selectedPhoto = File(picked.path));
                          }
                        },
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: AppColors.slate100,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.slate300),
                          ),
                          child: selectedPhoto != null
                              ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(selectedPhoto!, fit: BoxFit.cover))
                              : existingImgUrl.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: CachedNetworkImage(
                                        imageUrl: existingImgUrl,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) => const Icon(Icons.add_a_photo, color: AppColors.slate500, size: 28),
                                      ),
                                    )
                                  : const Icon(Icons.add_a_photo, color: AppColors.slate500, size: 28),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Product Name *')),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Item Code / SKU'))),
                        const SizedBox(width: 10),
                        Expanded(child: TextField(controller: priceCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Selling Price (₹) *'))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: mrpCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'MRP (₹)'))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: unit,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Unit'),
                            items: ['Pcs', 'Set', 'Nos', 'Kg', 'Mtr', 'Box', 'Pair'].map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                            onChanged: (val) {
                              if (val != null) setMState(() => unit = val);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          final price = double.tryParse(priceCtrl.text) ?? 0.0;
                          if (name.isEmpty) return;

                          final success = await context.read<ProductProvider>().saveProduct(
                                id: product?.id,
                                name: name,
                                itemCode: codeCtrl.text.trim(),
                                category: category,
                                sellingPrice: price,
                                mrp: double.tryParse(mrpCtrl.text),
                                unit: unit,
                                taxRate: taxRate,
                                description: descCtrl.text.trim(),
                                photoFile: selectedPhoto,
                              );
                          if (success && mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Product successfully save ho gaya!'), backgroundColor: AppColors.success),
                            );
                          }
                        },
                        child: Text(product != null ? 'Update Product' : 'Add to Catalog'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final prodProv = context.watch<ProductProvider>();
    final settingsProv = context.watch<SettingsProvider>();
    final auth = context.watch<AuthProvider>();
    final backendUrl = settingsProv.backendUrl;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false, // NO HAMBURGER SIDEBAR
        title: const Text('PRODUCT CATALOG'),
        actions: [
          if (auth.isAdmin || auth.canManageCatalog)
            TextButton.icon(
              icon: const Icon(Icons.add, size: 18, color: AppColors.primary400),
              label: const Text('Add Product', style: TextStyle(color: AppColors.primary400, fontWeight: FontWeight.bold, fontSize: 13)),
              onPressed: () => _showAddEditProductModal(),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _forceRefreshCatalog(prodProv, backendUrl),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search & Category Filter
          Container(
            padding: const EdgeInsets.all(12),
            color: AppColors.white,
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search 7,900+ products by name, code...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              _onSearchChanged('');
                            },
                          )
                        : null,
                  ),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 40,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: prodProv.categories.length,
                    itemBuilder: (ctx, idx) {
                      final cat = prodProv.categories[idx];
                      final isSelected = prodProv.selectedCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: isSelected,
                          selectedColor: AppColors.primary500,
                          labelStyle: TextStyle(
                            color: isSelected ? AppColors.slate950 : AppColors.slate700,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            fontSize: 11,
                          ),
                          onSelected: (val) {
                            if (val) prodProv.setCategory(cat);
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const Divider(),

          // Products List
          Expanded(
            child: prodProv.isLoading && prodProv.products.isEmpty
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary500))
                : prodProv.products.isEmpty
                    ? const Center(child: Text('No products found.'))
                    : RefreshIndicator(
                        onRefresh: () => _forceRefreshCatalog(prodProv, backendUrl),
                        child: ListView.separated(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(12),
                          itemCount: prodProv.products.length + (prodProv.isLoading ? 1 : 0),
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            if (idx >= prodProv.products.length) {
                              return const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(16.0),
                                  child: CircularProgressIndicator(color: AppColors.primary500),
                                ),
                              );
                            }

                            final p = prodProv.products[idx];
                            final imgUrl = ApiConstants.resolveImageUrl(p.imageUrl, backendUrl);

                            return Card(
                              margin: EdgeInsets.zero,
                              elevation: 1,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // 1. Photo Thumbnail (Tap to inspect / update photo like Web)
                                    InkWell(
                                      onTap: () => _showProductPhotoDialog(p, backendUrl, auth),
                                      borderRadius: BorderRadius.circular(8),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          width: 54,
                                          height: 54,
                                          color: const Color(0xFFF1F5F9),
                                          child: imgUrl.isNotEmpty
                                              ? CachedNetworkImage(
                                                  imageUrl: imgUrl,
                                                  fit: BoxFit.cover,
                                                  placeholder: (_, __) => const Center(
                                                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                                                  ),
                                                  errorWidget: (_, __, ___) => const Icon(
                                                    Icons.camera_alt_outlined,
                                                    color: AppColors.slate400,
                                                    size: 22,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.camera_alt_outlined,
                                                  color: AppColors.slate400,
                                                  size: 22,
                                                ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // 2. Full Width Content Column
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Title gets full remaining width!
                                          Text(
                                            p.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                              color: Color(0xFF0F172A),
                                              height: 1.25,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 3),

                                          // Code & Category Row
                                          Row(
                                            children: [
                                              if (p.itemCode.isNotEmpty) ...[
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFF1F5F9),
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: Text(
                                                    p.itemCode,
                                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                              ],
                                              Flexible(
                                                child: Text(
                                                  p.category,
                                                  style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),

                                          // Price & Actions Row
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                                textBaseline: TextBaseline.alphabetic,
                                                children: [
                                                  Text(
                                                    PricingEngine.formatCurrency(p.sellingPrice),
                                                    style: const TextStyle(
                                                      fontSize: 14.5,
                                                      fontWeight: FontWeight.w900,
                                                      color: Color(0xFF0F172A),
                                                    ),
                                                  ),
                                                  Text(
                                                    ' / ${p.unit}',
                                                    style: const TextStyle(fontSize: 11, color: AppColors.slate500, fontWeight: FontWeight.w600),
                                                  ),
                                                ],
                                              ),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  InkWell(
                                                    onTap: () => _showPricingCalculatorSheet(p),
                                                    borderRadius: BorderRadius.circular(6),
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFEFF6FF),
                                                        borderRadius: BorderRadius.circular(6),
                                                        border: Border.all(color: const Color(0xFFBFDBFE)),
                                                      ),
                                                      child: const Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Icon(Icons.calculate_outlined, color: Color(0xFF1D4ED8), size: 14),
                                                          SizedBox(width: 3),
                                                          Text(
                                                            'Rules',
                                                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8)),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  if (auth.isAdmin || auth.canManageCatalog) ...[
                                                    const SizedBox(width: 4),
                                                    SizedBox(
                                                      width: 28,
                                                      height: 28,
                                                      child: PopupMenuButton<String>(
                                                        padding: EdgeInsets.zero,
                                                        icon: const Icon(Icons.more_vert, size: 18, color: Color(0xFF64748B)),
                                                        onSelected: (val) {
                                                          if (val == 'edit') {
                                                            _showAddEditProductModal(product: p);
                                                          } else if (val == 'delete') {
                                                            prodProv.deleteProduct(p.id);
                                                          }
                                                        },
                                                        itemBuilder: (_) => const [
                                                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                                                          PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: AppColors.error))),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}


import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import '../../constants/app_colors.dart';
import '../../constants/api_constants.dart';
import '../../models/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/api_service.dart';

const List<String> _showroomDefaultCategories = [
  'Cookpots, Patila & Handi',
  'Chafing Dishes & Buffet',
  'Fry Pans & Cookware',
  'Tamba & Brass (Copper)',
  'Thali Sets & Platters',
  'Cutlery & Tableware',
  'Burners & Bhatti',
  'Counters & Tables',
  'Dustbins & Housekeeping',
  'Barware & Glassware',
  'Commercial Kitchenware',
  'Kitchen Equipment',
  'General',
];

const List<String> _showroomUnits = ['Pcs', 'Set', 'Pair', 'Kg', 'Dozen', 'Ltr', 'Box', 'Sq.Ft'];

class ShowroomManagerScreen extends StatefulWidget {
  const ShowroomManagerScreen({super.key});

  @override
  State<ShowroomManagerScreen> createState() => _ShowroomManagerScreenState();
}

class _ShowroomManagerScreenState extends State<ShowroomManagerScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<Product> _products = [];
  List<String> _categories = ['ALL', ..._showroomDefaultCategories];
  String _selectedCategory = 'ALL';
  String _showroomFilter = 'ALL'; // ALL, YES, NO
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalProducts = 0;
  bool _isLoading = false;

  final Set<int> _selectedIds = {};
  bool _isClearingPhotos = false;
  bool _isBulkShowroomUpdating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCategories();
      _fetchProducts(page: 1);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final api = context.read<ApiService>();
      final cats = await api.getCategories();
      final merged = <String>{..._showroomDefaultCategories, ...cats}
          .where((c) => c.trim().isNotEmpty && c.toUpperCase() != 'ALL')
          .toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      if (mounted) {
        setState(() {
          _categories = ['ALL', ...merged];
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchProducts({int page = 1}) async {
    setState(() => _isLoading = true);
    try {
      final api = context.read<ApiService>();
      final res = await api.getProducts(
        page: page,
        limit: 50,
        search: _searchCtrl.text.trim(),
        category: _selectedCategory,
        showroom: _showroomFilter,
      );
      if (mounted) {
        setState(() {
          _products = (res['products'] as List<Product>);
          _totalProducts = res['total'] as int? ?? _products.length;
          _totalPages = res['totalPages'] as int? ?? 1;
          _currentPage = page;
          _selectedIds.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load showroom items: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String val) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _fetchProducts(page: 1);
    });
  }

  Future<void> _toggleShowroom(Product p) async {
    final nextVal = !p.showInShowroom;
    setState(() {
      _products = _products.map((it) => it.id == p.id ? it.copyWith(showInShowroom: nextVal) : it).toList();
    });
    try {
      final ok = await context.read<ApiService>().toggleProductShowroom(p.id, nextVal);
      if (!ok) throw Exception('Toggle failed');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(nextVal ? 'Showroom ON: ${p.name}' : 'Showroom Hidden: ${p.name}'),
            backgroundColor: nextVal ? AppColors.success : AppColors.slate700,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _products = _products.map((it) => it.id == p.id ? it.copyWith(showInShowroom: p.showInShowroom) : it).toList();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _bulkClearPhotos() async {
    if (_selectedIds.isEmpty || _isClearingPhotos) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Selected Photos?'),
        content: Text('Select kiye huye ${_selectedIds.length} items ki photos ek saath hatayein?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Photos'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _isClearingPhotos = true);
    try {
      final cleared = await context.read<ApiService>().clearProductPhotos(_selectedIds.toList());
      if (mounted) {
        setState(() {
          _products = _products.map((it) {
            if (_selectedIds.contains(it.id)) {
              return Product(
                id: it.id,
                itemCode: it.itemCode,
                name: it.name,
                category: it.category,
                sellingPrice: it.sellingPrice,
                purchasePrice: it.purchasePrice,
                mrp: it.mrp,
                unit: it.unit,
                taxRate: it.taxRate,
                hsnCode: it.hsnCode,
                imageUrl: '',
                description: it.description,
                specification: it.specification,
                size: it.size,
                sourceFile: it.sourceFile,
                inStock: it.inStock,
                showInShowroom: it.showInShowroom,
              );
            }
            return it;
          }).toList();
          _selectedIds.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$cleared items ki photos hat gayi!'), backgroundColor: AppColors.success),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isClearingPhotos = false);
    }
  }

  Future<void> _bulkToggleShowroom(bool showInShowroom) async {
    if (_selectedIds.isEmpty || _isBulkShowroomUpdating) return;
    setState(() => _isBulkShowroomUpdating = true);
    try {
      final updated = await context.read<ApiService>().bulkSetShowroomVisibility(
        productIds: _selectedIds.toList(),
        showInShowroom: showInShowroom,
      );
      if (mounted) {
        setState(() {
          _products = _products.map((it) => _selectedIds.contains(it.id) ? it.copyWith(showInShowroom: showInShowroom) : it).toList();
          _selectedIds.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(showInShowroom ? '$updated items Showroom ON ho gaye!' : '$updated items Showroom se hidden ho gaye!'),
            backgroundColor: AppColors.success,
          ),
        );
        if (_showroomFilter != 'ALL') {
          _fetchProducts(page: _currentPage);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isBulkShowroomUpdating = false);
    }
  }

  Future<void> _hideOldQuotationItems() async {
    if (_isBulkShowroomUpdating) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hide Old Quotation Items?'),
        content: const Text('Quotation se auto-create hue sabhi purane products ko Showroom se hide karein? (Ye Product Catalog mein safe rahenge.)'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hide All'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _isBulkShowroomUpdating = true);
    try {
      final updated = await context.read<ApiService>().bulkSetShowroomVisibility(
        scope: 'QUOTATION_ITEMS',
        showInShowroom: false,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(updated > 0 ? '$updated quotation items Showroom se hide ho gaye!' : 'Sabhi quotation items pehle se hidden hain.'),
            backgroundColor: AppColors.success,
          ),
        );
        _fetchProducts(page: 1);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isBulkShowroomUpdating = false);
    }
  }

  Future<void> _confirmDelete(Product p) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Item Delete Karein?'),
        content: Text('Kya aap "${p.name}" ko delete karna chahte hain?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await context.read<ApiService>().deleteProduct(p.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${p.name}" delete ho gaya'), backgroundColor: AppColors.success),
        );
        _fetchProducts(page: _currentPage);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete error: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  void _openAddEditModal({Product? product}) {
    final api = context.read<ApiService>();
    final backendUrl = context.read<SettingsProvider>().backendUrl;
    final nameCtrl = TextEditingController(text: product?.name ?? '');
    final sizeCtrl = TextEditingController(text: product?.size ?? '');
    final descCtrl = TextEditingController(text: product?.description ?? '');
    final webSearchCtrl = TextEditingController(text: product?.name ?? '');

    String selectedCategory = (product?.category.isNotEmpty == true) ? product!.category : 'Commercial Kitchenware';
    String selectedUnit = _showroomUnits.contains(product?.unit) ? product!.unit : 'Pcs';
    String currentImageUrl = product?.imageUrl ?? '';
    bool showInShowroom = product?.showInShowroom ?? true;
    bool isCustomCategory = false;
    final customCatCtrl = TextEditingController();

    bool isSaving = false;
    bool isUploadingPhoto = false;
    bool isFixingSpelling = false;
    bool isSearchingPhotos = false;
    List<Map<String, String>> photoOptions = [];

    final availableCats = <String>{
      ..._showroomDefaultCategories,
      ..._categories.where((c) => c != 'ALL'),
      selectedCategory,
    }.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sCtx, setModalState) {
            Future<void> pickImage(ImageSource src) async {
              final picker = ImagePicker();
              final picked = await picker.pickImage(source: src, maxWidth: 1200, imageQuality: 85);
              if (picked == null) return;
              setModalState(() => isUploadingPhoto = true);
              try {
                final url = await api.uploadProductPhoto(File(picked.path), productId: product?.id);
                if (url != null && url.isNotEmpty) {
                  setModalState(() => currentImageUrl = url);
                }
              } catch (e) {
                if (sCtx.mounted) {
                  ScaffoldMessenger.of(sCtx).showSnackBar(
                    SnackBar(content: Text('Photo upload error: $e'), backgroundColor: AppColors.error),
                  );
                }
              } finally {
                setModalState(() => isUploadingPhoto = false);
              }
            }

            Future<void> searchWebPhotos() async {
              final q = webSearchCtrl.text.trim().isNotEmpty ? webSearchCtrl.text.trim() : nameCtrl.text.trim();
              if (q.isEmpty) return;
              setModalState(() => isSearchingPhotos = true);
              try {
                final opts = await api.findPhotoOptions(
                  name: nameCtrl.text.trim(),
                  category: selectedCategory,
                  customQuery: q,
                );
                setModalState(() => photoOptions = opts);
              } catch (e) {
                if (sCtx.mounted) {
                  ScaffoldMessenger.of(sCtx).showSnackBar(
                    SnackBar(content: Text('Photo search error: $e'), backgroundColor: AppColors.error),
                  );
                }
              } finally {
                setModalState(() => isSearchingPhotos = false);
              }
            }

            Future<void> fixSpelling() async {
              final raw = nameCtrl.text.trim();
              if (raw.isEmpty) return;
              setModalState(() => isFixingSpelling = true);
              try {
                final res = await api.fixShowroomSpelling(raw);
                final fixed = res['fixedName']?.toString() ?? raw;
                setModalState(() {
                  nameCtrl.text = fixed;
                  if (webSearchCtrl.text.trim().isEmpty || webSearchCtrl.text.trim() == raw) {
                    webSearchCtrl.text = fixed;
                  }
                });
              } catch (_) {} finally {
                setModalState(() => isFixingSpelling = false);
              }
            }

            Future<void> saveItem() async {
              final cleanName = nameCtrl.text.trim();
              if (cleanName.isEmpty) return;
              final finalCat = isCustomCategory && customCatCtrl.text.trim().isNotEmpty
                  ? customCatCtrl.text.trim()
                  : selectedCategory;

              setModalState(() => isSaving = true);
              try {
                if (product != null) {
                  await api.updateShowroomDetails(product.id, {
                    'name': cleanName,
                    'category': finalCat,
                    'size': sizeCtrl.text.trim(),
                    'unit': selectedUnit,
                    'description': descCtrl.text.trim(),
                    'imageUrl': currentImageUrl,
                    'showInShowroom': showInShowroom,
                  });
                } else {
                  await api.createProduct({
                    'itemCode': 'SR-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
                    'name': cleanName,
                    'category': finalCat,
                    'size': sizeCtrl.text.trim(),
                    'unit': selectedUnit,
                    'description': descCtrl.text.trim(),
                    'imageUrl': currentImageUrl,
                    'showInShowroom': showInShowroom,
                    'sellingPrice': 0,
                  });
                }
                if (ctx.mounted) Navigator.pop(ctx);
                _fetchProducts(page: _currentPage);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(product != null ? 'Showroom item updated!' : 'Showroom item added!'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              } catch (e) {
                if (sCtx.mounted) {
                  ScaffoldMessenger.of(sCtx).showSnackBar(
                    SnackBar(content: Text('Save failed: $e'), backgroundColor: AppColors.error),
                  );
                }
              } finally {
                if (sCtx.mounted) setModalState(() => isSaving = false);
              }
            }

            final resolvedImg = ApiConstants.resolveImageUrl(currentImageUrl, backendUrl);

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          product != null ? 'Edit Showroom Item & Photo' : 'Add Showroom Item',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const Divider(height: 12),

                    // 1. Product Name + Fix Spelling
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(labelText: 'Product Name *', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: isFixingSpelling ? null : fixSpelling,
                          icon: isFixingSpelling
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.auto_fix_high, size: 16),
                          label: const Text('Spelling', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 2. Current Photo + Camera / Gallery / Clear
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.slate50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.slate200),
                                ),
                                child: resolvedImg.isNotEmpty
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(7),
                                        child: CachedNetworkImage(
                                          imageUrl: resolvedImg,
                                          fit: BoxFit.contain,
                                          errorWidget: (_, __, ___) => const Icon(Icons.broken_image, color: AppColors.slate400),
                                        ),
                                      )
                                    : const Icon(Icons.image_outlined, color: AppColors.slate400, size: 28),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        backgroundColor: const Color(0xFF0F172A),
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: isUploadingPhoto ? null : () => pickImage(ImageSource.camera),
                                      icon: const Icon(Icons.camera_alt, size: 15),
                                      label: const Text('Camera', style: TextStyle(fontSize: 11.5)),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: isUploadingPhoto ? null : () => pickImage(ImageSource.gallery),
                                      icon: const Icon(Icons.photo_library, size: 15),
                                      label: const Text('Gallery', style: TextStyle(fontSize: 11.5)),
                                    ),
                                    if (currentImageUrl.isNotEmpty)
                                      TextButton(
                                        onPressed: () => setModalState(() => currentImageUrl = ''),
                                        child: const Text('Remove Photo', style: TextStyle(color: AppColors.error, fontSize: 11.5)),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // Web Photo Search
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: webSearchCtrl,
                                  decoration: const InputDecoration(
                                    hintText: 'Google / Catalog photo search...',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              ElevatedButton(
                                onPressed: isSearchingPhotos ? null : searchWebPhotos,
                                child: isSearchingPhotos
                                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Text('Find Photos', style: TextStyle(fontSize: 11.5)),
                              ),
                            ],
                          ),
                          if (photoOptions.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 76,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: photoOptions.length,
                                separatorBuilder: (_, __) => const SizedBox(width: 6),
                                itemBuilder: (_, i) {
                                  final opt = photoOptions[i];
                                  final u = opt['url'] ?? '';
                                  final thumb = opt['thumb'] ?? u;
                                  final selected = u == currentImageUrl;
                                  return GestureDetector(
                                    onTap: () => setModalState(() => currentImageUrl = u),
                                    child: Container(
                                      width: 72,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: selected ? AppColors.primary600 : AppColors.slate300,
                                          width: selected ? 2.5 : 1,
                                        ),
                                      ),
                                      padding: const EdgeInsets.all(3),
                                      child: CachedNetworkImage(
                                        imageUrl: ApiConstants.resolveImageUrl(thumb, backendUrl),
                                        fit: BoxFit.contain,
                                        errorWidget: (_, __, ___) => const Icon(Icons.broken_image, size: 18, color: AppColors.slate400),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 3. Category
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Category', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        TextButton(
                          onPressed: () => setModalState(() => isCustomCategory = !isCustomCategory),
                          child: Text(isCustomCategory ? 'List se chunein' : '+ Nayi Category', style: const TextStyle(fontSize: 11.5)),
                        ),
                      ],
                    ),
                    if (isCustomCategory)
                      TextField(
                        controller: customCatCtrl,
                        decoration: const InputDecoration(hintText: 'Category likhein...', isDense: true),
                      )
                    else
                      DropdownButtonFormField<String>(
                        value: availableCats.contains(selectedCategory) ? selectedCategory : availableCats.first,
                        isExpanded: true,
                        decoration: const InputDecoration(isDense: true),
                        items: availableCats.map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => selectedCategory = v);
                        },
                      ),
                    const SizedBox(height: 10),

                    // 4. Size & Unit
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: sizeCtrl,
                            decoration: const InputDecoration(labelText: 'Size (Optional)', hintText: 'e.g. 12 inch', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedUnit,
                            decoration: const InputDecoration(labelText: 'Unit', isDense: true),
                            items: _showroomUnits.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => selectedUnit = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Description / Specs (Optional)', isDense: true),
                    ),
                    const SizedBox(height: 10),

                    // 5. Showroom Switch
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show in Public Showroom', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold)),
                      activeColor: AppColors.success,
                      value: showInShowroom,
                      onChanged: (v) => setModalState(() => showInShowroom = v),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: isSaving ? null : saveItem,
                        child: isSaving
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text(product != null ? 'Save Changes' : 'Add to Showroom', style: const TextStyle(fontWeight: FontWeight.bold)),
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
    final auth = context.watch<AuthProvider>();
    final backendUrl = context.watch<SettingsProvider>().backendUrl;
    final canManage = auth.isAdmin || auth.canManageCatalog;

    if (!canManage) {
      return Scaffold(
        appBar: AppBar(title: const Text('SHOWROOM MANAGER')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 48, color: AppColors.primary500),
                SizedBox(height: 12),
                Text('Showroom Manager Locked', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                SizedBox(height: 6),
                Text(
                  'Sirf Admin ya Catalog Edit permission wale staff hi Showroom edit kar sakte hain.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.slate600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('SHOWROOM ($_totalProducts)'),
        actions: [
          if (_selectedIds.isNotEmpty) ...[
            IconButton(
              tooltip: 'Showroom ON (${_selectedIds.length})',
              onPressed: _isBulkShowroomUpdating ? null : () => _bulkToggleShowroom(true),
              icon: const Icon(Icons.visibility_outlined, color: Color(0xFF86EFAC)),
            ),
            IconButton(
              tooltip: 'Hide Showroom (${_selectedIds.length})',
              onPressed: _isBulkShowroomUpdating ? null : () => _bulkToggleShowroom(false),
              icon: const Icon(Icons.visibility_off_outlined, color: Color(0xFFFDE68A)),
            ),
            TextButton.icon(
              onPressed: _isClearingPhotos ? null : _bulkClearPhotos,
              icon: const Icon(Icons.hide_image_outlined, color: Color(0xFFFCA5A5), size: 18),
              label: Text('Clear (${_selectedIds.length})', style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.bold)),
            ),
          ] else
            IconButton(
              tooltip: 'Hide Old Quotation Items',
              onPressed: _isBulkShowroomUpdating ? null : _hideOldQuotationItems,
              icon: const Icon(Icons.layers_clear_outlined),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _fetchProducts(page: _currentPage),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.white,
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search showroom item name or category...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              _fetchProducts(page: 1);
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _categories.contains(_selectedCategory) ? _selectedCategory : 'ALL',
                        isExpanded: true,
                        decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                        items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c == 'ALL' ? 'All Categories' : c, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)))).toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _selectedCategory = v);
                            _fetchProducts(page: 1);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _showroomFilter,
                      items: const [
                        DropdownMenuItem(value: 'ALL', child: Text('All', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                        DropdownMenuItem(value: 'YES', child: Text('Showroom ON', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.success))),
                        DropdownMenuItem(value: 'NO', child: Text('Hidden', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate600))),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _showroomFilter = v);
                          _fetchProducts(page: 1);
                        }
                      },
                    ),
                  ],
                ),
                if (_products.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        onTap: () {
                          setState(() {
                            final allSel = _products.every((p) => _selectedIds.contains(p.id));
                            if (allSel) {
                              _selectedIds.clear();
                            } else {
                              _selectedIds.addAll(_products.map((p) => p.id));
                            }
                          });
                        },
                        child: Row(
                          children: [
                            Checkbox(
                              value: _products.isNotEmpty && _products.every((p) => _selectedIds.contains(p.id)),
                              onChanged: (_) {
                                setState(() {
                                  final allSel = _products.every((p) => _selectedIds.contains(p.id));
                                  if (allSel) {
                                    _selectedIds.clear();
                                  } else {
                                    _selectedIds.addAll(_products.map((p) => p.id));
                                  }
                                });
                              },
                              visualDensity: VisualDensity.compact,
                            ),
                            Text('Select All (${_products.length})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                      Text('Page $_currentPage / $_totalPages', style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading && _products.isEmpty
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary500))
                : _products.isEmpty
                    ? const Center(child: Text('Koi Item Nahi Mila', style: TextStyle(fontWeight: FontWeight.bold)))
                    : RefreshIndicator(
                        onRefresh: () => _fetchProducts(page: _currentPage),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _products.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final p = _products[idx];
                            final imgUrl = ApiConstants.resolveImageUrl(p.imageUrl, backendUrl);
                            final isSelected = _selectedIds.contains(p.id);
                            return Card(
                              margin: EdgeInsets.zero,
                              color: isSelected ? const Color(0xFFF0F9FF) : Colors.white,
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Checkbox(
                                          value: isSelected,
                                          visualDensity: VisualDensity.compact,
                                          onChanged: (v) {
                                            setState(() {
                                              if (v == true) {
                                                _selectedIds.add(p.id);
                                              } else {
                                                _selectedIds.remove(p.id);
                                              }
                                            });
                                          },
                                        ),
                                        GestureDetector(
                                          onTap: () => _openAddEditModal(product: p),
                                          child: Container(
                                            width: 54,
                                            height: 54,
                                            decoration: BoxDecoration(
                                              color: AppColors.slate50,
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(color: AppColors.slate200),
                                            ),
                                            child: imgUrl.isNotEmpty
                                                ? ClipRRect(
                                                    borderRadius: BorderRadius.circular(7),
                                                    child: CachedNetworkImage(
                                                      imageUrl: imgUrl,
                                                      fit: BoxFit.contain,
                                                      errorWidget: (_, __, ___) => const Icon(Icons.camera_alt_outlined, color: AppColors.slate400, size: 20),
                                                    ),
                                                  )
                                                : const Icon(Icons.camera_alt_outlined, color: AppColors.slate400, size: 20),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: InkWell(
                                            onTap: () => _openAddEditModal(product: p),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                                const SizedBox(height: 3),
                                                Wrap(
                                                  spacing: 6,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(4)),
                                                      child: Text(p.category, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.slate700)),
                                                    ),
                                                    if (p.size != null && p.size!.isNotEmpty)
                                                      Text('• ${p.size}', style: const TextStyle(fontSize: 11, color: AppColors.slate600)),
                                                    Text('• ${p.unit}', style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 14),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        InkWell(
                                          onTap: () => _toggleShowroom(p),
                                          borderRadius: BorderRadius.circular(20),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: p.showInShowroom ? const Color(0xFFF0FDF4) : AppColors.slate100,
                                              borderRadius: BorderRadius.circular(20),
                                              border: Border.all(
                                                color: p.showInShowroom ? const Color(0xFF86EFAC) : AppColors.slate300,
                                              ),
                                            ),
                                            child: Text(
                                              p.showInShowroom ? 'Showroom: ON' : 'Hidden',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                color: p.showInShowroom ? const Color(0xFF15803D) : AppColors.slate600,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                visualDensity: VisualDensity.compact,
                                              ),
                                              onPressed: () => _openAddEditModal(product: p),
                                              icon: const Icon(Icons.edit_outlined, size: 14),
                                              label: const Text('Edit / Photo', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.delete_outline, color: AppColors.error, size: 20),
                                              onPressed: () => _confirmDelete(p),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
          if (_totalPages > 1)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: Colors.white,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    onPressed: _currentPage > 1 && !_isLoading ? () => _fetchProducts(page: _currentPage - 1) : null,
                    icon: const Icon(Icons.chevron_left, size: 18),
                    label: const Text('Prev'),
                  ),
                  Text('Page $_currentPage / $_totalPages', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                  OutlinedButton.icon(
                    onPressed: _currentPage < _totalPages && !_isLoading ? () => _fetchProducts(page: _currentPage + 1) : null,
                    icon: const Icon(Icons.chevron_right, size: 18),
                    label: const Text('Next'),
                  ),
                ],
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary500,
        foregroundColor: AppColors.slate950,
        icon: const Icon(Icons.add),
        label: const Text('Add Item', style: TextStyle(fontWeight: FontWeight.bold)),
        onPressed: () => _openAddEditModal(),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../constants/app_colors.dart';
import '../../constants/api_constants.dart';
import '../../models/customer_inquiry.dart';
import '../../models/quotation_item.dart';
import '../../providers/quotation_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/api_service.dart';
import '../quotation/create_quotation_screen.dart';

class CustomerInquiriesScreen extends StatefulWidget {
  const CustomerInquiriesScreen({super.key});

  @override
  State<CustomerInquiriesScreen> createState() => _CustomerInquiriesScreenState();
}

class _CustomerInquiriesScreenState extends State<CustomerInquiriesScreen> {
  final _searchCtrl = TextEditingController();
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy hh:mm a');
  List<CustomerInquiry> _inquiries = [];
  bool _isLoading = true;
  String _statusFilter = 'PENDING'; // PENDING, NEW, CONTACTED, QUOTED, CLOSED, ALL

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInquiries());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInquiries() async {
    setState(() => _isLoading = true);
    try {
      final list = await context.read<ApiService>().getInquiries();
      if (mounted) setState(() => _inquiries = list);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load customer requests: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _changeStatus(CustomerInquiry inq, String nextStatus) async {
    setState(() {
      _inquiries = _inquiries.map((i) => i.id == inq.id
          ? CustomerInquiry(
              id: i.id,
              refId: i.refId,
              customerName: i.customerName,
              customerPhone: i.customerPhone,
              customerCity: i.customerCity,
              customerAddress: i.customerAddress,
              remarks: i.remarks,
              status: nextStatus,
              createdAt: i.createdAt,
              items: i.items,
            )
          : i).toList();
    });
    try {
      await context.read<ApiService>().updateInquiryStatus(inq.id, nextStatus);
    } catch (_) {}
  }

  Future<void> _deleteInquiry(CustomerInquiry inq) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Request?'),
        content: Text('Delete inquiry #${inq.refId} from ${inq.customerName}?'),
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
      await context.read<ApiService>().deleteInquiry(inq.id);
      if (mounted) {
        setState(() => _inquiries.removeWhere((i) => i.id == inq.id));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Customer request deleted'), backgroundColor: AppColors.success),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _convertToQuotation(CustomerInquiry inq) async {
    final qp = context.read<QuotationProvider>();
    final prefix = context.read<SettingsProvider>().settings.quotePrefix;
    qp.initNewQuotation(prefix: prefix.isNotEmpty ? prefix : 'HW/26-27/');
    qp.setCustomerDetails(
      name: inq.customerName,
      phone: inq.customerPhone,
      address: [inq.customerAddress, inq.customerCity].where((e) => e != null && e.trim().isNotEmpty).join(', '),
    );

    final mappedItems = inq.items.asMap().entries.map((entry) {
      final idx = entry.key;
      final it = entry.value;
      return QuotationItem(
        serialNumber: idx + 1,
        productId: it.productId,
        name: it.name,
        sku: it.sku,
        category: it.category,
        size: it.size,
        specification: it.spec,
        quantity: it.quantity > 0 ? it.quantity : 1.0,
        unit: it.unit.isNotEmpty ? it.unit : 'Pcs',
        price: 0.0,
        gstRate: 18.0,
        imageUrl: it.imageUrl,
      );
    }).toList();

    if (mappedItems.isNotEmpty) {
      qp.replaceItemsIfSingleBlank(mappedItems);
    }
    if (inq.items.any((it) => (it.imageUrl ?? '').isNotEmpty)) {
      qp.setPresentationMode('PHOTO');
    }

    await _changeStatus(inq, 'QUOTED');
    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CreateQuotationScreen()),
      );
    }
  }

  Color _statusBg(String st) {
    switch (st) {
      case 'NEW':
        return const Color(0xFFEFF6FF);
      case 'CONTACTED':
        return const Color(0xFFFEF3C7);
      case 'QUOTED':
        return const Color(0xFFDCFCE7);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  Color _statusFg(String st) {
    switch (st) {
      case 'NEW':
        return const Color(0xFF1D4ED8);
      case 'CONTACTED':
        return const Color(0xFFB45309);
      case 'QUOTED':
        return const Color(0xFF15803D);
      default:
        return const Color(0xFF475569);
    }
  }

  @override
  Widget build(BuildContext context) {
    final backendUrl = context.watch<SettingsProvider>().backendUrl;
    final q = _searchCtrl.text.trim().toLowerCase();

    int pendingCount = 0, newCount = 0, contactedCount = 0, quotedCount = 0, closedCount = 0;
    for (final inq in _inquiries) {
      switch (inq.status) {
        case 'NEW':
          newCount++;
          pendingCount++;
          break;
        case 'CONTACTED':
          contactedCount++;
          pendingCount++;
          break;
        case 'QUOTED':
          quotedCount++;
          break;
        case 'CLOSED':
          closedCount++;
          break;
      }
    }

    final filtered = _inquiries.where((inq) {
      if (_statusFilter == 'PENDING') {
        if (inq.status != 'NEW' && inq.status != 'CONTACTED') return false;
      } else if (_statusFilter != 'ALL' && inq.status != _statusFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final itemText = inq.items.map((it) => '${it.name} ${it.spec ?? ''}').join(' ').toLowerCase();
      final hay = '${inq.refId} ${inq.customerName} ${inq.customerPhone} ${inq.customerCity ?? ''} $itemText'.toLowerCase();
      return hay.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('CUSTOMER REQUESTS'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadInquiries),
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
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search customer name, phone, city or item...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ('PENDING', 'Pending ($pendingCount)'),
                      ('NEW', 'New ($newCount)'),
                      ('CONTACTED', 'Contacted ($contactedCount)'),
                      ('QUOTED', 'Quoted ($quotedCount)'),
                      ('CLOSED', 'Closed ($closedCount)'),
                      ('ALL', 'All (${_inquiries.length})'),
                    ].map((pair) {
                      final active = _statusFilter == pair.$1;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(pair.$2),
                          selected: active,
                          selectedColor: const Color(0xFF0F172A),
                          labelStyle: TextStyle(
                            color: active ? AppColors.primary400 : AppColors.slate700,
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                          ),
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => _statusFilter = pair.$1),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary500))
                : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.inbox_outlined, size: 52, color: AppColors.slate400),
                              const SizedBox(height: 10),
                              const Text('Koi Customer Request Nahi Hai', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              Text(
                                _statusFilter == 'PENDING' && quotedCount > 0
                                    ? 'Sabhi active requests clear hain! Quoted history dekhne ke liye Quoted tab select karein.'
                                    : 'Customer jab public showroom se items submit karenge to yahan dikhenge.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppColors.slate500, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadInquiries,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final inq = filtered[idx];
                            final phoneDigits = inq.customerPhone.replaceAll(RegExp(r'[^\d]'), '');
                            return Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(5)),
                                                child: Text('#${inq.refId}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(inq.customerName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: _statusBg(inq.status), borderRadius: BorderRadius.circular(12)),
                                          child: Text(inq.status, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _statusFg(inq.status))),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 4,
                                      children: [
                                        if (inq.customerPhone.isNotEmpty)
                                          InkWell(
                                            onTap: () => launchUrl(Uri.parse('tel:${inq.customerPhone}')),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.phone, size: 13, color: Color(0xFF0284C7)),
                                                const SizedBox(width: 4),
                                                Text(inq.customerPhone, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                                              ],
                                            ),
                                          ),
                                        if ((inq.customerCity ?? '').isNotEmpty)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.location_on_outlined, size: 13, color: AppColors.slate500),
                                              const SizedBox(width: 3),
                                              Text(inq.customerCity!, style: const TextStyle(fontSize: 12, color: AppColors.slate600)),
                                            ],
                                          ),
                                      ],
                                    ),
                                    Text(_dateFormat.format(inq.createdAt.toLocal()), style: const TextStyle(fontSize: 10.5, color: AppColors.slate400)),
                                    if ((inq.remarks ?? '').isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFFDE68A))),
                                        child: Text('Note: ${inq.remarks}', style: const TextStyle(fontSize: 12, color: Color(0xFF92400E))),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Text('Requested Items (${inq.items.length}):', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate700)),
                                    const SizedBox(height: 4),
                                    ...inq.items.take(5).map((it) {
                                      final img = ApiConstants.resolveImageUrl(it.imageUrl, backendUrl);
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 3),
                                        child: Row(
                                          children: [
                                            if (img.isNotEmpty) ...[
                                              ClipRRect(
                                                borderRadius: BorderRadius.circular(4),
                                                child: CachedNetworkImage(imageUrl: img, width: 28, height: 28, fit: BoxFit.contain, errorWidget: (_, __, ___) => const SizedBox(width: 28)),
                                              ),
                                              const SizedBox(width: 8),
                                            ],
                                            Expanded(
                                              child: Text(
                                                '${it.name}${(it.size ?? '').isNotEmpty ? ' (${it.size})' : ''}',
                                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text('${it.quantity % 1 == 0 ? it.quantity.toInt() : it.quantity} ${it.unit}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.slate600)),
                                          ],
                                        ),
                                      );
                                    }),
                                    if (inq.items.length > 5)
                                      Text('+${inq.items.length - 5} more items', style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
                                    const Divider(height: 16),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF0F172A),
                                              foregroundColor: AppColors.primary400,
                                              padding: const EdgeInsets.symmetric(vertical: 8),
                                            ),
                                            onPressed: () => _convertToQuotation(inq),
                                            icon: const Icon(Icons.note_add_outlined, size: 16),
                                            label: const Text('Create Quote', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                          ),
                                        ),
                                        if (phoneDigits.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          IconButton(
                                            icon: const Icon(Icons.chat, color: Color(0xFF16A34A)),
                                            tooltip: 'WhatsApp',
                                            onPressed: () {
                                              final targetPhone = phoneDigits.length == 10 ? '91$phoneDigits' : phoneDigits;
                                              final msg = Uri.encodeComponent('Namaste ${inq.customerName} ji, Hotel World Indore se aapki requirement #${inq.refId} ke baare me baat kar rahe hain.');
                                              launchUrl(Uri.parse('https://wa.me/$targetPhone?text=$msg'), mode: LaunchMode.externalApplication);
                                            },
                                          ),
                                        ],
                                        PopupMenuButton<String>(
                                          icon: const Icon(Icons.more_vert),
                                          onSelected: (val) {
                                            if (val == 'DELETE') {
                                              _deleteInquiry(inq);
                                            } else {
                                              _changeStatus(inq, val);
                                            }
                                          },
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(value: 'NEW', child: Text('Mark NEW')),
                                            PopupMenuItem(value: 'CONTACTED', child: Text('Mark CONTACTED')),
                                            PopupMenuItem(value: 'QUOTED', child: Text('Mark QUOTED')),
                                            PopupMenuItem(value: 'CLOSED', child: Text('Mark CLOSED')),
                                            PopupMenuDivider(),
                                            PopupMenuItem(value: 'DELETE', child: Text('Delete Request', style: TextStyle(color: AppColors.error))),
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
        ],
      ),
    );
  }
}

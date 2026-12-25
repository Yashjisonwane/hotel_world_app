import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../constants/app_colors.dart';
import '../../models/quotation.dart';
import '../../services/pricing_engine.dart';
import '../../services/pdf_invoice_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/quotation_provider.dart';
import '../../providers/settings_provider.dart';
import 'create_quotation_screen.dart';
import 'quotation_preview_screen.dart';
import 'widgets/generate_pi_dialog.dart';

class QuotationListScreen extends StatefulWidget {
  const QuotationListScreen({super.key});

  @override
  State<QuotationListScreen> createState() => _QuotationListScreenState();
}

class _QuotationListScreenState extends State<QuotationListScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  Timer? _autoSyncTimer;
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');
  String _selectedDocTab = 'ALL'; // 'ALL', 'QUOTATIONS', 'PI', 'PENDING', 'TRASH'
  String _datePreset = 'ALL'; // 'ALL', 'TODAY', 'YESTERDAY', 'LAST_7_DAYS', 'THIS_MONTH', 'CUSTOM'
  DateTimeRange? _customDateRange;
  bool _sortNewestFirst = true;
  String _selectedStaff = 'ALL';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final qp = context.read<QuotationProvider>();
        qp.fetchQuotations(refresh: true);
        qp.fetchDeletedQuotations();
      }
    });

    // Auto-sync every 3.5 seconds so quotations created on Mobile Web or Desktop show up immediately
    _autoSyncTimer = Timer.periodic(const Duration(milliseconds: 3500), (timer) {
      if (mounted && _searchCtrl.text.trim().isEmpty && _selectedDocTab != 'TRASH') {
        context.read<QuotationProvider>().fetchQuotations(refresh: true);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    _autoSyncTimer?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      context.read<QuotationProvider>().search(query);
    });
  }

  bool _isPiDoc(Quotation q) {
    final num = q.quotationNumber.replaceFirst(RegExp(r'^#'), '').trim().toUpperCase();
    if (num.startsWith('HW/')) return false;
    final qType = q.quotationType.trim().toUpperCase();
    final title = q.documentTitle.trim().toUpperCase();
    return num.startsWith('PI/') || num.startsWith('PI-') || qType == 'PROFORMA_INVOICE' || title.contains('PROFORMA');
  }

  bool _isPendingDoc(Quotation q) {
    if (_isPiDoc(q)) return false;
    final num = q.quotationNumber.replaceFirst(RegExp(r'^#'), '').trim().toUpperCase();
    final qType = q.quotationType.trim().toUpperCase();
    return qType == 'BALANCE_QUOTATION' || num.endsWith('-BAL') || num.contains('-BAL-');
  }

  bool _isOfficialQuoteDoc(Quotation q) {
    return !_isPiDoc(q) && !_isPendingDoc(q);
  }

  int _getTrashDaysLeft(Quotation q) {
    final ref = q.updatedAt ?? q.createdAt ?? DateTime.now();
    final elapsedMs = DateTime.now().difference(ref).inMilliseconds.clamp(0, 15 * 24 * 60 * 60 * 1000);
    final remDays = ((15 * 24 * 60 * 60 * 1000 - elapsedMs) / (24 * 60 * 60 * 1000)).ceil();
    return remDays.clamp(1, 15);
  }

  String _getStaffName(Quotation q) {
    if ((q.preparedBy ?? '').trim().isNotEmpty) return q.preparedBy!.trim();
    if ((q.rateGivenBy ?? '').trim().isNotEmpty) return q.rateGivenBy!.trim();
    if ((q.createdByEmail ?? '').trim().isNotEmpty) return q.createdByEmail!.split('@').first;
    return '';
  }

  bool _matchesDateFilter(Quotation q) {
    if (_datePreset == 'ALL') return true;
    final d = q.date.toLocal();
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final qDay = DateTime(d.year, d.month, d.day);
    switch (_datePreset) {
      case 'TODAY':
        return qDay == todayStart;
      case 'YESTERDAY':
        final yest = todayStart.subtract(const Duration(days: 1));
        return qDay == yest;
      case 'LAST_7_DAYS':
        final weekAgo = todayStart.subtract(const Duration(days: 6));
        return !qDay.isBefore(weekAgo) && !qDay.isAfter(todayStart);
      case 'THIS_MONTH':
        return d.year == now.year && d.month == now.month;
      case 'CUSTOM':
        if (_customDateRange == null) return true;
        final start = DateTime(_customDateRange!.start.year, _customDateRange!.start.month, _customDateRange!.start.day);
        final end = DateTime(_customDateRange!.end.year, _customDateRange!.end.month, _customDateRange!.end.day);
        return !qDay.isBefore(start) && !qDay.isAfter(end);
      default:
        return true;
    }
  }

  String _getDisplayBadge(Quotation q) {
    if (_isPiDoc(q)) {
      return 'PI';
    }
    if (_isPendingDoc(q)) {
      return 'PENDING';
    }
    if (q.status.toUpperCase() == 'PARTIAL_PI') {
      return 'PARTIAL PI';
    }
    return q.status.toUpperCase();
  }

  Color _getStatusColor(Quotation q) {
    if (_isPiDoc(q)) {
      return const Color(0xFF6D28D9);
    }
    if (_isPendingDoc(q)) {
      return const Color(0xFFB45309);
    }
    if (q.status.toUpperCase() == 'PARTIAL_PI') {
      return const Color(0xFF047857);
    }
    switch (q.status.toUpperCase()) {
      case 'ACCEPTED':
        return AppColors.statusAcceptedText;
      case 'REJECTED':
        return AppColors.statusRejectedText;
      case 'ISSUED':
        return AppColors.statusSentText;
      case 'DRAFT':
        return AppColors.statusDraftText;
      default:
        return AppColors.primary700;
    }
  }

  Color _getStatusBg(Quotation q) {
    if (_isPiDoc(q)) {
      return const Color(0xFFEDE9FE);
    }
    if (_isPendingDoc(q)) {
      return const Color(0xFFFEF3C7);
    }
    if (q.status.toUpperCase() == 'PARTIAL_PI') {
      return const Color(0xFFECFDF5);
    }
    switch (q.status.toUpperCase()) {
      case 'ACCEPTED':
        return AppColors.statusAcceptedBg;
      case 'REJECTED':
        return AppColors.statusRejectedBg;
      case 'ISSUED':
        return AppColors.statusSentBg;
      case 'DRAFT':
        return AppColors.statusDraftBg;
      default:
        return AppColors.primary100;
    }
  }

  Widget _buildDocTabButton({
    required String tabId,
    required String title,
    required int count,
    required Color activeBorder,
    required Color activeBg,
    required Color activeText,
    required Color badgeBg,
    required Color badgeText,
  }) {
    final isSelected = _selectedDocTab == tabId;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedDocTab = tabId;
          });
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? activeBg : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? activeBorder : const Color(0xFFCBD5E1),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: activeBorder.withOpacity(0.18),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    )
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? activeText : const Color(0xFF334155),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected ? badgeBg : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? badgeText : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final qp = context.watch<QuotationProvider>();
    final auth = context.watch<AuthProvider>();
    final settingsProv = context.watch<SettingsProvider>();
    final canViewAll = auth.isAdmin || auth.canViewPreviousQuotations;

    // Compute document counts
    final allCount = qp.quotations.length;
    final quotesCount = qp.quotations.where(_isOfficialQuoteDoc).length;
    final piCount = qp.quotations.where(_isPiDoc).length;
    final pendingCount = qp.quotations.where(_isPendingDoc).length;
    final trashCount = qp.deletedQuotations.length;

    final sourceList = _selectedDocTab == 'TRASH' ? qp.deletedQuotations : qp.quotations;
    final staffOptions = sourceList.map(_getStaffName).where((s) => s.isNotEmpty).toSet().toList()..sort();

    // Filter quotations by document tab, staff, date, and search (in Trash mode)
    final qText = _searchCtrl.text.trim().toLowerCase();
    final displayedQuotations = sourceList.where((q) {
      if (_selectedDocTab == 'QUOTATIONS' && !_isOfficialQuoteDoc(q)) return false;
      if (_selectedDocTab == 'PI' && !_isPiDoc(q)) return false;
      if (_selectedDocTab == 'PENDING' && !_isPendingDoc(q)) return false;
      if (_selectedDocTab == 'TRASH' && qText.isNotEmpty) {
        final hay = '${q.quotationNumber} ${q.customerName} ${q.customerPhone ?? ''}'.toLowerCase();
        if (!hay.contains(qText)) return false;
      }
      if (canViewAll && _selectedStaff != 'ALL') {
        if (_getStaffName(q).toLowerCase() != _selectedStaff.toLowerCase()) return false;
      }
      if (!_matchesDateFilter(q)) return false;
      return true;
    }).toList();

    displayedQuotations.sort((a, b) => _sortNewestFirst ? b.date.compareTo(a.date) : a.date.compareTo(b.date));

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false, // NO HAMBURGER SIDEBAR
        title: const Text('QUOTATIONS'),
        actions: [
          IconButton(
            icon: Icon(_sortNewestFirst ? Icons.arrow_downward : Icons.arrow_upward),
            tooltip: _sortNewestFirst ? 'Newest First (Tap for Oldest)' : 'Oldest First (Tap for Newest)',
            onPressed: () => setState(() => _sortNewestFirst = !_sortNewestFirst),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              qp.fetchQuotations(refresh: true);
              qp.fetchDeletedQuotations();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Search & Filter Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: AppColors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search by Quote #, Customer Name, Phone...',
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
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 10),

                // 4 Document Type Tabs (Matches Web Exactly: All Documents, Quotations, PI, Pending)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildDocTabButton(
                        tabId: 'ALL',
                        title: 'All Documents',
                        count: allCount,
                        activeBorder: const Color(0xFF0F172A),
                        activeBg: const Color(0xFF0F172A),
                        activeText: Colors.white,
                        badgeBg: Colors.white.withOpacity(0.2),
                        badgeText: Colors.white,
                      ),
                      _buildDocTabButton(
                        tabId: 'QUOTATIONS',
                        title: 'Quotations',
                        count: quotesCount,
                        activeBorder: const Color(0xFF2563EB),
                        activeBg: const Color(0xFFEFF6FF),
                        activeText: const Color(0xFF1D4ED8),
                        badgeBg: const Color(0xFF2563EB),
                        badgeText: Colors.white,
                      ),
                      _buildDocTabButton(
                        tabId: 'PI',
                        title: 'Proforma Invoice (PI)',
                        count: piCount,
                        activeBorder: const Color(0xFF7C3AED),
                        activeBg: const Color(0xFFF5F3FF),
                        activeText: const Color(0xFF6D28D9),
                        badgeBg: const Color(0xFF7C3AED),
                        badgeText: Colors.white,
                      ),
                      _buildDocTabButton(
                        tabId: 'PENDING',
                        title: 'Pending Quotations',
                        count: pendingCount,
                        activeBorder: const Color(0xFFD97706),
                        activeBg: const Color(0xFFFFFBEB),
                        activeText: const Color(0xFFB45309),
                        badgeBg: const Color(0xFFD97706),
                        badgeText: Colors.white,
                      ),
                      _buildDocTabButton(
                        tabId: 'TRASH',
                        title: 'Trash / Deleted',
                        count: trashCount,
                        activeBorder: const Color(0xFFDC2626),
                        activeBg: const Color(0xFFFEF2F2),
                        activeText: const Color(0xFFB91C1C),
                        badgeBg: const Color(0xFFDC2626),
                        badgeText: Colors.white,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Date Presets + Staff Filter row
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      if (canViewAll && staffOptions.isNotEmpty) ...[
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: _selectedStaff != 'ALL' ? const Color(0xFFEFF6FF) : Colors.white,
                            border: Border.all(color: _selectedStaff != 'ALL' ? const Color(0xFF2563EB) : const Color(0xFFCBD5E1)),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedStaff == 'ALL' || staffOptions.contains(_selectedStaff) ? _selectedStaff : 'ALL',
                              isDense: true,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                              items: [
                                const DropdownMenuItem(value: 'ALL', child: Text('All Staff')),
                                ...staffOptions.map((s) => DropdownMenuItem(value: s, child: Text(s))),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _selectedStaff = v);
                              },
                            ),
                          ),
                        ),
                      ],
                      ...[
                        ('ALL', 'All Dates'),
                        ('TODAY', 'Today'),
                        ('YESTERDAY', 'Yesterday'),
                        ('LAST_7_DAYS', 'Last 7 Days'),
                        ('THIS_MONTH', 'This Month'),
                        ('CUSTOM', 'Custom Date'),
                      ].map((pair) {
                        final isSel = _datePreset == pair.$1;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            label: Text(pair.$2),
                            backgroundColor: isSel ? const Color(0xFFFEF3C7) : Colors.white,
                            side: BorderSide(color: isSel ? const Color(0xFFD97706) : const Color(0xFFE2E8F0)),
                            labelStyle: TextStyle(
                              fontSize: 10.5,
                              fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                              color: isSel ? const Color(0xFF92400E) : const Color(0xFF475569),
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              if (pair.$1 == 'CUSTOM') {
                                final picked = await showDateRangePicker(
                                  context: context,
                                  firstDate: DateTime(2023),
                                  lastDate: DateTime(2030),
                                  initialDateRange: _customDateRange,
                                );
                                if (picked != null) {
                                  setState(() {
                                    _customDateRange = picked;
                                    _datePreset = 'CUSTOM';
                                  });
                                }
                              } else {
                                setState(() {
                                  _datePreset = pair.$1;
                                  _customDateRange = null;
                                });
                              }
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                // Status chips
                if (_selectedDocTab != 'TRASH')
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['ALL', 'ACTIVE', 'ISSUED', 'ACCEPTED', 'REJECTED'].map((st) {
                      final isSelected = qp.selectedStatus == st;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(st),
                          selected: isSelected,
                          selectedColor: AppColors.primary500,
                          labelStyle: TextStyle(
                            color: isSelected ? AppColors.slate950 : AppColors.slate700,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            fontSize: 10.5,
                          ),
                          visualDensity: VisualDensity.compact,
                          onSelected: (val) {
                            if (val) qp.setStatusFilter(st);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_selectedDocTab == 'TRASH')
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFFFEF2F2),
              child: const Text(
                '🗑️ Deleted quotations 15 din tak safe rehti hain — uske baad apne aap delete ho jayengi.',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF991B1B)),
              ),
            ),

          // Quotation List
          Expanded(
            child: qp.isLoading && displayedQuotations.isEmpty
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary500))
                : displayedQuotations.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _selectedDocTab == 'TRASH' ? Icons.delete_outline : Icons.description_outlined,
                                size: 54,
                                color: AppColors.slate400,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _selectedDocTab == 'TRASH'
                                    ? 'Trash Khali Hai (No Deleted Quotations)'
                                    : _selectedDocTab == 'PI'
                                        ? 'No Proforma Invoices Found'
                                        : _selectedDocTab == 'PENDING'
                                            ? 'No Pending Quotations Found'
                                            : _selectedDocTab == 'QUOTATIONS'
                                                ? 'No Official Quotations Found'
                                                : 'No quotations found',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _selectedDocTab == 'TRASH'
                                    ? 'Koi quotation delete karne par yahan 15 din tak dikhegi aur aap Restore kar sakenge.'
                                    : _selectedDocTab == 'PI'
                                        ? 'Abhi koi Proforma Invoice (PI) nahi bana hai.\nKisi bhi quotation par jakar "PI" button dabakar PI bana sakte hain.'
                                        : _selectedDocTab == 'PENDING'
                                            ? 'Abhi koi Pending / Balance Quotation nahi hai.'
                                            : _selectedDocTab == 'QUOTATIONS'
                                                ? 'Koi official quotation nahi mila.'
                                                : 'No quotations match your current search criteria.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                              ),
                              const SizedBox(height: 12),
                              if (_selectedDocTab != 'ALL')
                                OutlinedButton(
                                  onPressed: () {
                                    setState(() => _selectedDocTab = 'ALL');
                                  },
                                  child: const Text('Show All Documents'),
                                )
                              else
                                TextButton.icon(
                                  icon: const Icon(Icons.add),
                                  label: const Text('Create New Quotation'),
                                  onPressed: () {
                                    qp.initNewQuotation();
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const CreateQuotationScreen()),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => qp.fetchQuotations(refresh: true),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: displayedQuotations.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final q = displayedQuotations[idx];
                            return Card(
                              margin: EdgeInsets.zero,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => QuotationPreviewScreen(quotation: q)),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            q.quotationNumber,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (_selectedDocTab == 'TRASH') ...[
                                                Container(
                                                  margin: const EdgeInsets.only(right: 6),
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFFEF2F2),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: const Color(0xFFFECACA)),
                                                  ),
                                                  child: Text(
                                                    '${_getTrashDaysLeft(q)}d left',
                                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB91C1C)),
                                                  ),
                                                ),
                                              ],
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: _getStatusBg(q),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  _getDisplayBadge(q),
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: _getStatusColor(q),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        q.customerName,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.slate800),
                                      ),
                                      if (q.customerPhone != null && q.customerPhone!.isNotEmpty)
                                        Text('Phone: ${q.customerPhone}', style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
                                      const Divider(height: 16),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            '${_dateFormat.format(q.date)} • ${q.items.length} items',
                                            style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                                          ),
                                          Text(
                                            PricingEngine.formatCurrency(q.finalAmount),
                                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary800),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      if (_selectedDocTab == 'TRASH')
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: const Color(0xFF15803D),
                                                  backgroundColor: const Color(0xFFF0FDF4),
                                                  side: const BorderSide(color: Color(0xFF86EFAC)),
                                                ),
                                                icon: const Icon(Icons.restore, size: 16),
                                                label: const Text('Restore', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                                onPressed: () async {
                                                  final ok = await qp.restoreQuotation(q.id);
                                                  if (context.mounted && ok) {
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(content: Text('${q.quotationNumber} restored!'), backgroundColor: AppColors.success),
                                                    );
                                                  }
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: AppColors.error,
                                                  backgroundColor: const Color(0xFFFEF2F2),
                                                  side: const BorderSide(color: Color(0xFFFECACA)),
                                                ),
                                                icon: const Icon(Icons.delete_forever, size: 16),
                                                label: const Text('Delete Forever', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                                onPressed: () {
                                                  showDialog(
                                                    context: context,
                                                    builder: (dCtx) => AlertDialog(
                                                      title: const Text('Delete Permanently?'),
                                                      content: Text('${q.quotationNumber} hamesha ke liye delete ho jayegi!'),
                                                      actions: [
                                                        TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Cancel')),
                                                        ElevatedButton(
                                                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
                                                          onPressed: () {
                                                            qp.permanentDeleteQuotation(q.id);
                                                            Navigator.pop(dCtx);
                                                          },
                                                          child: const Text('Delete Forever'),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ],
                                        )
                                      else
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: const Color(0xFFDC2626), // High-visibility PDF Red
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                  elevation: 1.5,
                                                ),
                                                icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
                                                label: const Text(
                                                  'VIEW PDF',
                                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.5),
                                                ),
                                                onPressed: () {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(builder: (_) => QuotationPreviewScreen(quotation: q)),
                                                  );
                                                },
                                              ),
                                              const SizedBox(width: 6),
                                              OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: const Color(0xFF4338CA),
                                                  backgroundColor: const Color(0xFFEEF2FF),
                                                  side: const BorderSide(color: Color(0xFFC7D2FE), width: 1.2),
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                ),
                                                icon: const Icon(Icons.receipt_long, size: 15, color: Color(0xFF4338CA)),
                                                label: const Text(
                                                  'PI',
                                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: Color(0xFF4338CA)),
                                                ),
                                                onPressed: () {
                                                  showDialog(
                                                    context: context,
                                                    builder: (_) => GeneratePiDialog(quotation: q),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                icon: const Icon(Icons.share, size: 19, color: AppColors.slate600),
                                                tooltip: 'Share on WhatsApp',
                                                onPressed: () {
                                                  PdfInvoiceService.shareQuotationPdf(
                                                    quotation: q,
                                                    settings: settingsProv.settings,
                                                  );
                                                },
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons.copy_all_outlined, size: 19, color: AppColors.primary700),
                                                tooltip: 'Duplicate Quotation',
                                                onPressed: () {
                                                  final prefix = settingsProv.settings.quotePrefix.isNotEmpty
                                                      ? settingsProv.settings.quotePrefix
                                                      : 'HW/26-27/';
                                                  qp.duplicateQuotation(q.id, prefix: prefix);
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text('Duplicated as new draft from ${q.quotationNumber}'),
                                                      backgroundColor: AppColors.primary800,
                                                    ),
                                                  );
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(builder: (_) => const CreateQuotationScreen()),
                                                  );
                                                },
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons.edit_outlined, size: 19, color: AppColors.slate600),
                                                tooltip: 'Edit',
                                                onPressed: () {
                                                  qp.loadQuotationForEdit(q);
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(builder: (_) => const CreateQuotationScreen()),
                                                  );
                                                },
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons.delete_outline, size: 19, color: AppColors.error),
                                                tooltip: 'Delete',
                                                onPressed: () {
                                                  showDialog(
                                                    context: context,
                                                    builder: (dCtx) => AlertDialog(
                                                      title: const Text('Delete Quotation?'),
                                                      content: Text('Are you sure you want to delete ${q.quotationNumber}?'),
                                                      actions: [
                                                        TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Cancel')),
                                                        ElevatedButton(
                                                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
                                                          onPressed: () {
                                                            qp.deleteQuotation(q.id);
                                                            Navigator.pop(dCtx);
                                                          },
                                                          child: const Text('Delete'),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary500,
        foregroundColor: AppColors.slate950,
        icon: const Icon(Icons.add),
        label: const Text('New Quote', style: TextStyle(fontWeight: FontWeight.bold)),
        onPressed: () {
          qp.initNewQuotation();
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateQuotationScreen()),
          );
        },
      ),
    );
  }
}

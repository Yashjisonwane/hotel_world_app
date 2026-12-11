import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../constants/app_colors.dart';
import '../../../models/quotation.dart';
import '../../../providers/quotation_provider.dart';
import '../../../services/api_service.dart';
import '../../../services/pricing_engine.dart';
import '../quotation_preview_screen.dart';

class GeneratePiDialog extends StatefulWidget {
  final Quotation quotation;

  const GeneratePiDialog({super.key, required this.quotation});

  @override
  State<GeneratePiDialog> createState() => _GeneratePiDialogState();
}

class _GeneratePiDialogState extends State<GeneratePiDialog> {
  String _documentTitle = 'PROFORMA INVOICE';
  late TextEditingController _piNumberCtrl;
  late TextEditingController _balNumberCtrl;
  bool _createBalanceQuotation = true;
  bool _isSubmitting = false;

  final Map<int, bool> _selected = {};
  final Map<int, TextEditingController> _qtyControllers = {};

  @override
  void initState() {
    super.initState();
    final srcNo = widget.quotation.quotationNumber;
    String suggestedPi = srcNo.startsWith('HW/') ? srcNo.replaceFirst('HW/', 'PI/') : 'PI-$srcNo';

    _piNumberCtrl = TextEditingController(text: suggestedPi);
    _balNumberCtrl = TextEditingController(text: '$srcNo-BAL');

    for (int i = 0; i < widget.quotation.items.length; i++) {
      final it = widget.quotation.items[i];
      _selected[i] = true;
      _qtyControllers[i] = TextEditingController(
        text: it.quantity % 1 == 0 ? it.quantity.toInt().toString() : it.quantity.toString(),
      );
    }
  }

  @override
  void dispose() {
    _piNumberCtrl.dispose();
    _balNumberCtrl.dispose();
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _calculatePiTotal() {
    double total = 0.0;
    final qGstMode = widget.quotation.gstMode;
    for (int i = 0; i < widget.quotation.items.length; i++) {
      if (_selected[i] == true) {
        final it = widget.quotation.items[i];
        final qty = double.tryParse(_qtyControllers[i]?.text ?? '') ?? it.quantity;
        final net = qty * it.price;
        final addGst = qGstMode != 'WITHOUT_GST' &&
            qGstMode != 'DISPLAY_ONLY' &&
            !it.isGstInclusive &&
            it.isGstAdded &&
            it.gstRate > 0;
        final gst = addGst ? (net * it.gstRate) / 100 : 0.0;
        total += (net + gst);
      }
    }
    return total.roundToDouble();
  }

  int _selectedCount() {
    return _selected.values.where((v) => v).length;
  }

  Future<void> _submit() async {
    final selectedItemsPayload = <Map<String, dynamic>>[];
    for (int i = 0; i < widget.quotation.items.length; i++) {
      if (_selected[i] == true) {
        final it = widget.quotation.items[i];
        final qty = double.tryParse(_qtyControllers[i]?.text ?? '') ?? it.quantity;
        if (qty > 0) {
          selectedItemsPayload.add({
            'id': it.id,
            'serialNumber': it.serialNumber,
            'name': it.name,
            'dispatchQuantity': qty,
          });
        }
      }
    }

    if (selectedItemsPayload.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least 1 item for Proforma Invoice'), backgroundColor: AppColors.error),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final res = await ApiService().generateProformaInvoice(
        quotationId: widget.quotation.id.isNotEmpty ? widget.quotation.id : widget.quotation.quotationNumber,
        body: {
          'documentTitle': _documentTitle,
          'piNumber': _piNumberCtrl.text.trim(),
          'createBalanceQuotation': _createBalanceQuotation,
          'balanceQuotationNumber': _balNumberCtrl.text.trim(),
          'selectedItems': selectedItemsPayload,
        },
      );

      if (!mounted) return;

      // Refresh list
      await context.read<QuotationProvider>().fetchQuotations(refresh: true);

      if (!mounted) return;
      final navigator = Navigator.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ $_documentTitle created successfully!'),
          backgroundColor: AppColors.success,
        ),
      );

      navigator.pop(); // Close dialog safely before pushing preview

      if (res['proformaInvoice'] != null) {
        final newPi = Quotation.fromJson(res['proformaInvoice']);
        navigator.push(
          MaterialPageRoute(builder: (_) => QuotationPreviewScreen(quotation: newPi)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final piTotal = _calculatePiTotal();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 550, maxHeight: 680),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: const BoxDecoration(
                color: AppColors.slate900,
                borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long, color: AppColors.primary400, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Generate Proforma Invoice (PI)',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        Text(
                          'From: #${widget.quotation.quotationNumber} • ${widget.quotation.customerName}',
                          style: const TextStyle(color: AppColors.slate400, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.slate400, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Options Bar
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: DropdownButtonFormField<String>(
                      value: _documentTitle,
                      decoration: const InputDecoration(
                        labelText: 'DOC TYPE',
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      style: const TextStyle(fontSize: 12, color: AppColors.slate900, fontWeight: FontWeight.bold),
                      items: const [
                        DropdownMenuItem(value: 'PROFORMA INVOICE', child: Text('Proforma Invoice (PI)')),
                        DropdownMenuItem(value: 'DELIVERY CHALLAN', child: Text('Delivery Challan')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _documentTitle = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 5,
                    child: TextFormField(
                      controller: _piNumberCtrl,
                      decoration: const InputDecoration(
                        labelText: 'PI NUMBER',
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),

            // Select All Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Selected Items: ${_selectedCount()} / ${widget.quotation.items.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.slate700),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    icon: Icon(
                      _selected.values.every((v) => v) ? Icons.check_box : Icons.check_box_outline_blank,
                      size: 16,
                      color: AppColors.primary600,
                    ),
                    label: Text(_selected.values.every((v) => v) ? 'Deselect All' : 'Select All', style: const TextStyle(fontSize: 11)),
                    onPressed: () {
                      final all = _selected.values.every((v) => v);
                      setState(() {
                        for (final k in _selected.keys) {
                          _selected[k] = !all;
                        }
                      });
                    },
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // Items List
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: widget.quotation.items.length,
                separatorBuilder: (_, __) => const Divider(height: 12),
                itemBuilder: (context, idx) {
                  final it = widget.quotation.items[idx];
                  final isChecked = _selected[idx] ?? true;

                  return Row(
                    children: [
                      Checkbox(
                        value: isChecked,
                        visualDensity: VisualDensity.compact,
                        activeColor: AppColors.primary600,
                        onChanged: (v) {
                          setState(() => _selected[idx] = v ?? false);
                        },
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '#${it.serialNumber}. ${it.name}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isChecked ? AppColors.slate900 : AppColors.slate400,
                              ),
                            ),
                            Text(
                              'Quoted: ${it.quantity} ${it.unit} • Rate: ₹${it.price.toInt()}',
                              style: const TextStyle(fontSize: 10.5, color: AppColors.slate500),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Dispatch Qty Box
                      SizedBox(
                        width: 65,
                        child: TextFormField(
                          controller: _qtyControllers[idx],
                          enabled: isChecked,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            // Auto-create Balance Checkbox
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              color: const Color(0xFFFFFBEB),
              child: Row(
                children: [
                  Checkbox(
                    value: _createBalanceQuotation,
                    activeColor: const Color(0xFFB45309),
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => setState(() => _createBalanceQuotation = v ?? true),
                  ),
                  const Expanded(
                    child: Text(
                      'Auto-create Balance Quote for remaining items',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF78350F)),
                    ),
                  ),
                ],
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: AppColors.slate50,
                border: Border(top: BorderSide(color: AppColors.slate200)),
                borderRadius: BorderRadius.only(bottomLeft: Radius.circular(16), bottomRight: Radius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$_documentTitle TOTAL:', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.slate500)),
                      Text(
                        PricingEngine.formatCurrency(piTotal),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary700),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary600,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _isSubmitting ? null : _submit,
                        icon: _isSubmitting
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check, size: 16),
                        label: Text(_isSubmitting ? 'Creating...' : 'Create PI', style: const TextStyle(fontWeight: FontWeight.bold)),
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
  }
}

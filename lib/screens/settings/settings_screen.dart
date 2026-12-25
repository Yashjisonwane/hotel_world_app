import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../constants/app_colors.dart';
import '../../constants/api_constants.dart';
import '../../models/company_settings.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/api_service.dart';

const List<Map<String, String>> _themePresets = [
  {'name': 'Classic Black', 'bg': '#000000', 'text': '#E5A93C'},
  {'name': 'Navy Slate', 'bg': '#0f172a', 'text': '#E5A93C'},
  {'name': 'Royal Blue', 'bg': '#1e3a8a', 'text': '#ffffff'},
  {'name': 'Dark Charcoal', 'bg': '#1e293b', 'text': '#E5A93C'},
  {'name': 'Wine Maroon', 'bg': '#4a0404', 'text': '#fbbf24'},
  {'name': 'Forest Green', 'bg': '#064e3b', 'text': '#fbbf24'},
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _companyCtrl = TextEditingController();
  final _taglineCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _panCtrl = TextEditingController();
  final _prefixCtrl = TextEditingController();
  final _validityCtrl = TextEditingController();
  final _backendUrlCtrl = TextEditingController();

  bool _initialized = false;
  final List<Map<String, TextEditingController>> _bankCtrls = [];
  List<StandardTerm> _terms = [];
  String _headerBg = '#000000';
  String _headerTextColor = '#E5A93C';
  final _newTermCtrl = TextEditingController();
  bool _newTermHasPrefix = true;
  String _newTermColor = '#ffffff';
  String _downloadingBackupFormat = '';

  void _initBankControllers(List<BankAccount> banks) {
    for (final map in _bankCtrls) {
      for (final c in map.values) {
        c.dispose();
      }
    }
    _bankCtrls.clear();
    final source = banks.isNotEmpty ? banks : BankAccount.defaultAccounts();
    for (final b in source) {
      _bankCtrls.add({
        'id': TextEditingController(text: b.id),
        'bankName': TextEditingController(text: b.bankName),
        'accountHolder': TextEditingController(text: b.accountHolder),
        'accountNumber': TextEditingController(text: b.accountNumber),
        'ifscCode': TextEditingController(text: b.ifscCode),
        'branch': TextEditingController(text: b.branch),
        'upiId': TextEditingController(text: b.upiId),
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final s = context.read<SettingsProvider>().settings;
      _companyCtrl.text = s.companyName;
      _taglineCtrl.text = s.tagline;
      _phoneCtrl.text = s.phone;
      _emailCtrl.text = s.email;
      _websiteCtrl.text = s.website;
      _addressCtrl.text = s.address;
      _gstinCtrl.text = s.gstin;
      _panCtrl.text = s.pan;
      _prefixCtrl.text = s.quotePrefix;
      _validityCtrl.text = s.defaultValidityDays.toString();
      _backendUrlCtrl.text = context.read<SettingsProvider>().backendUrl;
      _initBankControllers(s.bankAccounts);
      _terms = s.standardTerms
          .map((t) => StandardTerm(id: t.id, text: t.text, color: t.color, hasPrefix: t.hasPrefix))
          .toList();
      _headerBg = s.headerBg;
      _headerTextColor = s.headerTextColor;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    for (final map in _bankCtrls) {
      for (final c in map.values) {
        c.dispose();
      }
    }
    _companyCtrl.dispose();
    _taglineCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _websiteCtrl.dispose();
    _addressCtrl.dispose();
    _gstinCtrl.dispose();
    _panCtrl.dispose();
    _prefixCtrl.dispose();
    _validityCtrl.dispose();
    _backendUrlCtrl.dispose();
    _newTermCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    final settingsProv = context.read<SettingsProvider>();
    final newBackend = _backendUrlCtrl.text.trim();
    if (newBackend.isNotEmpty && newBackend != settingsProv.backendUrl) {
      await settingsProv.updateBackendUrl(newBackend);
    }

    final data = {
      'companyName': _companyCtrl.text.trim(),
      'tagline': _taglineCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'website': _websiteCtrl.text.trim(),
      'address': _addressCtrl.text.trim(),
      'gstin': _gstinCtrl.text.trim().toUpperCase(),
      'pan': _panCtrl.text.trim().toUpperCase(),
      'quotePrefix': _prefixCtrl.text.trim(),
      'defaultValidityDays': int.tryParse(_validityCtrl.text) ?? 15,
      'headerBg': _headerBg,
      'headerTextColor': _headerTextColor,
      'standardTerms': _terms.map((t) => t.toJson()).toList(),
      'bankAccounts': _bankCtrls.map((m) => {
        'id': m['id']!.text.trim(),
        'label': '${m['accountHolder']!.text.trim()} (${m['bankName']!.text.trim()})',
        'bankName': m['bankName']!.text.trim(),
        'accountHolder': m['accountHolder']!.text.trim(),
        'accountNumber': m['accountNumber']!.text.trim(),
        'ifscCode': m['ifscCode']!.text.trim().toUpperCase(),
        'branch': m['branch']!.text.trim(),
        'accountType': 'Current',
        'upiId': m['upiId']!.text.trim(),
      }).toList(),
    };

    final ok = await settingsProv.saveSettings(data);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Settings successfully saved!' : 'Failed to update settings.'),
          backgroundColor: ok ? AppColors.success : AppColors.error,
        ),
      );
    }
  }

  Future<void> _pickAndUploadLogo() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 90);
    if (picked == null || !mounted) return;
    final url = await context.read<SettingsProvider>().uploadLogo(File(picked.path));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(url != null ? 'Company logo uploaded!' : 'Logo upload failed'),
          backgroundColor: url != null ? AppColors.success : AppColors.error,
        ),
      );
    }
  }

  Future<void> _downloadCloudBackup(String format) async {
    if (_downloadingBackupFormat.isNotEmpty) return;
    setState(() => _downloadingBackupFormat = format);
    try {
      final bytes = await context.read<ApiService>().downloadDbBackup(format: format);
      final dir = await getTemporaryDirectory();
      final dateStamp = DateTime.now().toIso8601String().substring(0, 10);
      final file = File('${dir.path}/hotel_world_tidb_backup_$dateStamp.$format');
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup ready: hotel_world_tidb_backup_$dateStamp.$format'), backgroundColor: AppColors.success),
        );
        await Share.shareXFiles([XFile(file.path)], text: 'Hotel World TiDB Cloud Backup ($dateStamp.$format)');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup failed: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingBackupFormat = '');
    }
  }

  Color _parseHexColor(String hex) {
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) {
      return Color(int.parse('FF$clean', radix: 16));
    }
    return Colors.black;
  }

  @override
  Widget build(BuildContext context) {
    final settingsProv = context.watch<SettingsProvider>();
    final auth = context.watch<AuthProvider>();
    final logoUrl = ApiConstants.resolveImageUrl(settingsProv.settings.logoUrl, settingsProv.backendUrl);

    return Scaffold(
      appBar: AppBar(
        title: const Text('COMPANY SETTINGS'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check, color: AppColors.primary400, size: 28),
            onPressed: settingsProv.isLoading ? null : _saveSettings,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // BACKEND CONNECTION SETTINGS
            Card(
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.cloud_sync, color: AppColors.primary600, size: 20),
                        SizedBox(width: 8),
                        Text('Backend API Connection', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Hotel World syncs all quotes and catalog with the central enterprise cloud database.',
                      style: TextStyle(fontSize: 12, color: AppColors.slate500),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _backendUrlCtrl,
                      decoration: InputDecoration(
                        labelText: 'Server Base URL',
                        hintText: ApiConstants.defaultLiveUrl,
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.restore, size: 20),
                          tooltip: 'Reset to Cloud Server Default',
                          onPressed: () {
                            _backendUrlCtrl.text = ApiConstants.defaultLiveUrl;
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            _backendUrlCtrl.text = ApiConstants.defaultLiveUrl;
                          },
                          child: const Text('Live Cloud (Default)'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () {
                            _backendUrlCtrl.text = 'http://10.0.2.2:5000';
                          },
                          child: const Text('Local Host'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // COMPANY PROFILE
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.business, color: AppColors.primary600, size: 20),
                        SizedBox(width: 8),
                        Text('Company Profile', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const Divider(height: 20),
                    TextField(controller: _companyCtrl, decoration: const InputDecoration(labelText: 'Company Trade Name *')),
                    const SizedBox(height: 12),
                    TextField(controller: _taglineCtrl, decoration: const InputDecoration(labelText: 'Tagline / Subtitle')),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Numbers'))),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Email Address'))),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(controller: _addressCtrl, decoration: const InputDecoration(labelText: 'Full Address')),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: _gstinCtrl, decoration: const InputDecoration(labelText: 'GSTIN'))),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(controller: _panCtrl, decoration: const InputDecoration(labelText: 'PAN Number'))),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: _prefixCtrl, decoration: const InputDecoration(labelText: 'Quote Number Prefix'))),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(controller: _validityCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Validity (Days)'))),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: const [
                        Icon(Icons.account_balance, color: AppColors.primary600, size: 18),
                        SizedBox(width: 8),
                        Text('Official Bank Accounts (Quotation Toggle)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(_bankCtrls.length, (i) {
                      final m = _bankCtrls[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Bank #${i + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0369A1))),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: m['bankName'], decoration: const InputDecoration(labelText: 'Bank Name', isDense: true))),
                                const SizedBox(width: 8),
                                Expanded(child: TextField(controller: m['accountHolder'], decoration: const InputDecoration(labelText: 'A/C Holder', isDense: true))),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: m['accountNumber'], decoration: const InputDecoration(labelText: 'Account No.', isDense: true))),
                                const SizedBox(width: 8),
                                Expanded(child: TextField(controller: m['ifscCode'], decoration: const InputDecoration(labelText: 'IFSC Code', isDense: true))),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: m['branch'], decoration: const InputDecoration(labelText: 'Branch', isDense: true))),
                                const SizedBox(width: 8),
                                Expanded(child: TextField(controller: m['upiId'], decoration: const InputDecoration(labelText: 'UPI ID (Optional)', isDense: true))),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: settingsProv.isLoading ? null : _saveSettings,
                        child: settingsProv.isLoading
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Save All Settings'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // LOGO & LETTERHEAD THEME COLORS
            Card(
              margin: const EdgeInsets.only(top: 16),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.palette_outlined, color: AppColors.primary600, size: 20),
                        SizedBox(width: 8),
                        Text('Logo & Letterhead Theme', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const Divider(height: 20),
                    Row(
                      children: [
                        Container(
                          width: 72,
                          height: 54,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: _parseHexColor(_headerBg),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.slate300),
                          ),
                          child: logoUrl.isNotEmpty
                              ? CachedNetworkImage(imageUrl: logoUrl, fit: BoxFit.contain, errorWidget: (_, __, ___) => const Icon(Icons.image, color: Colors.white54))
                              : Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ElevatedButton.icon(
                                onPressed: settingsProv.isLoading ? null : _pickAndUploadLogo,
                                icon: const Icon(Icons.upload, size: 16),
                                label: const Text('Upload Logo', style: TextStyle(fontSize: 12)),
                              ),
                              OutlinedButton(
                                onPressed: () => settingsProv.saveSettings({'logoUrl': null}),
                                child: const Text('Reset Default', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('Letterhead Theme Color:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _themePresets.map((p) {
                        final isSel = _headerBg.toLowerCase() == p['bg']!.toLowerCase();
                        return ChoiceChip(
                          avatar: CircleAvatar(backgroundColor: _parseHexColor(p['bg']!), radius: 8),
                          label: Text(p['name']!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                          selected: isSel,
                          selectedColor: const Color(0xFFEFF6FF),
                          onSelected: (_) {
                            setState(() {
                              _headerBg = p['bg']!;
                              _headerTextColor = p['text']!;
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),

            // STANDARD TERMS & CONDITIONS EDITOR
            Card(
              margin: const EdgeInsets.only(top: 16),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.article_outlined, color: AppColors.primary600, size: 20),
                        SizedBox(width: 8),
                        Text('Default Footer Terms / Notes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const Divider(height: 20),
                    ...List.generate(_terms.length, (i) {
                      final t = _terms[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _terms[i] = StandardTerm(id: t.id, text: t.text, color: t.color, hasPrefix: !t.hasPrefix);
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                decoration: BoxDecoration(
                                  color: t.hasPrefix ? const Color(0xFF1D4ED8) : Colors.white12,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(t.hasPrefix ? 'NOTE:' : 'PLAIN', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                key: ValueKey('settings-term-${t.id}-$i'),
                                initialValue: t.text,
                                style: TextStyle(color: _parseHexColor(t.color), fontSize: 12, fontWeight: FontWeight.bold),
                                cursorColor: const Color(0xFFE5A93C),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                  filled: false,
                                  fillColor: Colors.transparent,
                                  contentPadding: EdgeInsets.symmetric(vertical: 2),
                                ),
                                onChanged: (val) {
                                  _terms[i] = StandardTerm(id: t.id, text: val, color: t.color, hasPrefix: t.hasPrefix);
                                },
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Color(0xFFF87171), size: 18),
                              onPressed: () => setState(() => _terms.removeAt(i)),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        InkWell(
                          onTap: () => setState(() => _newTermHasPrefix = !_newTermHasPrefix),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            decoration: BoxDecoration(
                              color: _newTermHasPrefix ? const Color(0xFFEFF6FF) : AppColors.slate100,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: _newTermHasPrefix ? const Color(0xFF3B82F6) : AppColors.slate300),
                            ),
                            child: Text(_newTermHasPrefix ? 'NOTE:' : 'Plain', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            const palette = ['#ffffff', '#ef4444', '#fbbf24', '#22c55e'];
                            final next = palette[(palette.indexOf(_newTermColor) + 1) % palette.length];
                            setState(() => _newTermColor = next);
                          },
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: _parseHexColor(_newTermColor),
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.slate400, width: 1.5),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _newTermCtrl,
                            decoration: const InputDecoration(hintText: 'Naya rule / note likhein...', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          icon: const Icon(Icons.add_circle, color: AppColors.primary600, size: 28),
                          onPressed: () {
                            final txt = _newTermCtrl.text.trim();
                            if (txt.isEmpty) return;
                            setState(() {
                              _terms.add(StandardTerm(
                                id: 't-${DateTime.now().millisecondsSinceEpoch}',
                                text: txt,
                                color: _newTermColor,
                                hasPrefix: _newTermHasPrefix,
                              ));
                              _newTermCtrl.clear();
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: settingsProv.isLoading ? null : _saveSettings,
                        child: const Text('Save Theme & Terms'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // SUPER ADMIN ONLY: TiDB CLOUD BACKUP DOWNLOAD
            if (auth.isSuperAdmin)
              Card(
                margin: const EdgeInsets.only(top: 16, bottom: 24),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.storage_rounded, color: Color(0xFF0284C7), size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'TiDB Cloud Database Backup (Super Admin)',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Live TiDB Cloud se saare Products, Quotations, Customers, Customer Requests, Users aur Settings 1-tap me download karein.',
                        style: TextStyle(fontSize: 12, color: AppColors.slate600),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7), foregroundColor: Colors.white),
                              onPressed: _downloadingBackupFormat.isNotEmpty ? null : () => _downloadCloudBackup('sql'),
                              icon: _downloadingBackupFormat == 'sql'
                                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.download, size: 16),
                              label: const Text('SQL (.sql)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _downloadingBackupFormat.isNotEmpty ? null : () => _downloadCloudBackup('json'),
                              icon: _downloadingBackupFormat == 'json'
                                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.data_object, size: 16),
                              label: const Text('JSON (.json)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}


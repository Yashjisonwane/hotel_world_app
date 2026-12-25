import 'dart:convert';

class BankAccount {
  final String id;
  final String label;
  final String bankName;
  final String accountHolder;
  final String accountNumber;
  final String ifscCode;
  final String branch;
  final String accountType;
  final String upiId;

  BankAccount({
    required this.id,
    required this.label,
    required this.bankName,
    required this.accountHolder,
    required this.accountNumber,
    required this.ifscCode,
    this.branch = '',
    this.accountType = 'Current',
    this.upiId = '',
  });

  static bool isHubBank(BankAccount b) {
    final combined = '${b.accountHolder} ${b.label}'.toLowerCase();
    return b.id == 'bank-hotel-hub' ||
        RegExp(r'hotel\s*hub', caseSensitive: false).hasMatch(combined) ||
        b.accountNumber.trim() == '657205500626';
  }

  static List<BankAccount> defaultAccounts() => [
        BankAccount(
          id: 'bank-hotel-world',
          label: 'Hotel World Indore (ICICI)',
          bankName: 'ICICI Bank',
          accountHolder: 'HOTEL WORLD INDORE',
          accountNumber: '657205500610',
          ifscCode: 'ICIC0006572',
          branch: 'Rajmohalla (Indore)',
          accountType: 'Current',
          upiId: '',
        ),
      ];

  String formatNoteLine() {
    final parts = <String>[];
    if (bankName.trim().isNotEmpty) parts.add('BANK : ${bankName.trim().toUpperCase()}');
    if (accountHolder.trim().isNotEmpty) parts.add('A/C : ${accountHolder.trim().toUpperCase()}');
    if (accountNumber.trim().isNotEmpty) parts.add('NO : ${accountNumber.trim()}');
    if (ifscCode.trim().isNotEmpty) parts.add('IFSC : ${ifscCode.trim().toUpperCase()}');
    if (branch.trim().isNotEmpty) parts.add('BRANCH : ${branch.trim().toUpperCase()}');
    if (upiId.trim().isNotEmpty) parts.add('UPI : ${upiId.trim()}');
    return parts.join(' | ');
  }

  static bool isBankTerm(StandardTerm t) {
    if (t.id.startsWith('bank-detail-')) return true;
    return RegExp(r'^BANK\s*:', caseSensitive: false).hasMatch(t.text.trim());
  }

  static List<StandardTerm> applyBankToTerms(List<StandardTerm> terms, BankAccount? bank) {
    final base = terms.where((t) => !isBankTerm(t)).toList();
    if (bank == null) return base;
    final line = bank.formatNoteLine();
    if (line.isEmpty) return base;
    return [
      ...base,
      StandardTerm(
        id: 'bank-detail-${bank.id}',
        text: line,
        color: '#E5A93C',
        hasPrefix: false,
      ),
    ];
  }

  static String? detectSelectedBankId(List<StandardTerm> terms, List<BankAccount> accounts, [String? explicitBankId]) {
    final bankList = accounts.isNotEmpty ? accounts : defaultAccounts();
    for (final t in terms) {
      if (isBankTerm(t)) {
        if (t.id.startsWith('bank-detail-')) {
          final id = t.id.replaceFirst('bank-detail-', '');
          for (final b in bankList) {
            if (b.id == id) return b.id;
          }
        }
        for (final b in bankList) {
          if (b.accountNumber.isNotEmpty && t.text.contains(b.accountNumber.trim())) {
            return b.id;
          }
        }
        return bankList.first.id;
      }
    }
    if (explicitBankId != null && explicitBankId.isNotEmpty) {
      for (final b in bankList) {
        if (b.id == explicitBankId) return b.id;
      }
    }
    return null;
  }

  factory BankAccount.fromJson(Map<String, dynamic> json) {
    return BankAccount(
      id: json['id']?.toString() ?? 'bank-${DateTime.now().millisecondsSinceEpoch}',
      label: json['label']?.toString() ?? json['accountHolder']?.toString() ?? 'Bank Account',
      bankName: json['bankName']?.toString() ?? 'ICICI Bank',
      accountHolder: json['accountHolder']?.toString() ?? '',
      accountNumber: json['accountNumber']?.toString() ?? '',
      ifscCode: json['ifscCode']?.toString().toUpperCase() ?? '',
      branch: json['branch']?.toString() ?? '',
      accountType: json['accountType']?.toString() ?? 'Current',
      upiId: json['upiId']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'bankName': bankName,
      'accountHolder': accountHolder,
      'accountNumber': accountNumber,
      'ifscCode': ifscCode,
      'branch': branch,
      'accountType': accountType,
      'upiId': upiId,
    };
  }
}

class StandardTerm {
  final String id;
  final String text;
  final String color;
  final bool hasPrefix;

  StandardTerm({
    required this.id,
    required this.text,
    this.color = '#ffffff',
    this.hasPrefix = true,
  });

  factory StandardTerm.fromJson(Map<String, dynamic> json) {
    return StandardTerm(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      color: json['color']?.toString() ?? '#ffffff',
      hasPrefix: json['hasPrefix'] != false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'color': color,
      'hasPrefix': hasPrefix,
    };
  }
}

class CompanySettings {
  final int id;
  final String companyName;
  final String tagline;
  final String? logoUrl;
  final String phone;
  final String email;
  final String website;
  final String address;
  final String gstin;
  final String pan;
  final String quotePrefix;
  final int defaultValidityDays;
  final String? bankName;
  final String? accountNumber;
  final String? ifscCode;
  final String? branch;
  final String headerBg;
  final String headerTextColor;
  final List<StandardTerm> standardTerms;
  final List<BankAccount> bankAccounts;

  CompanySettings({
    this.id = 1,
    this.companyName = 'HOTEL WORLD',
    this.tagline = 'ALL TYPES OF HOTELWARE & CATERING CROCKERY',
    this.logoUrl,
    this.phone = '94250-63550 / 70007-72501',
    this.email = 'hotelworld2017@gmail.com',
    this.website = 'www.hotelworld.in',
    this.address = '215 , JAWAHAR MARG (RAJMOHALLA) INDORE , M.P',
    this.gstin = '23ADBPC6221H1Z9',
    this.pan = 'ADBPC6221H',
    this.quotePrefix = 'HW/26-27/',
    this.defaultValidityDays = 15,
    this.bankName,
    this.accountNumber,
    this.ifscCode,
    this.branch,
    this.headerBg = '#000000',
    this.headerTextColor = '#E5A93C',
    this.standardTerms = const [],
    this.bankAccounts = const [],
  });

  factory CompanySettings.fromJson(Map<String, dynamic> json) {
    List<StandardTerm> terms = [];
    int termIdx = 0;
    void addRawTerm(dynamic t) {
      if (t is Map<String, dynamic>) {
        terms.add(StandardTerm.fromJson(t));
      } else if (t is Map) {
        terms.add(StandardTerm.fromJson(Map<String, dynamic>.from(t)));
      } else if (t != null) {
        final str = t.toString().replaceFirst(RegExp(r'^\d+\.\s*'), '').trim();
        if (str.isNotEmpty) {
          final isRed = RegExp(r'EXTRA|FREIGHT|CHARGE', caseSensitive: false).hasMatch(str);
          terms.add(StandardTerm(
            id: 't-${termIdx++}',
            text: str.replaceFirst(RegExp(r'^NOTE\s*:\s*', caseSensitive: false), '').trim(),
            color: isRed ? '#ef4444' : '#ffffff',
            hasPrefix: !isRed,
          ));
        }
      }
    }
    if (json['standardTerms'] != null && json['standardTerms'] is List) {
      for (var t in (json['standardTerms'] as List)) {
        addRawTerm(t);
      }
    } else if (json['termsAndConditions'] != null) {
      try {
        final parsed = jsonDecode(json['termsAndConditions'].toString());
        if (parsed is Map && parsed['standardTerms'] is List) {
          for (var t in (parsed['standardTerms'] as List)) {
            addRawTerm(t);
          }
        }
      } catch (_) {}
    }

    if (terms.isEmpty) {
      terms = [
        StandardTerm(id: 't-0', text: '100% ADVANCE PAYMENT', color: '#ffffff', hasPrefix: true),
        StandardTerm(id: 't-1', text: 'DELIVERY : IN A WEEK', color: '#ffffff', hasPrefix: true),
        StandardTerm(id: 't-2', text: 'PAYMENT METHOD : IMPS / CHEQUE / CASH', color: '#ffffff', hasPrefix: true),
        StandardTerm(id: 't-3', text: 'GST - EXTRA AND AS MENTIONED', color: '#ffffff', hasPrefix: true),
        StandardTerm(id: 't-4', text: 'OTHER CHARG - EXTRA', color: '#ef4444', hasPrefix: false),
        StandardTerm(id: 't-5', text: 'FREIGHT - EXTRA', color: '#ef4444', hasPrefix: false),
      ];
    }

    List<BankAccount> banks = [];
    if (json['bankAccounts'] != null && json['bankAccounts'] is List) {
      for (var b in (json['bankAccounts'] as List)) {
        if (b is Map) {
          final parsedBank = BankAccount.fromJson(Map<String, dynamic>.from(b));
          if (!BankAccount.isHubBank(parsedBank)) banks.add(parsedBank);
        }
      }
    } else if (json['termsAndConditions'] != null) {
      try {
        final parsed = jsonDecode(json['termsAndConditions'].toString());
        if (parsed is Map && parsed['bankAccounts'] is List) {
          for (var b in (parsed['bankAccounts'] as List)) {
            if (b is Map) {
              final parsedBank = BankAccount.fromJson(Map<String, dynamic>.from(b));
              if (!BankAccount.isHubBank(parsedBank)) banks.add(parsedBank);
            }
          }
        }
      } catch (_) {}
    }
    if (banks.isEmpty) {
      banks = BankAccount.defaultAccounts();
    }

    return CompanySettings(
      id: int.tryParse(json['id']?.toString() ?? '1') ?? 1,
      companyName: json['companyName']?.toString() ?? 'HOTEL WORLD',
      tagline: json['tagline']?.toString() ?? 'ALL TYPES OF HOTELWARE & CATERING CROCKERY',
      logoUrl: json['logoUrl']?.toString(),
      phone: json['phone']?.toString() ?? '94250-63550 / 70007-72501',
      email: json['email']?.toString() ?? 'hotelworld2017@gmail.com',
      website: json['website']?.toString() ?? 'www.hotelworld.in',
      address: json['address']?.toString() ?? '215 , JAWAHAR MARG (RAJMOHALLA) INDORE , M.P',
      gstin: json['gstin']?.toString() ?? '23ADBPC6221H1Z9',
      pan: json['pan']?.toString() ?? 'ADBPC6221H',
      quotePrefix: json['quotePrefix']?.toString() ?? 'HW/26-27/',
      defaultValidityDays: int.tryParse(json['defaultValidityDays']?.toString() ?? '15') ?? 15,
      bankName: json['bankName']?.toString(),
      accountNumber: json['accountNumber']?.toString(),
      ifscCode: json['ifscCode']?.toString(),
      branch: json['branch']?.toString(),
      headerBg: json['headerBg']?.toString() ?? '#000000',
      headerTextColor: json['headerTextColor']?.toString() ?? '#E5A93C',
      standardTerms: terms,
      bankAccounts: banks,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'companyName': companyName,
      'tagline': tagline,
      'logoUrl': logoUrl,
      'phone': phone,
      'email': email,
      'website': website,
      'address': address,
      'gstin': gstin,
      'pan': pan,
      'quotePrefix': quotePrefix,
      'defaultValidityDays': defaultValidityDays,
      'bankName': bankName,
      'accountNumber': accountNumber,
      'ifscCode': ifscCode,
      'branch': branch,
      'headerBg': headerBg,
      'headerTextColor': headerTextColor,
      'standardTerms': standardTerms.map((t) => t.toJson()).toList(),
      'bankAccounts': (bankAccounts.isNotEmpty ? bankAccounts : BankAccount.defaultAccounts()).map((b) => b.toJson()).toList(),
    };
  }
}


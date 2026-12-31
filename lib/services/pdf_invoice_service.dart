import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:dio/dio.dart';
import '../constants/api_constants.dart';
import '../models/quotation.dart';
import '../models/quotation_item.dart';
import '../models/company_settings.dart';
import 'storage_service.dart';

class PdfInvoiceService {
  static final DateFormat dateFormatter = DateFormat('dd/MM/yyyy');

  static String formatAmount(double val) {
    final formatter = NumberFormat('#,##,##0.00', 'en_IN');
    return formatter.format(val);
  }

  static String formatInteger(double val) {
    final formatter = NumberFormat('#,##,##0', 'en_IN');
    return formatter.format(val);
  }

  static String formatPrice(double val) {
    if (val % 1 == 0) {
      final formatter = NumberFormat('#,##,##0', 'en_IN');
      return formatter.format(val);
    } else {
      final formatter = NumberFormat('#,##,##0.00', 'en_IN');
      return formatter.format(val);
    }
  }

  static String _cleanItemName(String name) {
    return name.replaceAll(RegExp(r'\s*\(\s*inc[\s.]*gst\s*\)', caseSensitive: false), '')
               .replaceAll(RegExp(r'\s*inc[\s.]*gst\b', caseSensitive: false), '')
               .trim();
  }

  static Future<Uint8List> generateQuotationPdf({
    required Quotation quotation,
    required CompanySettings settings,
  }) async {
    // 0. Load Unicode TrueType Fonts with Native Indian Rupee (₹) Symbol Support
    pw.Font? ttfRegular;
    pw.Font? ttfBold;
    try {
      ttfRegular = await PdfGoogleFonts.notoSansRegular();
      ttfBold = await PdfGoogleFonts.notoSansBold();
    } catch (_) {}

    final bool fontLoaded = ttfRegular != null && ttfBold != null;
    final String currSymbol = fontLoaded ? '₹ ' : 'Rs. ';

    final pw.ThemeData pdfTheme = fontLoaded
        ? pw.ThemeData.withFont(base: ttfRegular, bold: ttfBold)
        : pw.ThemeData.base();

    final pdf = pw.Document(theme: pdfTheme);

    // 1. Load Company Logo
    pw.MemoryImage? logoImage;
    try {
      final logoBytes = await rootBundle.load('assets/images/logo.png');
      logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
    } catch (_) {}

    // 2. Pre-fetch Item Images for Photo Mode
    final Map<String, pw.MemoryImage> itemImages = {};
    final isPhotoMode = quotation.presentationMode == 'PHOTO';

    if (isPhotoMode) {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 6), receiveTimeout: const Duration(seconds: 15)));
      final backendUrl = StorageService.getBackendUrl();
      for (final it in quotation.items) {
        final rawUrl = it.imageUrl;
        if (rawUrl != null && rawUrl.isNotEmpty && !itemImages.containsKey(rawUrl)) {
          try {
            if (rawUrl.startsWith('data:image') && rawUrl.contains(',')) {
              final bytes = base64Decode(rawUrl.split(',').last);
              itemImages[rawUrl] = pw.MemoryImage(bytes);
            } else if (rawUrl.startsWith('http') || rawUrl.startsWith('/uploads') || rawUrl.startsWith('uploads/')) {
              final resolvedUrl = ApiConstants.resolveImageUrl(rawUrl, backendUrl);
              final res = await dio.get<List<int>>(resolvedUrl, options: Options(responseType: ResponseType.bytes));
              if (res.data != null) {
                itemImages[rawUrl] = pw.MemoryImage(Uint8List.fromList(res.data!));
              }
            } else {
              final file = File(rawUrl);
              if (await file.exists()) {
                final bytes = await file.readAsBytes();
                itemImages[rawUrl] = pw.MemoryImage(bytes);
              }
            }
          } catch (_) {}
        }
      }
    }

    final dashChar = fontLoaded ? '—' : '-';
    final hasGst = quotation.hasGst;
    final showGstRateCol = hasGst;
    final showTaxBreakdownCols = quotation.showTaxBreakdownCols;
    final docTitle = quotation.documentTitle.isNotEmpty ? quotation.documentTitle.toUpperCase() : 'QUOTATION';
    final isMachinery = quotation.quotationType == 'MACHINERY';
    final hasItemDiscounts = quotation.items.any((it) => (it.discountPercent != null && it.discountPercent! > 0));

    // 3. Build MultiPage Document matching Indore Hotel World Official Reference Layout
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(16),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 4),
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
          ),
        ),
        build: (context) {
          return [
            // ==============================================================
            // 0-3. DOCUMENT HEADER & META
            // ==============================================================
            pw.Container(
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  top: pw.BorderSide(color: PdfColors.black, width: 2),
                  left: pw.BorderSide(color: PdfColors.black, width: 2),
                  right: pw.BorderSide(color: PdfColors.black, width: 2),
                  bottom: pw.BorderSide(color: PdfColors.black, width: 2),
                ),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  // ==============================================================
                  // 0. TOP DOCUMENT TITLE BANNER (Pitch Black + Gold Text)
                  // ==============================================================
                  pw.Container(
                    width: double.infinity,
                    color: PdfColors.black,
                    padding: const pw.EdgeInsets.symmetric(vertical: 4),
                    child: pw.Center(
                      child: pw.Text(
                        docTitle,
                        style: pw.TextStyle(
                          color: PdfColor.fromHex('#E5A93C'),
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 4,
                        ),
                      ),
                    ),
                  ),

                  // ==============================================================
                  // 1. HOTEL WORLD BRAND HEADER (Black Background + Gold Title + HW Logo)
                  // ==============================================================
                  pw.Container(
                    color: PdfColors.black,
                    padding: const pw.EdgeInsets.fromLTRB(14, 6, 14, 10),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        // Left Company Meta
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                settings.companyName.isNotEmpty ? settings.companyName : 'HOTEL WORLD',
                                style: pw.TextStyle(
                                  color: PdfColor.fromHex('#E5A93C'),
                                  fontSize: 18,
                                  fontWeight: pw.FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              pw.SizedBox(height: 2),
                              pw.Text(
                                settings.tagline.isNotEmpty ? settings.tagline.toUpperCase() : 'ALL TYPES OF HOTELWARE & CATERING CROCKERY',
                                style: pw.TextStyle(
                                  color: PdfColors.white,
                                  fontSize: 8.5,
                                  fontWeight: pw.FontWeight.bold,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              pw.SizedBox(height: 3),
                              pw.Text(
                                'ADDRESS : ${settings.address.isNotEmpty ? settings.address : "215 , JAWAHAR MARG (RAJMOHALLA) INDORE , M.P"}',
                                style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                              ),
                              pw.Text(
                                'PHONE NO. ${settings.phone.isNotEmpty ? settings.phone : "94250-63550 / 70007-72501"}',
                                style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                              ),
                              pw.Text(
                                'E-MAIL : ${settings.email.isNotEmpty ? settings.email : "hotelworld2017@gmail.com"}',
                                style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                              ),
                              pw.Text(
                                'GSTIN : ${settings.gstin.isNotEmpty ? settings.gstin : "23ADBPC6221H1Z9"}',
                                style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                              ),
                            ],
                          ),
                        ),

                        // Right Logo Plate
                        if (logoImage != null)
                          pw.Container(
                            width: 100,
                            height: 55,
                            child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                          ),
                      ],
                    ),
                  ),

                  // ==============================================================
                  // 2. PURCHASER and DATE BOXES (Side-by-side with Black Borders)
                  // ==============================================================
                  pw.Container(
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        top: pw.BorderSide(color: PdfColors.black, width: 2),
                        bottom: pw.BorderSide(color: PdfColors.black, width: 2),
                      ),
                    ),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        // Purchaser Box (Left 68%)
                        pw.Expanded(
                          flex: 68,
                          child: pw.Container(
                            decoration: const pw.BoxDecoration(
                              border: pw.Border(right: pw.BorderSide(color: PdfColors.black, width: 2)),
                            ),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                              children: [
                                pw.Container(
                                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                                  decoration: const pw.BoxDecoration(
                                    border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black, width: 1.5)),
                                  ),
                                  child: pw.Center(
                                    child: pw.Text(
                                      'PURCHASER',
                                      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, letterSpacing: 1),
                                    ),
                                  ),
                                ),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 10),
                                  child: pw.Column(
                                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                                    children: [
                                      pw.Text('NAME : ${quotation.customerName.toUpperCase()}', style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold)),
                                      pw.SizedBox(height: 3),
                                      pw.Text('ADDRESS : ${quotation.customerAddress != null && quotation.customerAddress!.isNotEmpty ? quotation.customerAddress! : "—"}', style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
                                      pw.SizedBox(height: 3),
                                      pw.Text('PHONE NO. : ${quotation.customerPhone != null && quotation.customerPhone!.isNotEmpty ? quotation.customerPhone! : "—"}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                                      pw.SizedBox(height: 3),
                                      pw.Text('E-MAIL : ${quotation.customerEmail != null && quotation.customerEmail!.isNotEmpty ? quotation.customerEmail! : "—"}', style: const pw.TextStyle(fontSize: 10)),
                                      pw.SizedBox(height: 3),
                                      pw.Text('GSTIN : ${quotation.customerGstin != null && quotation.customerGstin!.isNotEmpty ? quotation.customerGstin! : "—"}', style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Date & Quote No Box (Right 32%)
                        pw.Expanded(
                          flex: 32,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                            children: [
                              pw.Container(
                                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black, width: 1.5)),
                                ),
                                child: pw.Center(
                                  child: pw.Text(
                                    'DATE',
                                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, letterSpacing: 1),
                                  ),
                                ),
                              ),
                              pw.Padding(
                                padding: const pw.EdgeInsets.fromLTRB(6, 12, 6, 12),
                                child: pw.Column(
                                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                                  children: [
                                    pw.Text(
                                      dateFormatter.format(quotation.date),
                                      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                                    ),
                                    pw.SizedBox(height: 4),
                                    pw.Text(
                                      '#${quotation.quotationNumber}',
                                      style: pw.TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: pw.FontWeight.bold,
                                        color: PdfColor.fromHex('#1E40AF'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ==============================================================
                  // 3. ORDER & ESTIMATE / QUOTATION BANNER
                  // ==============================================================
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 4),
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black, width: 2)),
                    ),
                    child: pw.Center(
                      child: pw.Text(
                        docTitle == 'QUOTATION' ? 'ORDER & ESTIMATE / QUOTATION' : docTitle,
                        style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, letterSpacing: 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ==============================================================
            // 4. ITEMS TABLE (Machinery 10-col OR Standard layout)
            // ==============================================================
            if (isMachinery) ...(() {
              // Group items cleanly by section preserving order
              final sectionNames = <String>[];
              final grouped = <String, List<QuotationItem>>{};
              for (final it in quotation.items) {
                final sec = (it.section ?? '').trim();
                if (!grouped.containsKey(sec)) {
                  sectionNames.add(sec);
                  grouped[sec] = <QuotationItem>[];
                }
                grouped[sec]!.add(it);
              }

              final machCols = <int, pw.TableColumnWidth>{};
              int cIdx = 0;
              machCols[cIdx++] = const pw.FixedColumnWidth(22); // S.N.
              machCols[cIdx++] = pw.FixedColumnWidth(isPhotoMode ? 88 : 102); // PARTICULAR
              if (isPhotoMode) machCols[cIdx++] = const pw.FixedColumnWidth(42); // IMAGE
              machCols[cIdx++] = const pw.FlexColumnWidth(2.6); // SPECIFICATION
              if (showGstRateCol) machCols[cIdx++] = const pw.FixedColumnWidth(48); // GST %
              machCols[cIdx++] = const pw.FixedColumnWidth(36); // QTY
              machCols[cIdx++] = const pw.FixedColumnWidth(46); // RATE
              machCols[cIdx++] = const pw.FixedColumnWidth(52); // AMOUNT
              if (showTaxBreakdownCols) {
                machCols[cIdx++] = const pw.FixedColumnWidth(48); // GST AMOUNT
                machCols[cIdx++] = const pw.FixedColumnWidth(56); // WITH TAX
              }

              int machSn = 0;
              final rows = <pw.TableRow>[
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.white),
                  children: [
                    _buildTh('S.N.', align: pw.TextAlign.center),
                    _buildTh('PARTICULAR', align: pw.TextAlign.left),
                    if (isPhotoMode) _buildTh('IMAGE', align: pw.TextAlign.center),
                    _buildTh('SPECIFICATION', align: pw.TextAlign.left),
                    if (showGstRateCol) _buildTh('GST %', align: pw.TextAlign.center),
                    _buildTh('QTY', align: pw.TextAlign.center),
                    _buildTh('RATE', align: pw.TextAlign.right),
                    _buildTh('AMOUNT', align: pw.TextAlign.right),
                    if (showTaxBreakdownCols) ...[
                      _buildTh('GST AMT', align: pw.TextAlign.right),
                      _buildTh('WITH TAX', align: pw.TextAlign.right),
                    ],
                  ],
                ),
              ];

              for (final sec in sectionNames) {
                final secItems = grouped[sec]!;
                final hasSection = sec.isNotEmpty;
                if (hasSection) {
                  // Full-width section header row inside table
                  rows.add(
                    pw.TableRow(
                      decoration: pw.BoxDecoration(color: PdfColor.fromHex('#E2E8F0')),
                      children: [
                        pw.Container(),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 5),
                          child: pw.Text(
                            sec.toUpperCase(),
                            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F172A')),
                          ),
                        ),
                        for (int k = 2; k < machCols.length; k++) pw.SizedBox.shrink(),
                      ],
                    ),
                  );
                }

                double secBasic = 0;
                double secGst = 0;
                for (final it in secItems) {
                  machSn++;
                  final qtyStr = '${it.quantity == it.quantity.roundToDouble() ? it.quantity.toInt() : it.quantity} ${it.unit}';
                  final basicAmt = it.netAmount > 0 || it.price <= 0 ? it.netAmount : (it.quantity * it.price);
                  final isInc = it.isGstInclusive;
                  final isComp = (it.gstText ?? '').toLowerCase().contains('compulsory');
                  final isAdded = !isInc && it.isGstAdded && it.gstRate > 0 && quotation.gstMode != 'WITHOUT_GST';
                  final itemGst = isAdded ? ((it.gstAmount > 0) ? it.gstAmount : (basicAmt * it.gstRate) / 100.0) : 0.0;
                  secBasic += basicAmt;
                  secGst += itemGst;

                  final gstRateText = it.gstRate == 0 && !isInc
                      ? '0%'
                      : (isInc
                          ? '${it.gstRate.toInt()}% Incl.'
                          : (isComp ? '${it.gstRate.toInt()}% COMP.' : '${it.gstRate.toInt()}% Extra'));
                  final img = (it.imageUrl != null) ? itemImages[it.imageUrl!] : null;

                  rows.add(
                    pw.TableRow(
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                          alignment: pw.Alignment.center,
                          child: pw.Text('$machSn', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.fromLTRB(5, 4, 4, 4),
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(_cleanItemName(it.name).toUpperCase(), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                              if (it.installationCharge > 0)
                                pw.Text('* Fitting: $currSymbol${formatAmount(it.installationCharge)}', style: pw.TextStyle(fontSize: 6.5, color: PdfColor.fromHex('#0369A1'))),
                            ],
                          ),
                        ),
                        if (isPhotoMode)
                          pw.Container(
                            padding: const pw.EdgeInsets.all(2),
                            alignment: pw.Alignment.center,
                            child: img != null
                                ? pw.Container(width: 36, height: 36, child: pw.Image(img, fit: pw.BoxFit.contain))
                                : pw.Text(dashChar, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey500)),
                          ),
                        pw.Container(
                          padding: const pw.EdgeInsets.fromLTRB(5, 4, 4, 4),
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                (it.specification != null && it.specification!.trim().isNotEmpty) ? it.specification!.trim() : dashChar,
                                style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black),
                              ),
                              if (it.size != null && it.size!.trim().isNotEmpty)
                                pw.Text('Size: ${it.size!.trim()}', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                            ],
                          ),
                        ),
                        if (showGstRateCol)
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                            alignment: pw.Alignment.center,
                            child: pw.Text(gstRateText, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                          ),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                          alignment: pw.Alignment.center,
                          child: pw.Text(qtyStr, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
                          alignment: pw.Alignment.centerRight,
                          child: pw.Text('$currSymbol${formatInteger(it.price)}', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                          alignment: pw.Alignment.centerRight,
                          child: pw.Text('$currSymbol${formatInteger(basicAmt)}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                        ),
                        if (showTaxBreakdownCols) ...[
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                            alignment: (isAdded || isInc) ? pw.Alignment.centerRight : pw.Alignment.center,
                            child: pw.Text(
                              isInc
                                  ? 'Incl.'
                                  : (itemGst > 0
                                      ? '$currSymbol${formatInteger(itemGst)}'
                                      : (it.gstRate > 0 ? 'Extra' : dashChar)),
                              style: pw.TextStyle(
                                fontSize: (isAdded || isInc) ? 8 : 7.5,
                                fontWeight: pw.FontWeight.bold,
                                color: itemGst > 0 ? PdfColor.fromHex('#047857') : PdfColors.grey600,
                              ),
                            ),
                          ),
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                            alignment: (isAdded || isInc) ? pw.Alignment.centerRight : pw.Alignment.center,
                            child: pw.Text(
                              (isAdded || isInc) ? '$currSymbol${formatInteger(basicAmt + itemGst)}' : dashChar,
                              style: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: (isAdded || isInc) ? pw.FontWeight.bold : pw.FontWeight.normal,
                                color: (isAdded || isInc) ? PdfColors.black : PdfColors.grey600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                if (hasSection) {
                  // Named section subtotal row aligned under AMOUNT / GST AMT / WITH TAX
                  rows.add(
                    pw.TableRow(
                      decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F8FAFC')),
                      children: [
                        for (int k = 0; k < machCols.length - (showTaxBreakdownCols ? 4 : 2); k++) pw.SizedBox.shrink(),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                          alignment: pw.Alignment.centerRight,
                          child: pw.Text('SUBTOTAL:', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                          alignment: pw.Alignment.centerRight,
                          child: pw.Text('$currSymbol${formatInteger(secBasic)}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                        ),
                        if (showTaxBreakdownCols) ...[
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                            alignment: secGst > 0 ? pw.Alignment.centerRight : pw.Alignment.center,
                            child: pw.Text(
                              secGst > 0 ? '+$currSymbol${formatInteger(secGst)}' : dashChar,
                              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: secGst > 0 ? PdfColor.fromHex('#047857') : PdfColors.grey600),
                            ),
                          ),
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                            alignment: secGst > 0 ? pw.Alignment.centerRight : pw.Alignment.center,
                            child: pw.Text(
                              secGst > 0 ? '$currSymbol${formatInteger(secBasic + secGst)}' : dashChar,
                              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: secGst > 0 ? PdfColors.black : PdfColors.grey600),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }
              }

              return [
                pw.Table(
                  border: const pw.TableBorder(
                    left: pw.BorderSide(color: PdfColors.black, width: 2),
                    right: pw.BorderSide(color: PdfColors.black, width: 2),
                    bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
                    horizontalInside: pw.BorderSide(color: PdfColors.black, width: 1),
                    verticalInside: pw.BorderSide(color: PdfColors.black, width: 1),
                  ),
                  columnWidths: machCols,
                  children: rows,
                ),
              ];
            })() else ...(() {
              final stdColWidths = hasItemDiscounts
                  ? (isPhotoMode
                      ? {
                          0: const pw.FixedColumnWidth(24), // S.N.
                          1: const pw.FixedColumnWidth(42), // PHOTO
                          2: const pw.FlexColumnWidth(3),   // PARTICULAR
                          3: const pw.FixedColumnWidth(44), // QTY
                          4: const pw.FixedColumnWidth(44), // MRP
                          5: const pw.FixedColumnWidth(38), // LESS %
                          6: const pw.FixedColumnWidth(46), // NET RATE
                          if (hasGst) ...{
                            7: const pw.FixedColumnWidth(58), // NET. AMT
                            8: const pw.FixedColumnWidth(38), // GST%
                          },
                          if (hasGst) 9: const pw.FixedColumnWidth(64) else 7: const pw.FixedColumnWidth(64), // GROSS AMT.
                        }
                      : {
                          0: const pw.FixedColumnWidth(26), // S.N.
                          1: const pw.FlexColumnWidth(3.2), // PARTICULAR
                          2: const pw.FixedColumnWidth(48), // QTY
                          3: const pw.FixedColumnWidth(46), // MRP
                          4: const pw.FixedColumnWidth(40), // LESS %
                          5: const pw.FixedColumnWidth(48), // NET RATE
                          if (hasGst) ...{
                            6: const pw.FixedColumnWidth(62), // NET. AMT
                            7: const pw.FixedColumnWidth(38), // GST%
                          },
                          if (hasGst) 8: const pw.FixedColumnWidth(66) else 6: const pw.FixedColumnWidth(66), // GROSS AMT.
                        })
                  : (isPhotoMode
                      ? {
                          0: const pw.FixedColumnWidth(26), // S.N.
                          1: const pw.FixedColumnWidth(46), // PHOTO
                          2: const pw.FlexColumnWidth(3),   // PARTICULAR
                          3: const pw.FixedColumnWidth(48), // QTY
                          4: const pw.FixedColumnWidth(48), // PRICE
                          if (hasGst) ...{
                            5: const pw.FixedColumnWidth(66), // NET. AMT
                            6: const pw.FixedColumnWidth(40), // GST%
                          },
                          if (hasGst) 7: const pw.FixedColumnWidth(68) else 5: const pw.FixedColumnWidth(68), // GROSS AMT.
                        }
                      : {
                          0: const pw.FixedColumnWidth(28), // S.N.
                          1: const pw.FlexColumnWidth(3.5), // PARTICULAR
                          2: const pw.FixedColumnWidth(52), // QTY
                          3: const pw.FixedColumnWidth(52), // PRICE
                          if (hasGst) ...{
                            4: const pw.FixedColumnWidth(68), // NET. AMT
                            5: const pw.FixedColumnWidth(42), // GST%
                          },
                          if (hasGst) 6: const pw.FixedColumnWidth(70) else 4: const pw.FixedColumnWidth(70), // GROSS AMT.
                        });

              pw.TableRow buildHeaderRow() => pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.white),
                children: [
                  _buildTh('S.N.', align: pw.TextAlign.center),
                  if (isPhotoMode) _buildTh('PHOTO', align: pw.TextAlign.center),
                  _buildTh('PARTICULAR', align: pw.TextAlign.left),
                  if (hasItemDiscounts) ...[
                    _buildTh('QTY', align: pw.TextAlign.center),
                    _buildTh('MRP', align: pw.TextAlign.center),
                    _buildTh('LESS %', align: pw.TextAlign.center),
                    _buildTh('NET RATE', align: pw.TextAlign.center),
                  ] else ...[
                    _buildTh('QTY', align: pw.TextAlign.center),
                    _buildTh('PRICE', align: pw.TextAlign.center),
                  ],
                  if (hasGst) ...[
                    _buildTh('NET. AMT', align: pw.TextAlign.right),
                    _buildTh('GST%', align: pw.TextAlign.center),
                  ],
                  _buildTh(hasGst ? 'GROSS AMT.' : 'AMOUNT', align: pw.TextAlign.right),
                ],
              );

              pw.TableRow buildItemRow(QuotationItem it, int sn) {
                final img = (it.imageUrl != null) ? itemImages[it.imageUrl!] : null;
                return pw.TableRow(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                      alignment: pw.Alignment.center,
                      child: pw.Text('$sn', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    ),
                    if (isPhotoMode)
                      pw.Container(
                        padding: const pw.EdgeInsets.all(2),
                        alignment: pw.Alignment.center,
                        child: img != null
                            ? pw.Container(width: 38, height: 38, child: pw.Image(img, fit: pw.BoxFit.contain))
                            : pw.Text(dashChar, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey500)),
                      ),
                    pw.Container(
                      padding: const pw.EdgeInsets.fromLTRB(6, 4, 6, 4),
                      alignment: pw.Alignment.centerLeft,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(_cleanItemName(it.name).toUpperCase(), style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                          if (it.installationCharge > 0)
                            pw.Text('* Includes Fitting: $currSymbol${formatAmount(it.installationCharge)}', style: pw.TextStyle(fontSize: 7, color: PdfColor.fromHex('#0369A1'))),
                        ],
                      ),
                    ),
                    if (hasItemDiscounts) ...[
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        alignment: pw.Alignment.center,
                        child: pw.Text('${it.quantity == it.quantity.roundToDouble() ? it.quantity.toInt() : it.quantity} ${it.unit}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        alignment: pw.Alignment.center,
                        child: pw.Text(formatPrice(it.mrp != null && it.mrp! > 0 ? it.mrp! : it.price), style: const pw.TextStyle(fontSize: 8)),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        alignment: pw.Alignment.center,
                        child: pw.Text(
                          (it.discountPercent != null && it.discountPercent! > 0)
                              ? '${it.discountPercent! == it.discountPercent!.roundToDouble() ? it.discountPercent!.toInt() : it.discountPercent}%'
                              : dashChar,
                          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: (it.discountPercent != null && it.discountPercent! > 0) ? PdfColor.fromHex('#DC2626') : PdfColors.black),
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        alignment: pw.Alignment.center,
                        child: pw.Text(formatPrice(it.price), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                      ),
                    ] else ...[
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        alignment: pw.Alignment.center,
                        child: pw.Text('${it.quantity == it.quantity.roundToDouble() ? it.quantity.toInt() : it.quantity} ${it.unit}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        alignment: pw.Alignment.center,
                        child: pw.Row(
                          mainAxisSize: pw.MainAxisSize.min,
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          children: [
                            pw.Text(formatPrice(it.price), style: const pw.TextStyle(fontSize: 8)),
                            if (it.isGstInclusive || RegExp(r'\b(inc[\s.]*gst|inclusive)\b', caseSensitive: false).hasMatch('${it.name} ${it.gstText ?? ''}')) ...[
                              pw.SizedBox(width: 2),
                              pw.Text(
                                it.gstInclusiveText?.isNotEmpty == true
                                    ? '(${it.gstInclusiveText})'
                                    : (it.gstText != null && RegExp(r'\b(5%|12%|18%|28%)\b').hasMatch(it.gstText!)
                                        ? '(${it.gstRate.toInt()}% Inc. GST)'
                                        : '(Inc. GST)'),
                                style: pw.TextStyle(fontSize: 6, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#15803D')),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (hasGst)
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text(formatAmount(it.netAmount), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                      ),
                    if (hasGst)
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        alignment: pw.Alignment.center,
                        child: pw.Text(
                          it.isGstInclusive
                              ? '${it.gstRate.toInt()}% Incl.'
                              : (it.gstRate == 0
                                  ? '0%'
                                  : ((it.gstText ?? '').toLowerCase().contains('compulsory')
                                      ? '${it.gstRate.toInt()}% COMP.'
                                      : '${it.gstRate.toInt()}% Extra')),
                          style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
                        ),
                      ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                      alignment: pw.Alignment.centerRight,
                      child: pw.Text(formatAmount(hasGst ? it.grossAmount : it.netAmount), style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    ),
                  ],
                );
              }

              final hasStdSections = quotation.items.any((it) => (it.section ?? '').trim().isNotEmpty);
              if (!hasStdSections) {
                return [
                  pw.Table(
                    border: const pw.TableBorder(
                      left: pw.BorderSide(color: PdfColors.black, width: 2),
                      right: pw.BorderSide(color: PdfColors.black, width: 2),
                      bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
                      horizontalInside: pw.BorderSide(color: PdfColors.black, width: 1),
                      verticalInside: pw.BorderSide(color: PdfColors.black, width: 1),
                    ),
                    columnWidths: stdColWidths,
                    children: [
                      buildHeaderRow(),
                      ...quotation.items.asMap().entries.map((entry) => buildItemRow(entry.value, entry.key + 1)),
                    ],
                  ),
                ];
              }

              // Group items by section preserving first-seen order with full-width CENTERED section headers
              final secOrder = <String>[];
              final secMap = <String, List<QuotationItem>>{};
              for (final it in quotation.items) {
                final s = (it.section ?? '').trim();
                if (!secMap.containsKey(s)) {
                  secOrder.add(s);
                  secMap[s] = <QuotationItem>[];
                }
                secMap[s]!.add(it);
              }

              final widgets = <pw.Widget>[
                pw.Table(
                  border: const pw.TableBorder(
                    left: pw.BorderSide(color: PdfColors.black, width: 2),
                    right: pw.BorderSide(color: PdfColors.black, width: 2),
                    bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
                    verticalInside: pw.BorderSide(color: PdfColors.black, width: 1),
                  ),
                  columnWidths: stdColWidths,
                  children: [buildHeaderRow()],
                ),
              ];

              int stdSn = 0;
              for (int gIdx = 0; gIdx < secOrder.length; gIdx++) {
                final secName = secOrder[gIdx];
                final grpItems = secMap[secName]!;
                final isLast = gIdx == secOrder.length - 1;
                if (secName.isNotEmpty) {
                  widgets.add(
                    pw.Container(
                      width: double.infinity,
                      padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 8),
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#F1F5F9'),
                        border: const pw.Border(
                          left: pw.BorderSide(color: PdfColors.black, width: 2),
                          right: pw.BorderSide(color: PdfColors.black, width: 2),
                          bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
                        ),
                      ),
                      child: pw.Text(
                        secName.toUpperCase(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, letterSpacing: 0.8, color: PdfColor.fromHex('#0F172A')),
                      ),
                    ),
                  );
                }
                widgets.add(
                  pw.Table(
                    border: pw.TableBorder(
                      left: const pw.BorderSide(color: PdfColors.black, width: 2),
                      right: const pw.BorderSide(color: PdfColors.black, width: 2),
                      bottom: pw.BorderSide(color: PdfColors.black, width: isLast ? 1.5 : 1),
                      horizontalInside: const pw.BorderSide(color: PdfColors.black, width: 1),
                      verticalInside: const pw.BorderSide(color: PdfColors.black, width: 1),
                    ),
                    columnWidths: stdColWidths,
                    children: grpItems.map((it) => buildItemRow(it, ++stdSn)).toList(),
                  ),
                );
              }
              return widgets;
            })(),

                  // ==============================================================
                  // 5-7. SUMMARY, CHARGES, TOTAL PAYABLE & FOOTER
                  // ==============================================================
                  pw.Container(
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        left: pw.BorderSide(color: PdfColors.black, width: 2),
                        right: pw.BorderSide(color: PdfColors.black, width: 2),
                        bottom: pw.BorderSide(color: PdfColors.black, width: 2),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                      children: [
                  if (quotation.totalGst > 0)
                    pw.Container(
                      decoration: const pw.BoxDecoration(
                        border: pw.Border(
                          bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
                        ),
                      ),
                      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.end,
                        children: [
                          pw.Text('TOTAL NET AMT: ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                          pw.Text('$currSymbol${formatAmount(quotation.totalNet)}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.SizedBox(width: 14),
                          pw.Text('GST (${quotation.items.any((it) => it.isGstAdded && it.gstRate > 0) ? quotation.items.firstWhere((it) => it.isGstAdded && it.gstRate > 0).gstRate.toStringAsFixed(0) : '18'}%): ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.Text('+ $currSymbol${formatAmount(quotation.totalGst)}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#047857'))),
                        ],
                      ),
                    ),

                  // Additional charges rows (if any)
                  if (quotation.installationCharges > 0 || quotation.packingCharges > 0 || quotation.deliveryCharges > 0 || quotation.previousCharges > 0 || quotation.overallDiscount > 0)
                    pw.Container(
                      decoration: const pw.BoxDecoration(
                        border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black, width: 1)),
                      ),
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.end,
                        children: [
                          if (quotation.installationCharges > 0) ...[
                            pw.Text('INSTALLATION: +$currSymbol${formatInteger(quotation.installationCharges)}   ', style: pw.TextStyle(fontSize: 7.5, color: PdfColor.fromHex('#0369A1'))),
                          ],
                          if (quotation.packingCharges > 0) ...[
                            pw.Text('${quotation.packingChargeLabel}: +$currSymbol${formatInteger(quotation.packingCharges)}   ', style: const pw.TextStyle(fontSize: 7.5)),
                          ],
                          if (quotation.deliveryCharges > 0) ...[
                            pw.Text('${quotation.deliveryChargeLabel}: +$currSymbol${formatInteger(quotation.deliveryCharges)}   ', style: const pw.TextStyle(fontSize: 7.5)),
                          ],
                          if (quotation.previousCharges > 0) ...[
                            pw.Text('${quotation.previousChargeLabel}: +$currSymbol${formatInteger(quotation.previousCharges)}   ', style: pw.TextStyle(fontSize: 7.5, color: PdfColor.fromHex('#B45309'))),
                          ],
                          if (quotation.overallDiscount > 0) ...[
                            pw.Text('DISCOUNT: -$currSymbol${formatAmount(quotation.overallDiscount)}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#DC2626'))),
                          ],
                        ],
                      ),
                    ),

                  // ==============================================================
                  // 6. TOTAL PAYABLE STRIP (Grey background + Final Amount)
                  // ==============================================================
                  pw.Container(
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#E2E8F0'),
                      border: const pw.Border(bottom: pw.BorderSide(color: PdfColors.black, width: 2)),
                    ),
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              quotation.totalGst > 0 ? 'TOTAL PAYABLE (INCL. GST & ALL CHARGES)' : 'TOTAL PAYABLE (ALL CHARGES)',
                              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, letterSpacing: 0.3),
                            ),
                            pw.Text(
                              'All prices quoted are in Indian Rupees (INR)',
                              style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Text(
                              'FINAL AMOUNT   ',
                              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5),
                            ),
                            pw.Text(
                              '$currSymbol${formatAmount(quotation.finalAmount)}',
                              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ==============================================================
                  // 7. BOTTOM PITCH BLACK FOOTER (Terms on Left, Signatures on Right)
                  // ==============================================================
                  pw.Container(
                    color: PdfColors.black,
                    padding: const pw.EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        // Left Notes (Dynamic from quotation.terms or companySettings.standardTerms, including Bank Details)
                        pw.Expanded(
                          flex: 62,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: (() {
                              final rawTerms = quotation.terms.isNotEmpty
                                  ? quotation.terms
                                  : settings.standardTerms;
                              if (rawTerms.isEmpty) {
                                return [
                                  pw.Text('NOTE : 100% ADVANCE PAYMENT', style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                                  pw.Text('NOTE : DELIVERY : IN A WEEK', style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                                  pw.Text('NOTE : PAYMENT METHOD : IMPS / CHEQUE / CASH', style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                                  pw.Text('NOTE : GST - EXTRA AND AS MENTIONED', style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                                  pw.Text('OTHER CHARG - EXTRA', style: pw.TextStyle(color: PdfColor.fromHex('#EF4444'), fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                                  pw.Text('FREIGHT - EXTRA', style: pw.TextStyle(color: PdfColor.fromHex('#EF4444'), fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                                ];
                              }
                              return rawTerms.map((term) {
                                final cleanText = term.text
                                    .replaceFirst(RegExp(r'^\d+\.\s*'), '')
                                    .replaceFirst(RegExp(r'^NOTE\s*:\s*', caseSensitive: false), '')
                                    .trim();
                                final display = term.hasPrefix ? 'NOTE : $cleanText' : cleanText;
                                final colorHex = term.color.trim().toLowerCase();
                                final pdfColor = colorHex == '#ef4444'
                                    ? PdfColor.fromHex('#EF4444')
                                    : ((colorHex == '#e5a93c' || colorHex == '#fbbf24')
                                        ? PdfColor.fromHex('#E5A93C')
                                        : PdfColors.white);
                                return pw.Padding(
                                  padding: BankAccount.isBankTerm(term)
                                      ? const pw.EdgeInsets.only(top: 3)
                                      : pw.EdgeInsets.zero,
                                  child: pw.Text(
                                    display,
                                    style: pw.TextStyle(color: pdfColor, fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                                  ),
                                );
                              }).toList();
                            })(),
                          ),
                        ),

                        // Right Signatures
                        pw.Expanded(
                          flex: 38,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.end,
                            children: [
                              if (quotation.rateGivenBy != null && quotation.rateGivenBy!.isNotEmpty) ...[
                                pw.Text(
                                  quotation.rateGivenByLabel.trim().isNotEmpty
                                      ? quotation.rateGivenByLabel.trim().toUpperCase()
                                      : 'RATE GIVEN BY:',
                                  style: const pw.TextStyle(color: PdfColors.grey400, fontSize: 6.5),
                                ),
                                pw.Text(
                                  quotation.rateGivenByPhone != null && quotation.rateGivenByPhone!.trim().isNotEmpty
                                      ? '${quotation.rateGivenBy!.trim()} (Mob: ${quotation.rateGivenByPhone!.trim()})'
                                      : quotation.rateGivenBy!.trim(),
                                  style: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                                ),
                                pw.SizedBox(height: 2),
                              ],
                              if (quotation.preparedBy != null && quotation.preparedBy!.isNotEmpty) ...[
                                pw.Text('$docTitle PREPARED BY:', style: const pw.TextStyle(color: PdfColors.grey400, fontSize: 6.5)),
                                pw.Text(
                                  quotation.preparedByPhone != null && quotation.preparedByPhone!.trim().isNotEmpty
                                      ? '${quotation.preparedBy!.trim()} (Mob: ${quotation.preparedByPhone!.trim()})'
                                      : quotation.preparedBy!.trim(),
                                  style: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                                ),
                                pw.SizedBox(height: 6),
                              ],
                              pw.Text('FOR HOTEL WORLD', style: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                              pw.SizedBox(height: 1),
                              pw.Text('(Authorized Signatory)', style: const pw.TextStyle(color: PdfColors.grey300, fontSize: 7)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildTh(String text, {pw.TextAlign align = pw.TextAlign.center}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
      alignment: align == pw.TextAlign.center
          ? pw.Alignment.center
          : (align == pw.TextAlign.right ? pw.Alignment.centerRight : pw.Alignment.centerLeft),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
        textAlign: align,
      ),
    );
  }

  /// Print directly
  static Future<void> printQuotation({
    required Quotation quotation,
    required CompanySettings settings,
  }) async {
    final pdfBytes = await generateQuotationPdf(quotation: quotation, settings: settings);
    await Printing.layoutPdf(
      onLayout: (format) async => pdfBytes,
      name: '${quotation.quotationNumber.replaceAll(RegExp(r'[/\\:]'), '_')}.pdf',
    );
  }

  /// Share PDF via WhatsApp or email
  static Future<void> shareQuotationPdf({
    required Quotation quotation,
    required CompanySettings settings,
  }) async {
    final pdfBytes = await generateQuotationPdf(quotation: quotation, settings: settings);
    final output = await getTemporaryDirectory();
    final cleanNum = quotation.quotationNumber.replaceAll(RegExp(r'[/\\:]'), '_');
    final file = File('${output.path}/Quotation_$cleanNum.pdf');
    await file.writeAsBytes(pdfBytes);

    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/pdf')],
      text: 'Quotation ${quotation.quotationNumber} from Hotel World for ${quotation.customerName}',
      subject: 'Quotation ${quotation.quotationNumber} - Hotel World',
    );
  }
}

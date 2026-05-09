import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PdfService {
  // Helper to handle dynamic types from Firestore and prevent zero values
  static double _asDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  // ==========================================
  // 1. DETAILED DAILY SALES REPORT (WRAPPER)
  // ==========================================
  static Future<void> generateApprovedReport(DateTime date, List<QueryDocumentSnapshot> orders) async {
    final String dateStr = DateFormat('dd-MM-yyyy').format(date);
    return _generateDetailedDocument(
      orders: orders,
      title: "Daily Sales Report",
      subTitle: "Approved Orders Summary - $dateStr",
      fileName: 'Approved_Report_$dateStr',
    );
  }

  // ==========================================
  // 2. UNIFIED SUMMARY REPORT / DISPATCH LIST
  // ==========================================
  static Future<void> generateOrderReport(List<QueryDocumentSnapshot> orders, {bool includeStatus = false}) async {
    final String dateStr = DateFormat('dd-MM-yyyy').format(DateTime.now());
    return _generateDetailedDocument(
      orders: orders,
      title: includeStatus ? "Dispatch List (Active Orders)" : "Daily Order Summary",
      subTitle: "Consolidated Itemized Breakdown",
      fileName: includeStatus ? 'Dispatch_List_$dateStr' : 'Order_Summary_$dateStr',
      showStatus: includeStatus,
    );
  }

  // ==========================================
  // 3. CORE DOCUMENT ENGINE (PRIVATE)
  // ==========================================
  static Future<void> _generateDetailedDocument({
    required List<QueryDocumentSnapshot> orders,
    required String title,
    required String subTitle,
    required String fileName,
    bool showStatus = false,
  }) async {
    final pdf = pw.Document();
    double grandTotalValue = 0;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text('Page ${context.pageNumber} of ${context.pagesCount}',
              style: const pw.TextStyle(color: PdfColors.grey, fontSize: 8)),
        ),
        build: (context) => [
          // --- HEADER SECTION ---
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(title,
                      style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900)),
                  pw.Text(subTitle, style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 10)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text("Generated: ${DateFormat('dd-MM-yyyy').format(DateTime.now())}",
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                  pw.Text("${DateFormat('hh:mm a').format(DateTime.now())}",
                      style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 25),

          // --- ORDER ENTRIES ---
          ...orders.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final items = (data['items'] as Map? ?? {});

            final Timestamp? ts = data['orderDate'] ?? data['createdAt'];
            final String timeStr = ts != null ? DateFormat('hh:mm a').format(ts.toDate()) : '--:--';

            // Financial Data - Checking for both key types
            final double subTotal = _asDouble(data['subTotal'] ?? data['totalAmount']);
            final double gstAmount = _asDouble(data['gstAmount']);
            final String gstPercentStr = data['gstPercent'] != null ? "${data['gstPercent']}%" : "0%";
            final double orderTotal = _asDouble(data['totalAmount']);

            grandTotalValue += orderTotal;

            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Header Bar (Customer, Salesman, Status)
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: const pw.BoxDecoration(
                      color: PdfColors.grey100,
                      border: pw.Border(left: pw.BorderSide(color: PdfColors.indigo, width: 3))),
                  child: pw.Row(
                    children: [
                      pw.Expanded(
                        child: pw.RichText(
                            text: pw.TextSpan(children: [
                          const pw.TextSpan(text: "Customer: ", style: pw.TextStyle(color: PdfColors.grey700, fontSize: 9)),
                          pw.TextSpan(
                              text: data['distributorName'] ?? 'N/A',
                              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                        ])),
                      ),
                      if (showStatus)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(right: 10),
                          child: pw.Text(data['status']?.toString().toUpperCase() ?? '',
                              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo)),
                        ),
                      pw.Text("Staff: ${data['salesmanName'] ?? 'Distributor'}", style: const pw.TextStyle(fontSize: 9)),
                      pw.SizedBox(width: 10),
                      pw.Text(timeStr, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                    ],
                  ),
                ),

                // Items Table 
                pw.TableHelper.fromTextArray(
                  headers: ['Product Details', 'Price/Unit', 'Qty', 'Taxable', 'Total'],
                  headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo700),
                  cellHeight: 18,
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  columnWidths: {
                    0: const pw.FlexColumnWidth(3),
                    1: const pw.FlexColumnWidth(1),
                    2: const pw.FlexColumnWidth(0.8),
                    3: const pw.FlexColumnWidth(0.7),
                    4: const pw.FlexColumnWidth(1),
                  },
                  data: items.values.map((item) {
                    // FIX: Looking for 'subtotal' (Salesman) or 'total' (Distributor)
                    final double sub = _asDouble(item['subtotal'] ?? item['total']);
                    
                    // Explicitly check boolean true to safely determine YES/NO
                    final bool isTaxed = (item['isGstApplied'] == true);

                    return [
                      item['name'] ?? '',
                      "Rs. ${item['price']}",
                      "${item['qty']} ${item['unit'] ?? ''}",
                      isTaxed ? "YES" : "NO", // Correctly shows YES/NO based on flag
                      "Rs. ${sub.toStringAsFixed(2)}"
                    ];
                  }).toList(),
                ),

                // Order-Specific Financial Summary
                pw.Container(
                  padding: const pw.EdgeInsets.only(top: 4, bottom: 20, right: 8),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.end,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          _buildSummaryRow("Subtotal:", "Rs. ${subTotal.toStringAsFixed(2)}", false),
                          _buildSummaryRow("GST ($gstPercentStr on selected):", "Rs. ${gstAmount.toStringAsFixed(2)}", false),
                          pw.SizedBox(height: 2),
                          _buildSummaryRow("Order Total:", "Rs. ${orderTotal.toStringAsFixed(2)}", true),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          }).toList(),

          pw.Divider(thickness: 1, color: PdfColors.indigo),

          // --- GRAND TOTAL FOOTER ---
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: const pw.BoxDecoration(color: PdfColors.indigo50),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text("TOTAL CONSOLIDATED SALES",
                    style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo)),
                pw.Text(
                  "Rs. ${grandTotalValue.toStringAsFixed(2)}",
                  style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(
      name: fileName,
      onLayout: (format) => pdf.save(),
    );
  }

  // ==========================================
  // 4. HELPERS
  // ==========================================
  static pw.Widget _buildSummaryRow(String label, String value, bool isBold) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 9, color: isBold ? PdfColors.indigo900 : PdfColors.grey700)),
          pw.SizedBox(width: 20),
          pw.SizedBox(
            width: 80,
            child: pw.Text(value,
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                  fontSize: isBold ? 11 : 9,
                  fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  color: isBold ? PdfColors.indigo900 : PdfColors.black,
                )),
          ),
        ],
      ),
    );
  }
}
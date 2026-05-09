import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:price_list_app/services/firestore_service.dart';
import 'package:price_list_app/services/pdf_service.dart';

class OrderManagementTab extends StatefulWidget {
  const OrderManagementTab({super.key});

  @override
  State<OrderManagementTab> createState() => _OrderManagementTabState();
}

class _OrderManagementTabState extends State<OrderManagementTab> with SingleTickerProviderStateMixin {
  DateTime selectedDate = DateTime.now();
  final FirestoreService _db = FirestoreService();
  late TabController _tabController;
  
  List<QueryDocumentSnapshot> _currentDailyDocs = [];
  List<QueryDocumentSnapshot> _currentQueueDocs = [];

  final List<String> _orderStatuses = [
    'Processing', 'Approved', 'Packed', 'Shipped', 'Delivered', 'Rejected'
  ];

  final List<int> _gstOptions = [0, 3, 5, 12, 18];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
  }

  // --- HELPERS ---

  double _asDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  double _calculateOrderSubtotal(Map<dynamic, dynamic> items) {
    double subtotal = 0;
    items.forEach((key, value) {
      subtotal += _asDouble(value['subtotal'] ?? value['total']);
    });
    return subtotal;
  }

  // NEW: Calculates GST only for items where isGstApplied is true
  double _calculateSelectedGstAmount(Map<dynamic, dynamic> items, int gstPercent) {
    double taxableAmount = 0;
    items.forEach((key, value) {
      if (value['isGstApplied'] == true) {
        taxableAmount += _asDouble(value['subtotal'] ?? value['total']);
      }
    });
    return taxableAmount * (gstPercent / 100);
  }

  // NEW: Updates a single item's tax status and refreshes the order total
  void _toggleItemGst(String orderId, String itemKey, Map items, int gstPercent) {
    bool currentStatus = items[itemKey]['isGstApplied'] ?? false;
    items[itemKey]['isGstApplied'] = !currentStatus;

    double subTotal = _calculateOrderSubtotal(items);
    double gstAmount = _calculateSelectedGstAmount(items, gstPercent);
    double totalAmount = subTotal + gstAmount;

    _db.updateDocument('orders', orderId, {
      'items': items,
      'gstAmount': gstAmount,
      'totalAmount': totalAmount,
    });
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved': return Colors.green;
      case 'packed': return Colors.teal;
      case 'shipped': return Colors.blue;
      case 'delivered': return Colors.indigo;
      case 'rejected': return Colors.red;
      default: return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isMobile = MediaQuery.of(context).size.width < 1100;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: Padding(
        padding: EdgeInsets.all(isMobile ? 12.0 : 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(isMobile),
            const SizedBox(height: 20),
            _buildTabs(),
            const SizedBox(height: 20),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildOrderStream(_db.getOrdersByDate(selectedDate), isMobile, "No orders for this date", isDaily: true),
                  _buildOrderStream(_db.getActiveOrders(), isMobile, "No active orders in queue", isDaily: false),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabs() {
    return Container(
      height: 50,
      decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(12)),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(color: Colors.indigo[700], borderRadius: BorderRadius.circular(10)),
        labelColor: Colors.white,
        unselectedLabelColor: Colors.grey[600],
        tabs: const [Tab(text: "Daily View"), Tab(text: "Active Queue")],
      ),
    );
  }

  Widget _buildOrderStream(Stream<QuerySnapshot> stream, bool isMobile, String emptyMsg, {required bool isDaily}) {
    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        
        final docs = snap.data?.docs ?? [];
        if (isDaily) _currentDailyDocs = docs; else _currentQueueDocs = docs;

        if (docs.isEmpty) return _buildEmptyState(emptyMsg);

        return Column(
          children: [
            _buildTopStats(docs, isMobile),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, index) => _buildOrderTile(docs[index], isMobile),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOrderTile(QueryDocumentSnapshot doc, bool isMobile) {
    final data = doc.data() as Map<String, dynamic>;
    final String status = (data['status'] ?? 'Processing').toString();
    final Map items = Map.from(data['items'] as Map? ?? {});
    
    final double subTotal = _calculateOrderSubtotal(items);
    final int currentGst = (data['gstPercent'] ?? 0).toInt();
    final double totalAmount = _asDouble(data['totalAmount']);
    final bool isOtpRequired = data['isOtpRequired'] ?? true;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)),
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        leading: Icon(Icons.circle, color: _getStatusColor(status), size: 12),
        title: Text(data['distributorName'] ?? 'N/A', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          "₹${totalAmount.toStringAsFixed(2)} • ${status.toUpperCase()} • ${data['salesmanName'] ?? 'Distributor'}",
          style: const TextStyle(fontSize: 12)
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("ORDERED VARIANTS (Toggle Tax)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.indigo)),
                const Divider(),
                ...items.entries.map((entry) {
                  final itemKey = entry.key;
                  final item = entry.value;
                  double itemSub = _asDouble(item['subtotal'] ?? item['total']);
                  bool isTaxed = item['isGstApplied'] ?? false;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Checkbox(
                          value: isTaxed, 
                          onChanged: (_) => _toggleItemGst(doc.id, itemKey, items, currentGst),
                          activeColor: Colors.indigo,
                        ),
                        Expanded(child: Text("${item['name']}", style: const TextStyle(fontSize: 13))),
                        Text("${item['qty']} x ₹${item['price']}", style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                        const SizedBox(width: 15),
                        Text("₹${itemSub.toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 20),
                const Text("BILLING & CONTROLS", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.indigo)),
                const Divider(),
                _mobileMoneyRow("Subtotal (Base)", "₹${subTotal.toStringAsFixed(2)}"),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("GST Rate (Applied to selected)", style: TextStyle(fontSize: 13, color: Colors.grey[600])),
                    _buildGstPicker(doc.id, items, currentGst),
                  ],
                ),
                _mobileMoneyRow("Grand Total", "₹${totalAmount.toStringAsFixed(2)}", isBold: true),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("OTP Verification Required", style: TextStyle(fontSize: 13)),
                    _buildOtpToggle(doc.id, isOtpRequired),
                  ],
                ),
                const SizedBox(height: 20),
                const Text("UPDATE STATUS", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 8),
                _buildStatusPicker(doc.id, status),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildHeader(bool isMobile) {
    final bool isDailyTab = _tabController.index == 0;
    return Wrap(
      spacing: 16, runSpacing: 16,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.indigo.shade700, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.analytics_outlined, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 16),
            Text("Order Management", style: TextStyle(fontSize: isMobile ? 22 : 28, fontWeight: FontWeight.bold, color: Colors.indigo[900])),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isDailyTab) _dateSelector(isMobile),
            const SizedBox(width: 12),
            _buildActionButtons(isMobile),
          ],
        ),
      ],
    );
  }

  Widget _dateSelector(bool isMobile) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: Colors.indigo.shade100)),
      ),
      icon: Icon(Icons.calendar_today_rounded, size: 18, color: Colors.indigo[700]),
      label: Text(DateFormat('dd MMM yyyy').format(selectedDate), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
      onPressed: () async {
        final date = await showDatePicker(context: context, initialDate: selectedDate, firstDate: DateTime(2024), lastDate: DateTime.now().add(const Duration(days: 365)));
        if (date != null) setState(() => selectedDate = date);
      },
    );
  }

  Widget _buildActionButtons(bool isMobile) {
    final bool isDailyTab = _tabController.index == 0;
    final docsToPrint = isDailyTab ? _currentDailyDocs : _currentQueueDocs;
    final approvedDocs = docsToPrint.where((d) => d['status'].toString().toLowerCase() == 'approved').toList();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ElevatedButton.icon(
          onPressed: docsToPrint.isEmpty ? null : () => PdfService.generateOrderReport(docsToPrint, includeStatus: true),
          icon: const Icon(Icons.summarize_outlined),
          label: Text(isMobile ? "Summ." : (isDailyTab ? "Daily Summary" : "Queue Summary")),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.indigo[600], foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        if (approvedDocs.isNotEmpty) ...[
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: () => PdfService.generateApprovedReport(selectedDate, approvedDocs),
            icon: const Icon(Icons.picture_as_pdf_rounded),
            label: Text(isMobile ? "PDF" : "Approved Details"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green[600], foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ]
      ],
    );
  }

  Widget _buildTopStats(List<QueryDocumentSnapshot> docs, bool isMobile) {
    double totalValue = docs.fold(0.0, (sum, doc) => sum + _asDouble(doc['totalAmount']));
    int pending = docs.where((d) => (d['status']?.toString().toLowerCase() ?? 'processing') == 'processing').length;

    return Row(
      children: [
        _statCard("Orders", docs.length.toString(), Icons.shopping_bag_outlined, Colors.blue, isMobile),
        const SizedBox(width: 12),
        _statCard("Pending", pending.toString(), Icons.hourglass_empty_rounded, Colors.orange, isMobile),
        const SizedBox(width: 12),
        _statCard("Value", "₹${totalValue.toStringAsFixed(0)}", Icons.payments_outlined, Colors.green, isMobile),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color, bool isMobile) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 8),
            Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
            Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildGstPicker(String orderId, Map items, int currentGst) {
    return PopupMenuButton<int>(
      onSelected: (int newGstPercent) {
        double subTotal = _calculateOrderSubtotal(items);
        double newGstAmount = _calculateSelectedGstAmount(items, newGstPercent);
        double newTotal = subTotal + newGstAmount;
        _db.updateOrderGst(orderId, newGstPercent, newGstAmount, newTotal);
      },
      itemBuilder: (context) => _gstOptions.map((val) => PopupMenuItem<int>(value: val, child: Text("$val% GST"))).toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.teal.withOpacity(0.05), borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.teal.withOpacity(0.1))),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("$currentGst%", style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.teal)),
            const Icon(Icons.arrow_drop_down, size: 14, color: Colors.teal),
          ],
        ),
      ),
    );
  }

  Widget _buildOtpToggle(String orderId, bool currentVal) {
    return Switch(
      value: currentVal,
      activeColor: Colors.indigo,
      onChanged: (newVal) => _db.updateDocument('orders', orderId, {'isOtpRequired': newVal}),
    );
  }

  Widget _mobileMoneyRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: isBold ? Colors.black : Colors.grey[600])),
          Text(value, style: TextStyle(fontSize: 14, fontWeight: isBold ? FontWeight.bold : FontWeight.normal, color: isBold ? Colors.indigo : Colors.black)),
        ],
      ),
    );
  }

  Widget _buildStatusPicker(String orderId, String currentStatus) {
    return PopupMenuButton<String>(
      onSelected: (newStatus) => _db.updateOrderStatus(orderId, newStatus),
      itemBuilder: (context) => _orderStatuses.map((status) => PopupMenuItem<String>(
        value: status,
        child: Row(
          children: [
            Icon(Icons.circle, color: _getStatusColor(status), size: 10),
            const SizedBox(width: 10),
            Text(status, style: const TextStyle(fontSize: 13)),
          ],
        ),
      )).toList(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: _getStatusColor(currentStatus), borderRadius: BorderRadius.circular(8)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(currentStatus.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
            const SizedBox(width: 8),
            const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String msg) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_rounded, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(msg, style: TextStyle(color: Colors.grey[500], fontSize: 16)),
        ],
      ),
    );
  }
}
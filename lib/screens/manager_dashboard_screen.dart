import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'dart:math'; 
import 'package:price_list_app/services/firestore_service.dart';
import 'package:price_list_app/screens/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ManagerDashboardScreen extends StatefulWidget {
  final String managerId;
  final String managerName;

  const ManagerDashboardScreen({
    super.key, 
    required this.managerId, 
    required this.managerName
  });

  @override
  State<ManagerDashboardScreen> createState() => _ManagerDashboardScreenState();
}

class _ManagerDashboardScreenState extends State<ManagerDashboardScreen> {
  final FirestoreService _db = FirestoreService();

  Future<void> _handleLogout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Colors.grey[100],
        appBar: AppBar(
          backgroundColor: Colors.indigo[900],
          foregroundColor: Colors.white,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.managerName, style: const TextStyle(fontSize: 16)),
              const Text("Manager Dashboard • Dispatch Control", 
                  style: TextStyle(fontSize: 10, color: Colors.white70)),
            ],
          ),
          actions: [
            IconButton(icon: const Icon(Icons.logout), onPressed: _handleLogout),
          ],
          bottom: const TabBar(
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            tabs: [
              Tab(text: "TO PACK", icon: Icon(Icons.inventory_2)),
              Tab(text: "TO SHIP", icon: Icon(Icons.local_shipping)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            OrderListTab(filterStatus: 'approved', db: _db),
            OrderListTab(filterStatus: 'packed', db: _db),
          ],
        ),
      ),
    );
  }
}

class OrderListTab extends StatefulWidget {
  final String filterStatus;
  final FirestoreService db;

  const OrderListTab({
    super.key, 
    required this.filterStatus, 
    required this.db
  });

  @override
  State<OrderListTab> createState() => _OrderListTabState();
}

class _OrderListTabState extends State<OrderListTab> with AutomaticKeepAliveClientMixin {
  late Stream<QuerySnapshot> _tabStream;

  @override
  bool get wantKeepAlive => true; 

  @override
  void initState() {
    super.initState();
    _initTabStream();
  }

  void _initTabStream() {
    final DateTime sevenDaysAgo = DateTime.now().subtract(const Duration(days: 7));
    _tabStream = FirebaseFirestore.instance
        .collection('orders')
        .where('orderDate', isGreaterThanOrEqualTo: Timestamp.fromDate(sevenDaysAgo))
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  // --- UPDATED: DRIVER SELECTION WITH TOGGLE ---
  void _showDriverSelectionDialog(String orderId) {
    bool isOtpRequired = true; // Local state for the toggle

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return StatefulBuilder( // Allows the toggle to update UI inside the BottomSheet
          builder: (BuildContext context, StateSetter setModalState) {
            return Container(
              padding: const EdgeInsets.all(20),
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text("Dispatch Order", 
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.indigo)),
                      IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                    ],
                  ),
                  
                  // NEW: Toggle Button for Code Requirement
                  SwitchListTile(
                    title: const Text("Require Delivery Code", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(isOtpRequired ? "Driver must enter OTP" : "Direct delivery enabled", style: const TextStyle(fontSize: 12)),
                    value: isOtpRequired,
                    activeColor: Colors.indigo[900],
                    onChanged: (bool value) {
                      setModalState(() {
                        isOtpRequired = value;
                      });
                    },
                  ),
                  
                  const Divider(),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8.0),
                    child: Text("Select Online Driver:", style: TextStyle(color: Colors.grey, fontSize: 13)),
                  ),

                  Flexible(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('distributors') 
                          .where('role', isEqualTo: 'driver')
                          .where('isOnline', isEqualTo: true)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final drivers = snapshot.data?.docs ?? [];

                        if (drivers.isEmpty) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(20.0),
                              child: Text("No drivers are currently online."),
                            ),
                          );
                        }

                        return ListView.builder(
                          shrinkWrap: true,
                          itemCount: drivers.length,
                          itemBuilder: (context, index) {
                            final driver = drivers[index];
                            return ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.person)),
                              title: Text(driver['name'] ?? 'Unknown Driver'),
                              trailing: const Icon(Icons.local_shipping, color: Colors.blue),
                              onTap: () => _assignDriver(orderId, driver.id, driver['name'], isOtpRequired),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _assignDriver(String orderId, String driverId, String driverName, bool otpRequired) async {
    // 1. Generate OTP (Always generate one just in case, even if not required)
    final String otp = (Random().nextInt(9000) + 1000).toString();

    // 2. Update Firestore with Driver Info and the Toggle Status
    await widget.db.updateDocument('orders', orderId, {
      'status': 'Shipped',
      'deliveryDriverId': driverId,
      'deliveryDriverName': driverName,
      'deliveryOtp': otp,
      'isOtpRequired': otpRequired, // The new toggle field
      'shippedAt': FieldValue.serverTimestamp(),
    });

    if (mounted) {
      Navigator.pop(context); 
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(otpRequired 
            ? 'Order Shipped with OTP: $otp' 
            : 'Order Shipped (Direct Delivery)'),
          backgroundColor: Colors.indigo,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); 
    
    return StreamBuilder<QuerySnapshot>(
      stream: _tabStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text("Data Error"));
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allOrders = snapshot.data?.docs ?? [];
        final filteredOrders = allOrders.where((doc) {
          final status = (doc['status'] ?? '').toString().toLowerCase();
          return status == widget.filterStatus;
        }).toList();

        if (filteredOrders.isEmpty) {
          return Center(child: Text("No orders to ${widget.filterStatus}."));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: filteredOrders.length,
          itemBuilder: (context, index) => _buildOrderCard(filteredOrders[index]),
        );
      },
    );
  }

  Widget _buildOrderCard(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final String status = (data['status'] ?? 'Approved').toString();
    final timestamp = data['orderDate'] as Timestamp?;
    final items = data['items'] as Map<String, dynamic>? ?? {};

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        title: Text(data['distributorName'] ?? 'Unknown Shop', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(timestamp != null ? DateFormat('dd MMM, hh:mm a').format(timestamp.toDate()) : "Date N/A"),
        trailing: _buildActionButton(doc.id, status),
        children: [
          ...items.values.map((item) => ListTile(
            dense: true,
            title: Text(item['name'] ?? "Item"),
            trailing: Text("${item['qty']} ${item['unit']}", style: const TextStyle(fontWeight: FontWeight.bold)),
          )),
        ],
      ),
    );
  }

  Widget _buildActionButton(String orderId, String status) {
    String currentStatus = status.toLowerCase();

    if (currentStatus == 'approved') {
      return ElevatedButton(
        onPressed: () => widget.db.updateOrderStatus(orderId, 'Packed'),
        style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[700], foregroundColor: Colors.white),
        child: const Text("PACK"),
      );
    } else if (currentStatus == 'packed') {
      return ElevatedButton(
        onPressed: () => _showDriverSelectionDialog(orderId), 
        style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[700], foregroundColor: Colors.white),
        child: const Text("SHIP"),
      );
    }
    return const SizedBox.shrink();
  }
}
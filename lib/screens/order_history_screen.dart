import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:price_list_app/services/firestore_service.dart';

class OrderHistoryScreen extends StatelessWidget {
  final String distributorId;
  final FirestoreService _db = FirestoreService();

  OrderHistoryScreen({super.key, required this.distributorId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text("My Order History"),
        backgroundColor: Colors.indigo[900],
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        // Fetches orders for this distributor, sorted by newest first
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('distributorId', isEqualTo: distributorId)
            .orderBy('orderDate', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.assignment_late_outlined, size: 80, color: Colors.grey[300]),
                  const SizedBox(height: 16),
                  const Text("No orders found", style: TextStyle(color: Colors.grey, fontSize: 16)),
                ],
              ),
            );
          }

          final orders = snapshot.data!.docs.where((doc) {
            final order = doc.data() as Map<String, dynamic>;
            return _db.isOrderVisibleAfterDelivery(order);
          }).toList();

          if (orders.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.assignment_late_outlined, size: 80, color: Colors.grey[300]),
                  const SizedBox(height: 16),
                  const Text("No visible orders found", style: TextStyle(color: Colors.grey, fontSize: 16)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: orders.length,
            itemBuilder: (context, index) {
              final order = orders[index].data() as Map<String, dynamic>;
              final String status = order['status'] ?? 'Processing';
              final double total = (order['totalAmount'] ?? 0.0).toDouble();
              
              // Formatting Date
              DateTime date = DateTime.now();
              if (order['orderDate'] != null) {
                date = (order['orderDate'] as Timestamp).toDate();
              }

              final Map<String, dynamic> items = order['items'] as Map<String, dynamic>? ?? {};

              return Card(
                elevation: 1,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: ExpansionTile(
                  leading: _getStatusIcon(status),
                  title: Text(
                    "₹${total.toStringAsFixed(2)}",
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  subtitle: Text(DateFormat('dd MMM yyyy • hh:mm a').format(date)),
                  trailing: _getStatusBadge(status),
                  children: [
                    const Divider(height: 1),
                    Container(
                      color: Colors.grey[50],
                      child: Column(
                        children: items.values.map((item) {
                          return ListTile(
                            dense: true,
                            title: Text(item['name'] ?? "Product", style: const TextStyle(fontWeight: FontWeight.bold)),
                            // Displays total pieces/units for inventory clarity
                            subtitle: Text("Total Units: ${item['totalUnits'] ?? 0}"),
                            trailing: Text("₹${(item['subtotal'] ?? 0.0).toStringAsFixed(2)}"),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // --- UI HELPERS ---

  Widget _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'approved': return const Icon(Icons.check_circle, color: Colors.green);
      case 'rejected': return const Icon(Icons.cancel, color: Colors.red);
      default: return const Icon(Icons.access_time_filled, color: Colors.orange);
    }
  }

  Widget _getStatusBadge(String status) {
    Color color;
    switch (status.toLowerCase()) {
      case 'approved': color = Colors.green; break;
      case 'rejected': color = Colors.red; break;
      default: 
        color = Colors.orange[800]!;
        status = "Processing";
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
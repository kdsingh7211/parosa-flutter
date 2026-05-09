import 'package:flutter/material.dart';
import 'package:price_list_app/widgets/product_management_tab.dart';
import 'package:price_list_app/widgets/user_management_tab.dart';
import 'package:price_list_app/widgets/order_management_tab.dart'; 
import 'package:price_list_app/widgets/admin_analytics_view.dart';
import 'package:price_list_app/widgets/kyc_management_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:price_list_app/screens/login_screen.dart';
import 'package:price_list_app/services/firestore_service.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  bool _isCleaning = false;

  /// Handles maintenance of the Parent-Variant structure
  Future<void> _handleDatabaseCleanup() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 10),
            Text('System Maintenance'),
          ],
        ),
        content: const Text(
          'This will perform two actions:\n\n'
          '1. Remove deleted Product IDs from Salesmen permissions.\n'
          '2. Ensure all variants are correctly linked to existing products.\n\n'
          'Continue?'
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange[800], 
              foregroundColor: Colors.white
            ),
            child: const Text('Run Cleanup'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    setState(() => _isCleaning = true);

    try {
      await _firestoreService.runGlobalDatabaseCleanup();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cleanup Complete! Data is now synchronized.'), 
            backgroundColor: Colors.green
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isCleaning = false);
    }
  }

  /// Ensures the dashboard looks professional on Laptops and Tablets
  Widget _laptopResponsiveWrapper(Widget child) {
    return Container(
      color: Colors.grey[100], 
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 1000), 
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 20,
                offset: const Offset(0, 4),
              )
            ],
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5, 
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin Control Panel', style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.indigo[900], 
          foregroundColor: Colors.white,
          elevation: 4,
          actions: [
            _isCleaning
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: SizedBox(
                        width: 20, 
                        height: 20, 
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)
                      ),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.cleaning_services_rounded),
                    tooltip: 'Optimize Database',
                    onPressed: _handleDatabaseCleanup,
                  ),
            IconButton(
              icon: const Icon(Icons.logout_rounded),
              tooltip: 'Logout',
              onPressed: _showLogoutConfirm,
            ),
          ],
          bottom: const TabBar(
            /// --- SCROLLABLE SETTINGS ---
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: EdgeInsets.symmetric(horizontal: 24), // Adds comfortable spacing between tabs
            /// ---------------------------
            tabs: [
              Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Catalog'),
              Tab(icon: Icon(Icons.badge_outlined), text: 'Users'),
              Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Orders'),
              Tab(icon: Icon(Icons.verified_user_outlined), text: 'KYC'),
              Tab(icon: Icon(Icons.analytics_outlined), text: 'Tracking'), 
            ],
            labelColor: Colors.amber, 
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.amber,
            indicatorWeight: 3,
            labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ),
        body: _laptopResponsiveWrapper(
          const TabBarView(
            children: [
              ProductManagementTab(), 
              UserManagementTab(),
              OrderManagementTab(),
              KycManagementTab(),
              AdminAnalyticsView(), 
            ],
          ),
        ),
      ),
    );
  }

  void _showLogoutConfirm() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Are you sure you want to exit the admin panel?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.clear();
              if (mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (Route<dynamic> route) => false,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red, 
              foregroundColor: Colors.white
            ),
            child: const Text("Logout"),
          ),
        ],
      ),
    );
  }
}
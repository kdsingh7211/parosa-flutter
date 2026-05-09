import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:price_list_app/screens/admin_dashboard_screen.dart';
import 'package:price_list_app/screens/distributor_dashboard_screen.dart';
import 'package:price_list_app/screens/driver_dashboard_screen.dart';
import 'package:price_list_app/screens/kyc_form_screen.dart';
import 'package:price_list_app/screens/login_screen.dart';
import 'package:price_list_app/screens/manager_dashboard_screen.dart';
import 'package:price_list_app/screens/salesman_dashboard_screen.dart';
import 'package:price_list_app/services/firestore_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.delayed(const Duration(seconds: 2));

    if (!mounted) return;

    final String? userId = prefs.getString('userId');
    final String? userType = prefs.getString('userType');
    final String? userName = prefs.getString('userName');

    if (userId != null && userType != null && userType != 'admin') {
      try {
        await _firestoreService.logUserActivity(userId);
      } catch (e) {
        debugPrint('Background Analytics Error: $e');
      }
    }

    if (userId == null || userType == null) {
      _navigateTo(const LoginScreen());
      return;
    }

    if (userType == 'admin') {
      _navigateTo(const AdminDashboardScreen());
      return;
    }

    if (userType == 'salesman') {
      _navigateTo(SalesmanDashboardScreen(
        salesmanId: userId,
        salesmanName: userName ?? 'Sales Executive',
      ));
      return;
    }

    if (userType == 'manager') {
      _navigateTo(ManagerDashboardScreen(
        managerId: userId,
        managerName: userName ?? 'Manager',
      ));
      return;
    }

    if (userType == 'driver') {
      _navigateTo(DriverDashboardScreen(
        driverId: userId,
        driverName: userName ?? 'Driver',
      ));
      return;
    }

    if (userType == 'distributor') {
      try {
        final doc = await _db.collection('distributors').doc(userId).get();
        final data = doc.data() ?? {};
        final bool kycRequired = data['kycRequired'] == true;
        final String kycStatus = (data['kycStatus'] ?? 'not_required').toString().toLowerCase();
        final String name = (data['name'] ?? userName ?? 'Distributor').toString();

        if (kycRequired && kycStatus != 'approved') {
          _navigateTo(KycFormScreen(
            distributorId: userId,
            distributorName: name,
            submittedById: userId,
            submittedByName: name,
            submittedByRole: 'distributor',
            forceGate: true,
          ));
        } else {
          _navigateTo(DistributorDashboardScreen(
            distributorId: userId,
            distributorName: name,
          ));
        }
      } catch (e) {
        debugPrint('KYC gate error: $e');
        _navigateTo(DistributorDashboardScreen(
          distributorId: userId,
          distributorName: userName ?? 'Distributor',
        ));
      }
      return;
    }

    _navigateTo(const LoginScreen());
  }

  void _navigateTo(Widget screen) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.shopping_bag_outlined, size: 80, color: Colors.indigo),
            const SizedBox(height: 16),
            const Text(
              'Parosa',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.indigo,
                letterSpacing: 1.5,
              ),
            ),
            const Text(
              'Parosa ka Bharosa',
              style: TextStyle(fontSize: 14, color: Colors.grey, letterSpacing: 1.2),
            ),
            const SizedBox(height: 48),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.indigo),
            ),
          ],
        ),
      ),
    );
  }
}

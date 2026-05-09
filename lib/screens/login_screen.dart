import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:price_list_app/screens/admin_dashboard_screen.dart';
import 'package:price_list_app/screens/distributor_dashboard_screen.dart';
import 'package:price_list_app/screens/salesman_dashboard_screen.dart'; 
import 'package:price_list_app/screens/manager_dashboard_screen.dart';
import 'package:price_list_app/screens/driver_dashboard_screen.dart'; // ADDED: Driver Dashboard
import 'package:price_list_app/screens/kyc_form_screen.dart';
import 'package:price_list_app/services/firestore_service.dart';
import 'package:price_list_app/services/notification_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _codeController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final FirestoreService _firestoreService = FirestoreService();
  bool _isLoading = false;

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final String enteredCode = _codeController.text.trim();
    const String adminCode = '85209630'; 

    try {
      final prefs = await SharedPreferences.getInstance();

      // --- 1. ADMIN LOGIN ---
      if (enteredCode == adminCode) {
        await prefs.setString('userType', 'admin');
        await prefs.setString('userId', 'admin_root');
        await prefs.setString('userName', 'Administrator');

        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (ctx) => const AdminDashboardScreen()),
            (route) => false,
          );
        }
        return;
      }

      // --- 2. FETCH USER FROM FIRESTORE ---
      final querySnapshot = await _firestoreService.getDistributorByCode(enteredCode);

      if (querySnapshot.docs.isNotEmpty) {
        final userDoc = querySnapshot.docs.first;
        final data = userDoc.data() as Map<String, dynamic>;
        final userId = userDoc.id;
        final String role = (data['role'] ?? 'distributor').toString().toLowerCase();
        final String name = data['name'] ?? 'User';

        // --- 3. SESSION & ACTIVITY LOGGING ---
        final int newSessionToken = DateTime.now().millisecondsSinceEpoch;
        
        // Tracking Logic: Skip tracking for Manager. 
        // Drivers are tracked so Managers can see if they are active for delivery.
        if (role != 'manager') {
          await _firestoreService.updateDocument('distributors', userId, {
            'sessionToken': newSessionToken,
            'isOnline': true, 
          });
          await _firestoreService.logUserActivity(userId);
        } else {
          debugPrint("Manager login detected: Skipping activity tracking.");
        }

        // --- 4. PERSISTENCE (SAVE TO LOCAL STORAGE) ---
        await prefs.setString('userId', userId);
        await prefs.setString('userName', name);
        await prefs.setString('userType', role);
        await prefs.setInt('sessionToken', newSessionToken);

        // --- 5. NOTIFICATIONS ---
        try {
          final notificationService = NotificationService();
          await notificationService.init();
          await notificationService.saveTokenToDatabase(userId);
        } catch (e) {
          debugPrint("Notification Init Error: $e");
        }

        if (mounted) {
          // --- 6. ROLE-BASED NAVIGATION ---
          Widget nextScreen;
          if (role == 'manager') {
            nextScreen = ManagerDashboardScreen(
              managerId: userId, 
              managerName: name
            );
          } else if (role == 'salesman') {
            nextScreen = SalesmanDashboardScreen(
              salesmanId: userId, 
              salesmanName: name
            );
          } else if (role == 'driver') {
            // ADDED: Driver Navigation
            nextScreen = DriverDashboardScreen(
              driverId: userId, 
              driverName: name
            );
          } else {
            final bool kycRequired = data['kycRequired'] == true;
            final String kycStatus = (data['kycStatus'] ?? 'not_required').toString().toLowerCase();
            if (kycRequired && kycStatus != 'approved') {
              nextScreen = KycFormScreen(
                distributorId: userId,
                distributorName: name,
                submittedById: userId,
                submittedByName: name,
                submittedByRole: 'distributor',
                forceGate: true,
              );
            } else {
              nextScreen = DistributorDashboardScreen(
                distributorId: userId,
                distributorName: name,
              );
            }
          }

          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (ctx) => nextScreen),
            (route) => false,
          );
        }
      } else {
        _showErrorSnackBar('Invalid Access Code.');
      }
    } catch (e) {
      _showErrorSnackBar('Connection Error: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message), 
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 450),
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  )
                ],
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.shopping_bag_outlined, size: 80, color: Colors.indigo),
                    const SizedBox(height: 16),
                    const Text(
                      'Parosa',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 32, 
                        fontWeight: FontWeight.bold, 
                        color: Colors.indigo,
                        letterSpacing: 1.2
                      ),
                    ),
                    const Text(
                      'Parosa ka Bharosa',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: Colors.grey, letterSpacing: 1.2),
                    ),
                    const SizedBox(height: 40),
                    TextFormField(
                      controller: _codeController,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.text, 
                      obscureText: true,
                      style: const TextStyle(
                        fontSize: 20, 
                        fontWeight: FontWeight.bold, 
                        letterSpacing: 4 
                      ),
                      decoration: InputDecoration(
                        labelText: 'Access Code',
                        hintText: 'Enter your code',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        prefixIcon: const Icon(Icons.vpn_key_outlined),
                      ),
                      validator: (value) => (value == null || value.isEmpty) ? 'Enter code' : null,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 55,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigo[900],
                          foregroundColor: Colors.white,
                          elevation: 2,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _isLoading
                            ? const CircularProgressIndicator(color: Colors.white)
                            : const Text(
                                'Login to Dashboard', 
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Contact admin if you forgot your code',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    )
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
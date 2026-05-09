import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';

// Import your screens
import 'package:price_list_app/screens/login_screen.dart';
import 'package:price_list_app/screens/admin_dashboard_screen.dart';
import 'package:price_list_app/screens/salesman_dashboard_screen.dart';
import 'package:price_list_app/screens/distributor_dashboard_screen.dart';
import 'package:price_list_app/screens/manager_dashboard_screen.dart';
import 'package:price_list_app/screens/driver_dashboard_screen.dart'; // ADDED: Driver Screen

// Import the service for tracking
import 'package:price_list_app/services/firestore_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 1. Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 2. Load session data
  final prefs = await SharedPreferences.getInstance();
  final String? userId = prefs.getString('userId');
  final String? userType = prefs.getString('userType');
  final String? userName = prefs.getString('userName');

  final FirestoreService firestoreService = FirestoreService();

  // 3. Log Activity for Distributors, Salesmen, and Drivers (Managers skipped)
  if (userId != null && (userType == 'distributor' || userType == 'salesman' || userType == 'driver')) {
    await firestoreService.logUserActivity(userId);
  }

  // 4. Decide initial screen
  Widget initialScreen;

  if (userId == null || userType == null) {
    initialScreen = const LoginScreen();
  } else {
    switch (userType) {
      case 'admin':
        initialScreen = const AdminDashboardScreen();
        break;
      case 'salesman':
        initialScreen = SalesmanDashboardScreen(
          salesmanId: userId, 
          salesmanName: userName ?? "Sales Executive",
        );
        break;
      case 'manager': 
        initialScreen = ManagerDashboardScreen(
          managerId: userId,
          managerName: userName ?? "Manager",
        );
        break;
      case 'driver': // ADDED: Driver Case
        initialScreen = DriverDashboardScreen(
          driverId: userId,
          driverName: userName ?? "Driver",
        );
        break;
      case 'distributor':
        initialScreen = DistributorDashboardScreen(
          distributorId: userId,
          distributorName: userName ?? "Distributor",
        );
        break;
      default:
        initialScreen = const LoginScreen();
    }
  }

  runApp(MyApp(
    startScreen: initialScreen,
    userId: userId,
    userType: userType,
  ));
}

class MyApp extends StatefulWidget {
  final Widget startScreen;
  final String? userId;
  final String? userType;

  const MyApp({
    super.key, 
    required this.startScreen,
    this.userId,
    this.userType,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final FirestoreService _firestoreService = FirestoreService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setOnlineStatus(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _setOnlineStatus(bool isOnline) {
    // Drivers are included in status tracking so Managers can assign orders to "Online" drivers
    if (widget.userId != null && 
       (widget.userType == 'distributor' || widget.userType == 'salesman' || widget.userType == 'driver')) {
      _firestoreService.setUserOnlineStatus(widget.userId!, isOnline);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _setOnlineStatus(true);
      if (widget.userId != null && 
         (widget.userType == 'distributor' || widget.userType == 'salesman' || widget.userType == 'driver')) {
        _firestoreService.logUserActivity(widget.userId!);
      }
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _setOnlineStatus(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Parosa PricePoint',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          primary: Colors.indigo[900], 
        ),
        useMaterial3: true,
        
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey[200]!), 
          ),
          color: Colors.white,
        ),

        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: Colors.grey),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: Color(0xFFEEEEEE)),
          ),
        ),
        
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            backgroundColor: Colors.indigo[900],
            foregroundColor: Colors.white,
            textStyle: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
      home: widget.startScreen, 
    );
  }
}
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:price_list_app/services/firestore_service.dart';
import 'package:price_list_app/screens/login_screen.dart';

// --- MAIN DASHBOARD SCREEN ---
class DistributorDashboardScreen extends StatefulWidget {
  final String distributorId;
  final String distributorName;

  const DistributorDashboardScreen({
    super.key,
    required this.distributorId,
    required this.distributorName,
  });

  @override
  State<DistributorDashboardScreen> createState() => _DistributorDashboardScreenState();
}

class _DistributorDashboardScreenState extends State<DistributorDashboardScreen> {
  final FirestoreService _db = FirestoreService();
  final Map<String, TextEditingController> _controllers = {};
  final TextEditingController _searchController = TextEditingController();

  int _currentTabIndex = 0; 
  
  String? _selectedCategoryId;
  String? _selectedCategoryName;
  String? _selectedCategoryTerms;
  String? _selectedProductId;
  String? _selectedProductName;

  Map<String, Map<String, dynamic>> cart = {};
  List<String> _allowedVariantIds = [];
  Set<String> _unlockedCategoryIds = {}; 
  Set<String> _unlockedProductIds = {}; 
  
  String _contactNumber = "Admin";
  bool _isLoadingPermissions = true;
  String _searchQuery = "";
  DateTime? _lastSyncTime;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    _searchController.dispose();
    super.dispose();
  }

  // --- LOGOUT LOGIC ---
  Future<void> _handleLogout() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Are you sure you want to log out?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Cancel")),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text("Logout", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm != true) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await _db.setUserOnlineStatus(widget.distributorId, false);
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();

      if (!mounted) return;
      
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Logout Error: $e"), backgroundColor: Colors.red),
      );
    }
  }

  // --- DATA LOADING ---
  Future<void> _loadInitialData() async {
    if (!mounted) return;
    setState(() => _isLoadingPermissions = true);

    try {
      final doc = await FirebaseFirestore.instance
          .collection('distributors')
          .doc(widget.distributorId)
          .get();

      final settingsDoc = await _db.getAppSettings();

      if (mounted) {
        var data = doc.data();
        final Set<String> variantIds = data != null && data['visibleVariantIds'] != null
            ? Set<String>.from(data['visibleVariantIds'])
            : {};
        
        final publicVariants = await FirebaseFirestore.instance
            .collection('variants')
            .where('visibility', isEqualTo: 'public')
            .get();
        
        for (var v in publicVariants.docs) {
          variantIds.add(v.id);
        }

        _allowedVariantIds = variantIds.toList();
        
        final settingsData = settingsDoc.data() as Map<String, dynamic>?;
        _contactNumber = settingsData?['contactNumber'] ?? 'Admin';

        if (_allowedVariantIds.isNotEmpty) {
          final chunks = <List<String>>[];
          for (var i = 0; i < _allowedVariantIds.length; i += 30) {
            chunks.add(_allowedVariantIds.sublist(i, i + 30 > _allowedVariantIds.length ? _allowedVariantIds.length : i + 30));
          }

          final Set<String> catsToUnlock = {};
          final Set<String> prodsToUnlock = {};

          for (var chunk in chunks) {
            final variantsSnap = await FirebaseFirestore.instance
                .collection('variants')
                .where(FieldPath.documentId, whereIn: chunk)
                .get();
            
            for (var v in variantsSnap.docs) {
              final vData = v.data();
              final catId = vData['categoryId']?.toString();
              final prodId = vData['productId']?.toString();
              if (catId != null) catsToUnlock.add(catId);
              if (prodId != null) prodsToUnlock.add(prodId);
            }
          }
          _unlockedCategoryIds = catsToUnlock;
          _unlockedProductIds = prodsToUnlock;
        }

        setState(() {
          _lastSyncTime = DateTime.now();
          _isLoadingPermissions = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingPermissions = false);
    }
  }

  void _goBack() {
    setState(() {
      if (_selectedProductId != null) {
        _selectedProductId = null;
        _selectedProductName = null;
      } else if (_selectedCategoryId != null) {
        _selectedCategoryId = null;
        _selectedCategoryName = null;
        _selectedCategoryTerms = null;
      }
      _searchController.clear();
      _searchQuery = "";
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedCategoryId == null && _currentTabIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_currentTabIndex != 0) {
          setState(() => _currentTabIndex = 0);
        } else {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.grey[100],
        appBar: _buildAppBar(),
        body: IndexedStack(
          index: _currentTabIndex,
          children: [
            _buildShopTab(),
            OrderHistoryScreen(distributorId: widget.distributorId),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentTabIndex,
          onTap: (index) => setState(() => _currentTabIndex = index),
          selectedItemColor: Colors.indigo[900],
          unselectedItemColor: Colors.grey,
          type: BottomNavigationBarType.fixed,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.shopping_bag), label: "Shop"),
            BottomNavigationBarItem(icon: Icon(Icons.receipt_long), label: "My Orders"),
          ],
        ),
      ),
    );
  }

  Widget _buildShopTab() {
    return _isLoadingPermissions
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _loadInitialData,
            child: Column(
              children: [
                _buildSearchBar(),
                Expanded(child: _buildMainContent()),
                if (cart.isNotEmpty) _buildStickyFooter(),
              ],
            ),
          );
  }

  PreferredSizeWidget _buildAppBar() {
    String title = widget.distributorName;
    if (_currentTabIndex == 1) {
      title = "My Orders";
    } else {
      title = _selectedProductName ?? _selectedCategoryName ?? widget.distributorName;
    }

    return AppBar(
      elevation: 0,
      backgroundColor: Colors.indigo[900],
      foregroundColor: Colors.white,
      leading: (_selectedCategoryId != null && _currentTabIndex == 0)
          ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: _goBack)
          : const Icon(Icons.person_pin),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (_lastSyncTime != null && _currentTabIndex == 0)
            Text("Catalog Sync: ${DateFormat('hh:mm a').format(_lastSyncTime!)}",
                style: const TextStyle(fontSize: 10, color: Colors.white70)),
        ],
      ),
      actions: [
        if (cart.isNotEmpty && _currentTabIndex == 0)
          IconButton(
            icon: const Icon(Icons.delete_sweep, color: Colors.orangeAccent), 
            onPressed: _clearCart,
            tooltip: "Clear Cart",
          ),
        IconButton(
          icon: const Icon(Icons.logout), 
          onPressed: _handleLogout,
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      color: Colors.indigo[900],
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: "Search items...",
          hintStyle: const TextStyle(color: Colors.white54),
          prefixIcon: const Icon(Icons.search, color: Colors.white70),
          suffixIcon: _searchQuery.isNotEmpty 
              ? IconButton(icon: const Icon(Icons.clear, color: Colors.white), onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = "");
                })
              : null,
          filled: true,
          fillColor: Colors.white.withOpacity(0.15),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    if (_allowedVariantIds.isEmpty) return _buildNoPermissionView();
    if (_searchQuery.isNotEmpty) return _buildGlobalSearchResults();
    if (_selectedCategoryId == null) return _buildCategoryLevel();
    if (_selectedProductId == null) return _buildProductLevel();
    return _buildVariantLevel();
  }

  Widget _buildGlobalSearchResults() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('variants').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        
        final results = snapshot.data!.docs.where((v) {
          final data = v.data() as Map<String, dynamic>;
          final name = data['name'].toString().toLowerCase();
          return _allowedVariantIds.contains(v.id) && name.contains(_searchQuery);
        }).toList();

        results.sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));

        if (results.isEmpty) return const Center(child: Text("No items match your search."));
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: results.length,
          itemBuilder: (context, index) => _buildVariantCard(results[index]),
        );
      },
    );
  }

  Widget _buildCategoryLevel() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('categories').orderBy('name').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final cats = snapshot.data!.docs.toList();
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 16, mainAxisSpacing: 16, childAspectRatio: 1.0
          ),
          itemCount: cats.length,
          itemBuilder: (context, index) {
            final cat = cats[index];
            final catData = cat.data() as Map<String, dynamic>;
            final bool hasAccess = _unlockedCategoryIds.contains(cat.id);
            return _buildCategoryCard(cat.id, catData['name'], hasAccess, catData['termsAndConditions'] ?? "");
          },
        );
      },
    );
  }

  Widget _buildCategoryCard(String id, String name, bool hasAccess, String terms) {
    return InkWell(
      onTap: () {
        if (hasAccess) {
          setState(() {
            _selectedCategoryId = id;
            _selectedCategoryName = name;
            _selectedCategoryTerms = terms;
          });
        } else {
          _showAccessDeniedDialog(name);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: hasAccess ? Colors.white : Colors.grey[200],
          borderRadius: BorderRadius.circular(16),
          boxShadow: hasAccess ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)] : null,
          border: Border.all(color: hasAccess ? Colors.transparent : Colors.grey.shade300),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              hasAccess ? Icons.folder_shared_rounded : Icons.lock_outline, 
              size: 40, 
              color: hasAccess ? Colors.indigo : Colors.grey
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.bold, color: hasAccess ? Colors.black87 : Colors.grey)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductLevel() {
    return Column(
      children: [
        if (_selectedCategoryTerms != null && _selectedCategoryTerms!.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.amber[50], borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.amber.shade200)),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.amber, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text("Note: $_selectedCategoryTerms", style: TextStyle(fontSize: 12, color: Colors.amber[900]))),
              ],
            ),
          ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('products')
                .where('categoryId', isEqualTo: _selectedCategoryId)
                .orderBy('name')
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final prods = snapshot.data!.docs.where((d) => _unlockedProductIds.contains(d.id)).toList();
              if (prods.isEmpty) return const Center(child: Text("No accessible products here."));
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: prods.length,
                itemBuilder: (context, index) {
                  final data = prods[index].data() as Map<String, dynamic>;
                  return Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(data['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () => setState(() {
                        _selectedProductId = prods[index].id;
                        _selectedProductName = data['name'];
                      }),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildVariantLevel() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('variants')
          .where('productId', isEqualTo: _selectedProductId)
          .orderBy('name')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final variants = snapshot.data!.docs.where((v) => _allowedVariantIds.contains(v.id)).toList();
        if (variants.isEmpty) return const Center(child: Text("No variants available."));
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: variants.length,
          itemBuilder: (context, index) => _buildVariantCard(variants[index]),
        );
      },
    );
  }

  Widget _buildVariantCard(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final id = doc.id;
    final bool isOutOfStock = data['isOutOfStock'] ?? false;
    final String packType = data['packType'] ?? "Unit";
    final int units = data['unitsPerPack'] ?? 1;
    final double unitPrice = (data['price'] ?? 0.0).toDouble();

    if (!_controllers.containsKey(id)) {
      _controllers[id] = TextEditingController(text: cart[id]?['qty']?.toString() ?? "");
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: isOutOfStock ? Colors.grey[50] : Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(data['name'], style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isOutOfStock ? Colors.grey : Colors.black87)),
                  const SizedBox(height: 4),
                  if (isOutOfStock) 
                    const Text("OUT OF STOCK", style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold))
                  else 
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("₹${unitPrice.toStringAsFixed(2)} / Unit", style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 14)),
                        Text("$units Units per $packType", style: TextStyle(color: Colors.grey[600], fontSize: 11)),
                      ],
                    ),
                ],
              ),
            ),
            _buildQtyInput(id, data['name'], unitPrice, units, packType, isOutOfStock),
          ],
        ),
      ),
    );
  }

  Widget _buildQtyInput(String id, String name, double unitPrice, int perPack, String unit, bool isOutOfStock) {
    return Row(
      children: [
        SizedBox(
          width: 80, height: 45,
          child: TextField(
            controller: _controllers[id],
            enabled: !isOutOfStock,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), 
              hintText: "0", labelText: unit, labelStyle: const TextStyle(fontSize: 10),
              contentPadding: const EdgeInsets.symmetric(horizontal: 4)
            ),
            onChanged: (val) {
              final entryQty = int.tryParse(val) ?? 0;
              setState(() {
                if (entryQty <= 0) {
                  cart.remove(id);
                } else {
                  double packPrice = unitPrice * perPack;
                  cart[id] = {
                    'name': name, 'unitPrice': unitPrice, 'qty': entryQty, 'unit': unit,
                    'unitsPerPack': perPack, 'subtotal': packPrice * entryQty,
                  };
                }
              });
            },
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          onPressed: cart.containsKey(id) ? () => _removeItem(id) : null, 
          icon: Icon(Icons.cancel, color: cart.containsKey(id) ? Colors.red[300] : Colors.transparent, size: 22)
        ),
      ],
    );
  }

  double get totalAmount => cart.values.fold(0.0, (sum, item) => sum + (item['subtotal'] ?? 0.0));

  Widget _buildStickyFooter() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      decoration: BoxDecoration(
        color: Colors.white, 
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10, offset: const Offset(0, -5))]
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Total Payable", style: TextStyle(fontSize: 12, color: Colors.grey)),
                Text("₹${totalAmount.toStringAsFixed(2)}", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.indigo)),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: _isSubmitting ? null : _handlePlaceOrder,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo[900], foregroundColor: Colors.white, 
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            child: _isSubmitting 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                : const Text("PLACE ORDER", style: TextStyle(fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  Future<void> _handlePlaceOrder() async {
    setState(() => _isSubmitting = true);
    try {
      Map<String, dynamic> itemsToSubmit = {};
      cart.forEach((id, item) {
        itemsToSubmit[id] = {
          'name': "${item['name']} (${item['qty']} ${item['unit']})",
          'qty': item['qty'] * item['unitsPerPack'], 
          'unit': 'pcs',
          'price': item['unitPrice'], 
          'subtotal': item['subtotal'],
        };
      });

      await _db.placeOrder({
        'distributorId': widget.distributorId,
        'distributorName': widget.distributorName,
        'salesmanId': widget.distributorId, 
        'salesmanName': "Self", 
        'items': itemsToSubmit, 
        'totalAmount': totalAmount,
        'orderDate': FieldValue.serverTimestamp(), 
        'status': 'Processing',
      });

      if (!mounted) return;
      setState(() {
        cart.clear(); 
        _controllers.values.forEach((c) => c.clear());
        _selectedCategoryId = null; 
        _selectedProductId = null;
        _searchQuery = ""; 
        _searchController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Order Placed Successfully!"), backgroundColor: Colors.green));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed: $e"), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _removeItem(String id) { setState(() { cart.remove(id); _controllers[id]?.clear(); }); }
  void _clearCart() { setState(() { cart.clear(); _controllers.forEach((_, c) => c.clear()); }); }

  void _showAccessDeniedDialog(String name) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Access Restricted'), 
      content: Text('Your account does not have access to $name.\n\nPlease contact Admin to enable this category.\n\nSupport: $_contactNumber'), 
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))]
    ));
  }

  Widget _buildNoPermissionView() {
    return Center(child: Padding(
      padding: const EdgeInsets.all(32.0),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.lock_person, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        const Text("No Products Assigned", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text("You don't have permission to view any products yet. Contact support at $_contactNumber", textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
        const SizedBox(height: 24),
        ElevatedButton(onPressed: _loadInitialData, child: const Text("Refresh Permissions"))
      ]),
    ));
  }
}

// --- ORDER HISTORY SCREEN ---
class OrderHistoryScreen extends StatefulWidget {
  final String distributorId;
  const OrderHistoryScreen({super.key, required this.distributorId});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final FirestoreService _db = FirestoreService();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildHeader(context),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('orders')
                .where('distributorId', isEqualTo: widget.distributorId)
                .orderBy('orderDate', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
              
              final docs = (snapshot.data?.docs ?? []).where((doc) {
                final order = doc.data() as Map<String, dynamic>;
                return _db.isOrderVisibleAfterDelivery(order);
              }).toList();
              if (docs.isEmpty) return _buildEmptyState();

              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _buildStats(docs),
                  const SizedBox(height: 16),
                  ...docs.map((doc) => _buildOrderCard(doc)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Colors.grey.shade200))),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history, color: Colors.indigo, size: 20),
          SizedBox(width: 8),
          Text("Order History (Visible till 7 days after delivery)", 
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
    );
  }

  Widget _buildStats(List<QueryDocumentSnapshot> docs) {
    double total = docs.fold(0.0, (sum, doc) => sum + (doc['totalAmount'] ?? 0.0));
    int pending = docs.where((d) => (d['status']?.toString().toLowerCase() ?? 'processing') == 'processing').length;
    
    return Row(
      children: [
        Expanded(child: _statCard("Orders", docs.length.toString(), Icons.shopping_bag, Colors.blue)),
        const SizedBox(width: 8),
        Expanded(child: _statCard("Value", "₹${total.toStringAsFixed(0)}", Icons.payments, Colors.green)),
        const SizedBox(width: 8),
        Expanded(child: _statCard("Pending", pending.toString(), Icons.hourglass_top, Colors.orange)),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05), 
        borderRadius: BorderRadius.circular(12), 
        border: Border.all(color: color.withOpacity(0.1))
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 15)),
          Text(label, style: TextStyle(fontSize: 10, color: color.withOpacity(0.8))),
        ],
      ),
    );
  }

  Widget _buildOrderCard(DocumentSnapshot doc) {
    final order = doc.data() as Map<String, dynamic>;
    final timestamp = order['orderDate'] as Timestamp?;
    final timeStr = timestamp != null ? DateFormat('dd MMM, hh:mm a').format(timestamp.toDate()) : "N/A";
    final String status = (order['status'] ?? 'Processing').toString();
    final items = order['items'] as Map<String, dynamic>? ?? {};
    
    final bool isShipped = status.toLowerCase() == 'shipped';
    final bool otpRequired = order['isOtpRequired'] ?? true;
    final String deliveryCode = order['deliveryOtp'] ?? '----';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200), 
      ),
      child: ExpansionTile(
        leading: _buildStatusIcon(status),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "₹${(order['totalAmount'] ?? 0.0).toStringAsFixed(2)}", 
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo),
            ),
            if (isShipped && otpRequired)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.indigo[900],
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.vpn_key, color: Colors.white, size: 12),
                    const SizedBox(width: 4),
                    Text(
                      deliveryCode, 
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 1),
                    ),
                  ],
                ),
              ),
          ],
        ),
        subtitle: Text("$timeStr • Status: $status", style: const TextStyle(fontSize: 11)),
        trailing: const Icon(Icons.expand_more, size: 20),
        children: [
          if (isShipped)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: Colors.blue[50], borderRadius: BorderRadius.circular(8)),
              child: Text(
                otpRequired 
                  ? "Share the code above with the driver to confirm delivery." 
                  : "Order is out for delivery. No code required.",
                style: TextStyle(fontSize: 11, color: Colors.blue[900], fontWeight: FontWeight.w500),
                textAlign: TextAlign.center,
              ),
            ),
          const Divider(height: 1),
          ...items.values.map((item) => ListTile(
                dense: true,
                title: Text(item['name'] ?? "Product"),
                subtitle: Text("${item['qty']} units @ ₹${item['price']}"),
                trailing: Text(
                  "₹${(item['subtotal'] ?? 0.0).toStringAsFixed(2)}", 
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              )),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'approved': return const Icon(Icons.check_circle, color: Colors.green, size: 28);
      case 'shipped': return const Icon(Icons.local_shipping, color: Colors.blue, size: 28); 
      case 'delivered': return const Icon(Icons.task_alt, color: Colors.indigo, size: 28); 
      case 'rejected': return const Icon(Icons.cancel, color: Colors.red, size: 28);
      default: return const Icon(Icons.pending_actions, color: Colors.orange, size: 28);
    }
  }

  Widget _buildEmptyState() {
    return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey[300]),
      const SizedBox(height: 16),
      Text("No orders found in the last 7 days.", style: TextStyle(color: Colors.grey[600], fontSize: 14)),
    ]));
  }
}
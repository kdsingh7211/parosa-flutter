import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:price_list_app/services/firestore_service.dart';
import 'package:price_list_app/screens/login_screen.dart';
import 'package:price_list_app/screens/kyc_form_screen.dart';

class SalesmanDashboardScreen extends StatefulWidget {
  final String salesmanId;
  final String salesmanName;

  const SalesmanDashboardScreen({
    super.key,
    required this.salesmanId,
    required this.salesmanName,
  });

  @override
  State<SalesmanDashboardScreen> createState() => _SalesmanDashboardScreenState();
}

class _SalesmanDashboardScreenState extends State<SalesmanDashboardScreen> {
  final FirestoreService _db = FirestoreService();
  final Map<String, TextEditingController> _controllers = {};
  final TextEditingController _searchController = TextEditingController();

  late Stream<QuerySnapshot> _historyStream;

  int _currentTabIndex = 0; 
  
  String? _selectedCategoryId;
  String? _selectedCategoryName;
  String? _selectedCategoryTerms;
  String? _selectedProductId;
  String? _selectedProductName;

  Map<String, Map<String, dynamic>> cart = {};
  List<String> _allowedVariantIds = [];
  Set<String> _unlockedCategoryIds = {}; 
  List<Map<String, String>> _allDistributors = []; 
  
  String _contactNumber = "Admin";
  bool _isLoadingData = true;
  String _searchQuery = "";
  DateTime? _lastSyncTime;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _initHistoryStream();
  }

  void _initHistoryStream() {
    _historyStream = FirebaseFirestore.instance
        .collection('orders')
        .where('salesmanId', isEqualTo: widget.salesmanId)
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  @override
  void dispose() {
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    _searchController.dispose();
    super.dispose();
  }

  // --- DATA LOADING ---
  Future<void> _loadInitialData() async {
    if (!mounted) return;
    setState(() => _isLoadingData = true);

    try {
      await _db.logUserActivity(widget.salesmanId);

      final doc = await FirebaseFirestore.instance
          .collection('distributors')
          .doc(widget.salesmanId)
          .get();

      final settingsDoc = await _db.getAppSettings();
      final settingsData = settingsDoc.data() as Map<String, dynamic>?;
      _contactNumber = settingsData?['contactNumber'] ?? 'Admin';

      final distSnap = await FirebaseFirestore.instance
          .collection('distributors')
          .where('role', isEqualTo: 'distributor')
          .get();
      
      _allDistributors = distSnap.docs.map((d) => {
        'id': d.id,
        'name': d.data()['name']?.toString() ?? 'Unnamed Shop',
      }).toList();

      // Sort distributors alphabetically
      _allDistributors.sort((a, b) => a['name']!.compareTo(b['name']!));

      if (mounted) {
        var data = doc.data();
        _allowedVariantIds = data != null && data['visibleVariantIds'] != null
            ? List<String>.from(data['visibleVariantIds'])
            : [];
        
        if (_allowedVariantIds.isNotEmpty) {
          final chunks = <List<String>>[];
          for (var i = 0; i < _allowedVariantIds.length; i += 30) {
            chunks.add(_allowedVariantIds.sublist(i, i + 30 > _allowedVariantIds.length ? _allowedVariantIds.length : i + 30));
          }

          final Set<String> categoriesToUnlock = {};
          for (var chunk in chunks) {
            final variantsSnap = await FirebaseFirestore.instance
                .collection('variants')
                .where(FieldPath.documentId, whereIn: chunk)
                .get();
            
            for (var v in variantsSnap.docs) {
              final catId = v.data()['categoryId']?.toString();
              if (catId != null) categoriesToUnlock.add(catId);
            }
          }
          _unlockedCategoryIds = categoriesToUnlock;
        }

        setState(() {
          _lastSyncTime = DateTime.now();
          _isLoadingData = false;
        });
      }
    } catch (e) {
      debugPrint("Init Error: $e");
      if (mounted) setState(() => _isLoadingData = false);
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

  Future<void> _handleLogout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()), (route) => false,
    );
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
            _buildHistoryTab(),
            _buildKycTab(),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentTabIndex,
          onTap: (index) => setState(() => _currentTabIndex = index),
          selectedItemColor: Colors.indigo[900],
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.shopping_cart), label: "Shop"),
            BottomNavigationBarItem(icon: Icon(Icons.history_edu), label: "My Sales"),
            BottomNavigationBarItem(icon: Icon(Icons.verified_user_outlined), label: "KYC"),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    String title = _currentTabIndex == 1 ? "Sales History" : (_currentTabIndex == 2 ? "KYC Work" : (_selectedProductName ?? _selectedCategoryName ?? "New Order"));
    
    return AppBar(
      elevation: 0,
      backgroundColor: Colors.indigo[900],
      foregroundColor: Colors.white,
      leading: (_selectedCategoryId != null && _currentTabIndex == 0)
          ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: _goBack)
          : const Icon(Icons.assignment_ind),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (_lastSyncTime != null && _currentTabIndex == 0)
            Text("Sync: ${DateFormat('hh:mm a').format(_lastSyncTime!)}",
                style: const TextStyle(fontSize: 10, color: Colors.white70)),
        ],
      ),
      actions: [
        if (cart.isNotEmpty && _currentTabIndex == 0)
          IconButton(icon: const Icon(Icons.delete_sweep, color: Colors.orangeAccent), onPressed: _clearCart),
        IconButton(icon: const Icon(Icons.logout), onPressed: _handleLogout),
      ],
    );
  }

  Widget _buildShopTab() {
    return _isLoadingData
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              _buildSearchBar(),
              Expanded(child: _buildMainContent()),
              if (cart.isNotEmpty) _buildStickyFooter(),
            ],
          );
  }

  Widget _buildHistoryTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _historyStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Text("Error: ${snapshot.error}"),
            ),
          );
        }

        final orders = (snapshot.data?.docs ?? []).where((doc) {
          final order = doc.data() as Map<String, dynamic>;
          return _db.isOrderVisibleAfterDelivery(order);
        }).toList();
        
        if (orders.isEmpty) {
          return const Center(child: Text("No sales records found.", style: TextStyle(color: Colors.grey)));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: orders.length,
          itemBuilder: (context, index) {
            final order = orders[index].data() as Map<String, dynamic>;
            final timestamp = order['orderDate'] as Timestamp?;
            final dateStr = timestamp != null ? DateFormat('dd MMM, hh:mm a').format(timestamp.toDate()) : "N/A";
            final status = (order['status'] ?? 'Processing').toString();
            final items = order['items'] as Map<String, dynamic>? ?? {};

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ExpansionTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.indigo[50],
                  child: Icon(Icons.storefront, color: Colors.indigo[900], size: 20),
                ),
                title: Text(order['distributorName'] ?? "Unknown", style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text("₹${(order['totalAmount'] ?? 0.0).toStringAsFixed(2)} • $dateStr", style: const TextStyle(fontSize: 12)),
                trailing: _buildStatusBadge(status),
                children: [
                  const Divider(height: 1),
                  ...items.values.map((item) {
                    // Check if GST was applied to this specific item for history display
                    final bool isTaxed = item['isGstApplied'] ?? false;
                    return ListTile(
                      dense: true,
                      title: Text(item['name'] ?? "Product", style: const TextStyle(fontWeight: FontWeight.w500)),
                      subtitle: Row(
                        children: [
                          Text("${item['qty']} pcs @ ₹${item['price']}"),
                          if (isTaxed) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(color: Colors.green[50], borderRadius: BorderRadius.circular(4)),
                              child: const Text("TAXED", style: TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.bold)),
                            )
                          ]
                        ],
                      ),
                      trailing: Text("₹${(item['subtotal'] ?? 0.0).toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.bold)),
                    );
                  }),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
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
          hintText: "Search catalog...",
          hintStyle: const TextStyle(color: Colors.white54),
          prefixIcon: const Icon(Icons.search, color: Colors.white70),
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
    if (_selectedCategoryId == null) return _buildCategoryLevel();
    if (_selectedProductId == null) return _buildProductLevel();
    return _buildVariantLevel();
  }

  Widget _buildCategoryLevel() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('categories').orderBy('name').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final cats = snapshot.data!.docs.where((d) => d['name'].toString().toLowerCase().contains(_searchQuery)).toList();
        
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.1
          ),
          itemCount: cats.length,
          itemBuilder: (context, index) {
            final cat = cats[index];
            final bool hasAccess = _unlockedCategoryIds.contains(cat.id);
            return _buildCategoryCard(cat.id, cat['name'], hasAccess, cat['termsAndConditions'] ?? "");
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
            _searchController.clear();
            _searchQuery = "";
          });
        } else {
          _showAccessDeniedDialog(name);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: hasAccess ? Colors.white : Colors.grey[200],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: hasAccess ? Colors.indigo.withOpacity(0.1) : Colors.grey.shade300),
          boxShadow: hasAccess ? [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 5)] : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(hasAccess ? Icons.category_rounded : Icons.lock_outline, 
                size: 32, color: hasAccess ? Colors.indigo : Colors.grey),
            const SizedBox(height: 8),
            Text(name, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: hasAccess ? Colors.black87 : Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildProductLevel() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('products')
          .where('categoryId', isEqualTo: _selectedCategoryId)
          .orderBy('name') 
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final prods = snapshot.data!.docs.where((d) => d['name'].toString().toLowerCase().contains(_searchQuery)).toList();
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: prods.length,
          itemBuilder: (context, index) {
            final data = prods[index].data() as Map<String, dynamic>;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(data['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                onTap: () => setState(() {
                  _selectedProductId = prods[index].id;
                  _selectedProductName = data['name'];
                  _searchController.clear();
                  _searchQuery = "";
                }),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildVariantLevel() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('variants')
          .where('productId', isEqualTo: _selectedProductId)
          .orderBy('name')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final variants = snapshot.data!.docs.where((v) => _allowedVariantIds.contains(v.id) && v['name'].toString().toLowerCase().contains(_searchQuery)).toList();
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
    final int unitsPerPack = data['unitsPerPack'] ?? 1;
    final double unitPrice = (data['price'] ?? 0.0).toDouble();

    if (!_controllers.containsKey(id)) {
      _controllers[id] = TextEditingController(text: cart[id]?['qty_display']?.toString() ?? "");
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: isOutOfStock ? Colors.grey[50] : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(data['name'], style: TextStyle(fontWeight: FontWeight.bold, color: isOutOfStock ? Colors.grey : Colors.black87)),
                  if (isOutOfStock) 
                    const Text("OUT OF STOCK", style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold))
                  else 
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("₹${unitPrice.toStringAsFixed(2)} per Unit", 
                             style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 14)),
                        Text("$unitsPerPack Units in 1 $packType", 
                             style: TextStyle(color: Colors.grey[600], fontSize: 11)),
                      ],
                    ),
                ],
              ),
            ),
            _buildQtyInput(id, data['name'], unitPrice, unitsPerPack, packType, isOutOfStock),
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
              labelText: unit,
              labelStyle: const TextStyle(fontSize: 10),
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
                    'name': name,
                    'unitPrice': unitPrice,
                    'qty_display': entryQty,
                    'unit': unit,
                    'unitsPerPack': perPack,
                    'subtotal': packPrice * entryQty,
                  };
                }
              });
            },
          ),
        ),
        IconButton(
          onPressed: cart.containsKey(id) ? () => _removeItem(id) : null, 
          icon: Icon(Icons.cancel, color: cart.containsKey(id) ? Colors.red[300] : Colors.transparent, size: 20)
        ),
      ],
    );
  }

  double get subtotalAmount => cart.values.fold(0.0, (sum, item) => sum + (item['subtotal'] ?? 0.0));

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
                const Text("Subtotal", style: TextStyle(fontSize: 12, color: Colors.grey)),
                Text("₹${subtotalAmount.toStringAsFixed(2)}", 
                     style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.indigo)),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: _isSubmitting ? null : _showFinalizeOrderPopup,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo[900], 
              foregroundColor: Colors.white, 
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            child: const Text("FINALIZE", style: TextStyle(fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  // --- MODIFIED FINALIZE ORDER POPUP WITH ITEM TOGGLE ---
  void _showFinalizeOrderPopup() {
    String? selectedDistId;
    String? selectedDistName;
    double selectedGstPercent = 0.0;
    
    // Set to track items selected for taxation (initially empty)
    Set<String> itemsWithGst = {};

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          // Calculate Total Tax based on SELECTED items only
          double taxableAmount = 0.0;
          cart.forEach((key, value) {
            if (itemsWithGst.contains(key)) {
              taxableAmount += (value['subtotal'] as double);
            }
          });
          
          double gstAmount = taxableAmount * (selectedGstPercent / 100);
          double finalTotal = subtotalAmount + gstAmount;

          return AlertDialog(
            title: const Text("Finalize Order"),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(border: OutlineInputBorder(), labelText: "Select Customer", prefixIcon: Icon(Icons.storefront)),
                    items: _allDistributors.map((dist) => DropdownMenuItem(value: dist['id'], child: Text(dist['name']!, overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (val) {
                      setDialogState(() {
                        selectedDistId = val;
                        selectedDistName = _allDistributors.firstWhere((d) => d['id'] == val)['name'];
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<double>(
                    value: selectedGstPercent,
                    decoration: const InputDecoration(border: OutlineInputBorder(), labelText: "GST Rate", prefixIcon: Icon(Icons.receipt_long)),
                    items: const [
                      DropdownMenuItem(value: 0.0, child: Text("GST 0%")),
                      DropdownMenuItem(value: 3.0, child: Text("GST 3%")),
                      DropdownMenuItem(value: 5.0, child: Text("GST 5%")),
                      DropdownMenuItem(value: 12.0, child: Text("GST 12%")),
                      DropdownMenuItem(value: 18.0, child: Text("GST 18%")),
                    ],
                    onChanged: (val) => setDialogState(() {
                      selectedGstPercent = val ?? 0.0;
                      // Optional: Reset selections if GST becomes 0? Keeping them allows user to toggle rate without losing selection.
                    }),
                  ),
                  
                  // --- ITEM TOGGLE LIST (Visible only if GST > 0) ---
                  if (selectedGstPercent > 0) ...[
                    const SizedBox(height: 16),
                    const Align(alignment: Alignment.centerLeft, child: Text("Select Taxable Items:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey))),
                    const SizedBox(height: 8),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 180),
                      decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8)),
                      child: Scrollbar(
                        thumbVisibility: true,
                        child: ListView(
                          shrinkWrap: true,
                          children: cart.entries.map((entry) {
                            final id = entry.key;
                            final item = entry.value;
                            final bool isSelected = itemsWithGst.contains(id);
                            return CheckboxListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(item['name'], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                              subtitle: Text("₹${(item['subtotal'] as double).toStringAsFixed(2)}"),
                              value: isSelected,
                              activeColor: Colors.indigo,
                              onChanged: (val) {
                                setDialogState(() {
                                  if (val == true) {
                                    itemsWithGst.add(id);
                                  } else {
                                    itemsWithGst.remove(id);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],

                  const Divider(height: 32),
                  _buildSummaryRow("Subtotal:", "₹${subtotalAmount.toStringAsFixed(2)}"),
                  _buildSummaryRow("GST (${selectedGstPercent.toInt().toString()}%):", "₹${gstAmount.toStringAsFixed(2)}"),
                  const SizedBox(height: 8),
                  _buildSummaryRow("Total Amount:", "₹${finalTotal.toStringAsFixed(2)}", isBold: true),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
              ElevatedButton(
                onPressed: (selectedDistId == null || _isSubmitting) ? null : () async {
                  setDialogState(() => _isSubmitting = true);
                  setState(() => _isSubmitting = true);

                  try {
                    Map<String, dynamic> itemsToSubmit = {};
                    cart.forEach((id, item) {
                      int totalPieces = item['qty_display'] * item['unitsPerPack'];
                      itemsToSubmit[id] = {
                        'name': "${item['name']} (${item['qty_display']} ${item['unit']})",
                        'qty': totalPieces,
                        'unit': 'pcs',
                        'price': item['unitPrice'],
                        'subtotal': item['subtotal'],
                        // Include the flag so Admin app can see toggles
                        'isGstApplied': itemsWithGst.contains(id), 
                      };
                    });

                    await _db.placeOrder({
                      'salesmanId': widget.salesmanId,
                      'salesmanName': widget.salesmanName,
                      'distributorId': selectedDistId,
                      'distributorName': selectedDistName,
                      'items': itemsToSubmit,
                      'subTotal': subtotalAmount,
                      'gstAmount': gstAmount,
                      'gstPercent': selectedGstPercent,
                      'totalAmount': finalTotal,
                      'orderDate': FieldValue.serverTimestamp(),
                      'status': 'Processing',
                    });

                    if (mounted) {
                      setState(() {
                        cart.clear();
                        _controllers.values.forEach((c) => c.clear());
                        _selectedCategoryId = null;
                        _selectedProductId = null;
                      });
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text("Order Submitted Successfully!"), backgroundColor: Colors.green)
                      );
                    }
                  } catch (e) {
                    debugPrint("Order Error: $e");
                  } finally {
                    setDialogState(() => _isSubmitting = false);
                    if (mounted) setState(() => _isSubmitting = false);
                  }
                },
                child: _isSubmitting 
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text("SUBMIT ORDER"),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: isBold ? FontWeight.bold : FontWeight.normal, fontSize: isBold ? 16 : 14)),
          Text(value, style: TextStyle(fontWeight: isBold ? FontWeight.bold : FontWeight.normal, fontSize: isBold ? 16 : 14, color: isBold ? Colors.indigo[900] : Colors.black)),
        ],
      ),
    );
  }

  void _removeItem(String id) {
    setState(() { cart.remove(id); _controllers[id]?.clear(); });
  }

  void _clearCart() {
    setState(() { cart.clear(); _controllers.forEach((_, c) => c.clear()); });
  }

  void _showAccessDeniedDialog(String name) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Access Restricted'), 
      content: Text('Your account is not authorized to sell $name.\n\nSupport: $_contactNumber'), 
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))]
    ));
  }

  Widget _buildNoPermissionView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock_person_rounded, size: 80, color: Colors.grey),
          const SizedBox(height: 16),
          const Text("No Products Assigned", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text("Please contact support at $_contactNumber", style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }


  Widget _buildKycTab() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          color: Colors.indigo[900],
          child: ElevatedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => KycFormScreen(
                  distributorName: 'New Distributor',
                  submittedById: widget.salesmanId,
                  submittedByName: widget.salesmanName,
                  submittedByRole: 'salesman',
                  isNewDistributorRequest: true,
                ),
              ),
            ),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Add New Distributor KYC Request'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.indigo,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _kycSectionTitle('Assigned Distributor KYC'),
              StreamBuilder<QuerySnapshot>(
                stream: _db.getAssignedKycDistributors(widget.salesmanId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) return _kycEmptyCard('No distributors assigned for KYC.');

                  return Column(
                    children: docs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final status = (data['kycStatus'] ?? 'pending').toString();
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: _kycStatusColor(status).withOpacity(0.12),
                            child: Icon(Icons.storefront, color: _kycStatusColor(status)),
                          ),
                          title: Text((data['name'] ?? 'Distributor').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('KYC Status: ${status.toUpperCase()}'),
                          trailing: ElevatedButton(
                            onPressed: status.toLowerCase() == 'approved'
                                ? null
                                : () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => KycFormScreen(
                                          distributorId: doc.id,
                                          distributorName: (data['name'] ?? 'Distributor').toString(),
                                          submittedById: widget.salesmanId,
                                          submittedByName: widget.salesmanName,
                                          submittedByRole: 'salesman',
                                        ),
                                      ),
                                    ),
                            child: Text(status.toLowerCase() == 'approved' ? 'Approved' : 'Fill KYC'),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 18),
              _kycSectionTitle('My New Distributor Requests'),
              StreamBuilder<QuerySnapshot>(
                stream: _db.getKycRequestsBySalesman(widget.salesmanId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) return _kycEmptyCard('No new distributor requests submitted yet.');

                  return Column(
                    children: docs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final kyc = Map<String, dynamic>.from(data['kycDetails'] ?? {});
                      final status = (data['status'] ?? 'pending').toString();
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: _kycStatusColor(status).withOpacity(0.12),
                            child: Icon(Icons.person_add_alt_1, color: _kycStatusColor(status)),
                          ),
                          title: Text((kyc['firmName'] ?? data['name'] ?? 'New Distributor').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text([
                            'Status: ${status.toUpperCase()}',
                            if ((data['cityName'] ?? '').toString().isNotEmpty) "City: ${data['cityName']}",
                            if ((data['loginCode'] ?? '').toString().isNotEmpty) "Code: ${data['loginCode']}",
                          ].join(' • ')),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kycSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.indigo[900])),
    );
  }

  Widget _kycEmptyCard(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
      child: Text(message, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[600])),
    );
  }

  Color _kycStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved': return Colors.green;
      case 'rejected': return Colors.red;
      case 'submitted':
      case 'pending': return Colors.orange;
      default: return Colors.grey;
    }
  }

  Widget _buildStatusBadge(String status) {
    Color color = Colors.orange;
    if (status.toLowerCase() == 'approved') color = Colors.green;
    if (status.toLowerCase() == 'rejected') color = Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: Text(status.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:price_list_app/services/firestore_service.dart';

class ProductManagementTab extends StatefulWidget {
  const ProductManagementTab({super.key});

  @override
  State<ProductManagementTab> createState() => _ProductManagementTabState();
}

class _ProductManagementTabState extends State<ProductManagementTab> {
  final FirestoreService _firestoreService = FirestoreService();

  // ==========================================
  // 1. CATEGORY DIALOG
  // ==========================================
  void _showCategoryDialog({DocumentSnapshot? category}) {
    final nameController = TextEditingController(text: category?['name'] ?? '');
    final termsController =
        TextEditingController(text: category?['termsAndConditions'] ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(category == null ? 'New Category' : 'Edit Category'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                    labelText: 'Category Name', hintText: 'e.g. Cooking Oil'),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: termsController,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Terms & Conditions',
                  hintText: 'Rules for this category...',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (category != null)
            TextButton(
              onPressed: () => _confirmSafeDelete(
                context,
                "Category: ${category['name']}",
                () => _firestoreService.deleteCategoryAndChildren(category.id),
              ),
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty) {
                if (category == null) {
                  await _firestoreService.addDocument('categories', {
                    'name': nameController.text.trim(),
                    'termsAndConditions': termsController.text.trim(),
                  });
                } else {
                  await _firestoreService.updateCategoryAndSync(
                    category.id,
                    category['name'],
                    nameController.text.trim(),
                    termsController.text.trim(),
                  );
                }
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text('Save'),
          )
        ],
      ),
    );
  }

  // ==========================================
  // 2. PRODUCT DIALOG
  // ==========================================
  void _showAddEditProductDialog({
    String? docId,
    String initialName = '',
    double initialBasePrice = 0.0,
    required String categoryId,
  }) {
    final nameController = TextEditingController(text: initialName);
    final priceController =
        TextEditingController(text: initialBasePrice.toString());

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(docId == null ? 'Add Main Product' : 'Edit Main Product'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Product Name')),
            TextField(
              controller: priceController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Base Price', prefixText: '₹ '),
            ),
          ],
        ),
        actions: [
          if (docId != null)
            TextButton(
              onPressed: () => _confirmSafeDelete(
                context,
                "Product: $initialName",
                () => _firestoreService.deleteProductAndChildren(docId),
              ),
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty) {
                final String name = nameController.text.trim();
                final double price =
                    double.tryParse(priceController.text) ?? 0.0;

                if (docId == null) {
                  await _firestoreService.addDocument('products', {
                    'name': name,
                    'basePrice': price,
                    'categoryId': categoryId,
                  });
                } else {
                  await _firestoreService.updateProductAndSync(
                      docId, name, price);
                }
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text('Save Product'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 3. VARIANT DIALOG (DYNAMIC CALCULATION)
  // ==========================================
  void _showVariantDialog({
    DocumentSnapshot? variant,
    required String productId,
    required String categoryId,
    required double basePrice,
  }) {
    final data = variant?.data() as Map<String, dynamic>?;
    final nameController = TextEditingController(text: data?['name'] ?? '');
    final multController =
        TextEditingController(text: (data?['multiplier'] ?? 1.0).toString());
    final offsetController =
        TextEditingController(text: (data?['offset'] ?? 0.0).toString());
    final unitsController =
        TextEditingController(text: (data?['unitsPerPack'] ?? 1).toString());

    String packType = data?['packType'] ?? 'Box';
    bool isOutOfStock = data?['isOutOfStock'] ?? false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          // LIVE MATH LOGIC FOR PREVIEW
          double m = double.tryParse(multController.text) ?? 1.0;
          double o = double.tryParse(offsetController.text) ?? 0.0;
          int u = int.tryParse(unitsController.text) ?? 1;

          // Formula: (Base * Multiplier) + Offset
          double unitPrice = (basePrice * m) + o;
          double packPrice = unitPrice * u;

          return AlertDialog(
            title: Text(variant == null ? 'New Variant' : 'Edit Variant'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                          labelText: 'Variant Name (e.g. Premium)')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: packType,
                    decoration:
                        const InputDecoration(labelText: 'Packaging Type'),
                    items: ['Box', 'Bag', 'Packet', 'Unit', 'Kg']
                        .map((label) =>
                            DropdownMenuItem(value: label, child: Text(label)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setDialogState(() => packType = val);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: unitsController,
                    decoration:
                        InputDecoration(labelText: 'Units per $packType'),
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  SwitchListTile(
                    title: const Text("Out of Stock"),
                    value: isOutOfStock,
                    activeColor: Colors.red,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (val) =>
                        setDialogState(() => isOutOfStock = val),
                  ),
                  const Divider(),
                  const Text("Pricing Formula",
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: multController,
                              decoration: const InputDecoration(
                                  labelText: 'Multiplier',
                                  border: OutlineInputBorder()),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setDialogState(() {}))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: TextField(
                              controller: offsetController,
                              decoration: const InputDecoration(
                                  labelText: 'Offset',
                                  border: OutlineInputBorder()),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setDialogState(() {}))),
                    ],
                  ),
                  const SizedBox(height: 15),

                  // PREVIEW BOX
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Colors.indigo[900],
                        borderRadius: BorderRadius.circular(8)),
                    child: Column(
                      children: [
                        Text(
                          "Unit Price: ₹${unitPrice.toStringAsFixed(2)}",
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Total per $packType: ₹${packPrice.toStringAsFixed(2)}",
                          style: TextStyle(
                              color: Colors.indigo[100], fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              if (variant != null)
                IconButton(
                  icon: const Icon(Icons.delete_forever, color: Colors.red),
                  onPressed: () => _confirmSafeDelete(
                    context,
                    "Variant: ${data?['name']}",
                    () async => await _firestoreService.deleteDocument(
                        'variants', variant.id),
                  ),
                ),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () async {
                  if (nameController.text.isNotEmpty) {
                    final dataToSave = {
                      'name': nameController.text.trim(),
                      'multiplier': m,
                      'offset': o,
                      'unitsPerPack': u,
                      'packType': packType,
                      'productId': productId,
                      'categoryId': categoryId,
                      'isOutOfStock': isOutOfStock,
                      'price': unitPrice, // Added for cross-screen consistency
                    };
                    variant == null
                        ? await _firestoreService.addDocument(
                            'variants', dataToSave)
                        : await _firestoreService.updateDocument(
                            'variants', variant.id, dataToSave);
                    if (mounted) Navigator.pop(context);
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ==========================================
  // 4. UI BUILDERS
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: StreamBuilder<QuerySnapshot>(
            stream: _firestoreService.getCategories(),
            builder: (context, snapshot) {
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              return ListView.builder(
                padding:
                    const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                itemCount: snapshot.data!.docs.length,
                itemBuilder: (context, i) =>
                    _buildCategoryTile(snapshot.data!.docs[i]),
              );
            },
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCategoryDialog(),
        label: const Text("New Category"),
        icon: const Icon(Icons.add),
        backgroundColor: Colors.indigo[900],
      ),
    );
  }

  Widget _buildCategoryTile(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        title: Text(data['name'] ?? 'Unnamed',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.edit_note, color: Colors.indigo),
          onPressed: () => _showCategoryDialog(category: doc),
        ),
        children: [_buildProductsList(doc.id)],
      ),
    );
  }

  Widget _buildProductsList(String categoryId) {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestoreService.getProducts(categoryId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        return Column(
          children: [
            ...snapshot.data!.docs
                .map((d) => _buildProductTile(d, categoryId))
                .toList(),
            ListTile(
              title: const Text("Add Main Product",
                  style: TextStyle(color: Colors.indigo, fontSize: 13)),
              leading: const Icon(Icons.add_circle_outline,
                  size: 20, color: Colors.indigo),
              onTap: () => _showAddEditProductDialog(categoryId: categoryId),
            )
          ],
        );
      },
    );
  }

  Widget _buildProductTile(DocumentSnapshot doc, String categoryId) {
    final data = doc.data() as Map<String, dynamic>;
    final double basePrice = (data['basePrice'] ?? 0.0).toDouble();

    return Column(
      children: [
        const Divider(height: 1),
        ListTile(
          title: Text(data['name'] ?? 'Unnamed',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text("Base Price: ₹$basePrice"),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                  icon: const Icon(Icons.edit, size: 18),
                  onPressed: () => _showAddEditProductDialog(
                      docId: doc.id,
                      initialName: data['name'],
                      initialBasePrice: basePrice,
                      categoryId: categoryId)),
              IconButton(
                  icon: const Icon(Icons.add_box, color: Colors.indigo),
                  onPressed: () => _showVariantDialog(
                      productId: doc.id,
                      categoryId: categoryId,
                      basePrice: basePrice)),
            ],
          ),
        ),
        _buildVariantsList(doc.id, categoryId, basePrice),
      ],
    );
  }

  Widget _buildVariantsList(
      String productId, String categoryId, double basePrice) {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestoreService.getVariants(productId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        return Container(
          color: Colors.grey[50],
          child: Column(
            children: snapshot.data!.docs.map((v) {
              final vData = v.data() as Map<String, dynamic>;
              
              final double m = (vData['multiplier'] ?? 1.0).toDouble();
              final double o = (vData['offset'] ?? 0.0).toDouble();
              final int units = vData['unitsPerPack'] ?? 1;
              final String packType = vData['packType'] ?? 'Box';
              final bool outOfStock = vData['isOutOfStock'] ?? false;

              // Formula matches FirestoreService logic
              final double unitPrice = (basePrice * m) + o;
              final double packPrice = unitPrice * units;

              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 48, right: 10),
                title: Text(
                  vData['name'],
                  style: TextStyle(
                      decoration:
                          outOfStock ? TextDecoration.lineThrough : null,
                      color: outOfStock ? Colors.grey : Colors.black87,
                      fontWeight: FontWeight.bold),
                ),
                subtitle: RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Colors.black54, fontSize: 12),
                    children: [
                      TextSpan(
                          text: "₹${unitPrice.toStringAsFixed(2)} / Unit",
                          style: const TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.bold)),
                      TextSpan(
                          text:
                              "  |  ₹${packPrice.toStringAsFixed(2)} per $packType ($units Units)"),
                    ],
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: outOfStock,
                      onChanged: (val) =>
                          _firestoreService.updateVariantStockStatus(v.id, val),
                      activeColor: Colors.red,
                    ),
                    IconButton(
                        icon: const Icon(Icons.settings, size: 16),
                        onPressed: () => _showVariantDialog(
                            variant: v,
                            productId: productId,
                            categoryId: categoryId,
                            basePrice: basePrice)),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  // ==========================================
  // 5. HELPER: SAFE DELETE
  // ==========================================
  void _confirmSafeDelete(
      BuildContext context, String title, Future<void> Function() deleteFn) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Confirm Delete"),
        content: Text("Delete '$title'? This action cannot be undone."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await deleteFn();
              if (ctx.mounted) {
                Navigator.pop(ctx);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text("Confirm", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
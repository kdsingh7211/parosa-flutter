// lib/screens/permissions_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:price_list_app/services/firestore_service.dart';

class PermissionsScreen extends StatefulWidget {
  final String distributorId;
  final String distributorName;

  const PermissionsScreen({
    super.key,
    required this.distributorId,
    required this.distributorName,
  });

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  bool _isLoading = true;

  List<DocumentSnapshot> _categories = [];
  List<DocumentSnapshot> _products = [];
  List<DocumentSnapshot> _variants = [];
  
  Set<String> _selectedVariantIds = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final distributorDoc = await _firestoreService.getDistributor(widget.distributorId);
    final data = distributorDoc.data() as Map<String, dynamic>?;
    final initialPermissions = data?['visibleVariantIds'] is List ? List<String>.from(data!['visibleVariantIds']) : <String>[];
    
    final categoriesSnapshot = await _firestoreService.getCollection('categories');
    final productsSnapshot = await _firestoreService.getCollection('products');
    final variantsSnapshot = await _firestoreService.getCollection('variants');

    if (mounted) {
      setState(() {
        _selectedVariantIds = Set.from(initialPermissions);
        _categories = categoriesSnapshot.docs;
        _products = productsSnapshot.docs;
        _variants = variantsSnapshot.docs;
        _isLoading = false;
      });
    }
  }

  void _onCategorySelected(DocumentSnapshot category, bool isSelected) {
    final categoryId = category.id;
    final productsInCategory = _products.where((p) => (p.data() as Map<String, dynamic>)['categoryId'] == categoryId);
    
    for (var product in productsInCategory) {
      _onProductSelected(product, isSelected, updateState: false);
    }
    setState(() {}); // A single UI update after all logic is done
  }
  
  // **FIX**: Refactored selection logic
  void _onProductSelected(DocumentSnapshot product, bool isSelected, {bool updateState = true}) {
    final productId = product.id;
    final variantsInProduct = _variants.where((v) => (v.data() as Map<String, dynamic>)['productId'] == productId);

    if (updateState) {
      setState(() {
        _updateVariantSelection(variantsInProduct, isSelected);
      });
    } else {
      // If called from a parent, just update the data without calling setState here
      _updateVariantSelection(variantsInProduct, isSelected);
    }
  }
  
  // **NEW**: Helper function to contain the actual selection logic
  void _updateVariantSelection(Iterable<DocumentSnapshot> variants, bool isSelected) {
    for (var variant in variants) {
      if (isSelected) {
        _selectedVariantIds.add(variant.id);
      } else {
        _selectedVariantIds.remove(variant.id);
      }
    }
  }

  Future<void> _savePermissions() async {
    setState(() { _isLoading = true; });
    await _firestoreService.updateDistributorPermissions(widget.distributorId, _selectedVariantIds.toList());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Permissions for ${widget.distributorName}'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final category = _categories[index];
                final categoryData = category.data() as Map<String, dynamic>;
                final productsInCategory = _products.where((p) => (p.data() as Map<String, dynamic>)['categoryId'] == category.id).toList();
                
                final variantsInCategory = productsInCategory.expand((p) => _variants.where((v) => (v.data() as Map<String, dynamic>)['productId'] == p.id)).toList();
                final selectedInCategoryCount = variantsInCategory.where((v) => _selectedVariantIds.contains(v.id)).length;
                
                // Determine tristate checkbox value for the category
                bool? categoryValue;
                if (variantsInCategory.isNotEmpty) {
                  categoryValue = selectedInCategoryCount == 0 ? false : (selectedInCategoryCount == variantsInCategory.length ? true : null);
                } else {
                  categoryValue = false; // No variants, so it can't be selected
                }

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: ExpansionTile(
                    leading: Checkbox(
                      value: categoryValue,
                      tristate: true,
                      onChanged: (value) => _onCategorySelected(category, value ?? false),
                    ),
                    title: Text(categoryData['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                    children: productsInCategory.map((product) {
                      final productData = product.data() as Map<String, dynamic>;
                      final variantsInProduct = _variants.where((v) => (v.data() as Map<String, dynamic>)['productId'] == product.id).toList();
                      final selectedInProductCount = variantsInProduct.where((v) => _selectedVariantIds.contains(v.id)).length;
                      
                      // Determine tristate checkbox value for the product
                      bool? productValue;
                      if (variantsInProduct.isNotEmpty) {
                        productValue = selectedInProductCount == 0 ? false : (selectedInProductCount == variantsInProduct.length ? true : null);
                      } else {
                        productValue = false;
                      }

                      return ExpansionTile(
                        title: Padding(
                          padding: const EdgeInsets.only(left: 20.0),
                          child: Text(productData['name']),
                        ),
                        leading: Checkbox(
                          value: productValue,
                          tristate: true,
                          onChanged: (value) => _onProductSelected(product, value ?? false),
                        ),
                        children: variantsInProduct.map((variant) {
                          final variantData = variant.data() as Map<String, dynamic>;
                          return ListTile(
                            title: Padding(
                              padding: const EdgeInsets.only(left: 40.0),
                              child: Text(variantData['name']),
                            ),
                            leading: Checkbox(
                              value: _selectedVariantIds.contains(variant.id),
                              onChanged: (value) {
                                setState(() {
                                  if (value == true) {
                                    _selectedVariantIds.add(variant.id);
                                  } else {
                                    _selectedVariantIds.remove(variant.id);
                                  }
                                });
                              },
                            ),
                          );
                        }).toList(),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isLoading ? null : _savePermissions,
        icon: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Icon(Icons.save),
        label: Text(_isLoading ? 'Saving...' : 'Save Permissions'),
      ),
    );
  }
}
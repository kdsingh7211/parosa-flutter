import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:price_list_app/screens/permissions_screen.dart';
import 'package:price_list_app/services/firestore_service.dart';

class UserManagementTab extends StatefulWidget {
  const UserManagementTab({super.key});

  @override
  State<UserManagementTab> createState() => _UserManagementTabState();
}

class _UserManagementTabState extends State<UserManagementTab> {
  final FirestoreService _firestoreService = FirestoreService();
  String _contactNumber = 'Loading...';

  @override
  void initState() {
    super.initState();
    _loadContactNumber();
  }

  Future<void> _loadContactNumber() async {
    final settings = await _firestoreService.getAppSettings();
    if (mounted && settings.exists) {
      final data = settings.data() as Map<String, dynamic>;
      setState(() {
        _contactNumber = data['contactNumber'] ?? 'Not set';
      });
    }
  }

  void _showContactNumberDialog() {
    final numberController = TextEditingController(text: _contactNumber);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Support Contact Number'),
        content: TextField(
          controller: numberController,
          decoration: const InputDecoration(labelText: 'Phone Number', prefixText: '+91 '),
          keyboardType: TextInputType.phone,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              await _firestoreService.updateDocument('settings', 'app_info', {'contactNumber': numberController.text});
              if (mounted) Navigator.pop(context);
              _loadContactNumber();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showCityDialog({DocumentSnapshot? city}) {
    final data = city?.data() as Map<String, dynamic>?;
    final nameController = TextEditingController(text: data?['name'] ?? '');
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(city == null ? 'Add New City' : 'Edit City Name'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'City Name', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty) {
                final dataToSave = {'name': nameController.text.trim()};
                if (city == null) {
                  _firestoreService.addDocument('cities', dataToSave);
                } else {
                  _firestoreService.updateDocument('cities', city.id, dataToSave);
                }
                Navigator.pop(context);
              }
            },
            child: const Text('Save City'),
          ),
        ],
      ),
    );
  }

  void _showDistributorDialog({DocumentSnapshot? distributor, required String cityId}) {
    final existingData = distributor?.data() as Map<String, dynamic>?;
    final nameController = TextEditingController(text: existingData?['name'] ?? '');
    final codeController = TextEditingController(text: existingData?['loginCode'] ?? '');
    String selectedRole = existingData?['role'] ?? 'distributor';
    bool kycRequired = existingData?['kycRequired'] == true;
    String? assignedSalesmanId = existingData?['assignedSalesmanId']?.toString();
    String? assignedSalesmanName = existingData?['assignedSalesmanName']?.toString();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(distributor == null ? 'Add User to City' : 'Edit User Info'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Full Name / Firm Name')),
                  const SizedBox(height: 8),
                  TextField(
                    controller: codeController,
                    decoration: const InputDecoration(labelText: 'Access Code (Alpha/Numeric/Symbols)'),
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    value: selectedRole,
                    decoration: const InputDecoration(labelText: 'User Role', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'distributor', child: Text('Distributor (Viewer/Buyer)')),
                      DropdownMenuItem(value: 'salesman', child: Text('Salesman (Order Taker)')),
                      DropdownMenuItem(value: 'driver', child: Text('Driver (Delivery Staff)')),
                      DropdownMenuItem(value: 'manager', child: Text('Manager (Internal Staff)')),
                    ],
                    onChanged: (val) {
                      setDialogState(() {
                        selectedRole = val!;
                        if (selectedRole != 'distributor') {
                          kycRequired = false;
                          assignedSalesmanId = null;
                          assignedSalesmanName = null;
                        }
                      });
                    },
                  ),
                  if (selectedRole == 'distributor') ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.indigo.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.indigo.withOpacity(0.12)),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Enable KYC for this distributor', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: const Text('If enabled, dashboard opens only after admin approves KYC.'),
                            value: kycRequired,
                            activeColor: Colors.indigo,
                            onChanged: (value) => setDialogState(() => kycRequired = value),
                          ),
                          if (kycRequired) ...[
                            const SizedBox(height: 8),
                            StreamBuilder<QuerySnapshot>(
                              stream: _firestoreService.getSalespeople(),
                              builder: (context, snapshot) {
                                final salespeople = snapshot.data?.docs ?? [];
                                final validValue = salespeople.any((doc) => doc.id == assignedSalesmanId) ? assignedSalesmanId : null;
                                return DropdownButtonFormField<String>(
                                  value: validValue,
                                  decoration: const InputDecoration(
                                    labelText: 'Assign Salesperson for KYC (optional)',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: [
                                    const DropdownMenuItem<String>(value: '', child: Text('No salesperson assigned')),
                                    ...salespeople.map((doc) {
                                      final data = doc.data() as Map<String, dynamic>;
                                      return DropdownMenuItem<String>(
                                        value: doc.id,
                                        child: Text((data['name'] ?? 'Salesperson').toString()),
                                      );
                                    }),
                                  ],
                                  onChanged: (value) {
                                    final selectedId = value == null || value.isEmpty ? null : value;
                                    String? selectedName;
                                    if (selectedId != null) {
                                      final selectedDoc = salespeople.firstWhere((doc) => doc.id == selectedId);
                                      final data = selectedDoc.data() as Map<String, dynamic>;
                                      selectedName = (data['name'] ?? '').toString();
                                    }
                                    setDialogState(() {
                                      assignedSalesmanId = selectedId;
                                      assignedSalesmanName = selectedName;
                                    });
                                  },
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final code = codeController.text.trim();
                if (name.isEmpty || code.isEmpty) return;

                final Map<String, dynamic> dataToSave = {
                  'name': name,
                  'loginCode': code,
                  'cityId': cityId,
                  'role': selectedRole,
                };

                if (selectedRole == 'distributor') {
                  dataToSave['kycRequired'] = kycRequired;
                  if (kycRequired) {
                    final previousStatus = (existingData?['kycStatus'] ?? '').toString();
                    dataToSave['kycStatus'] = previousStatus.isNotEmpty && previousStatus != 'not_required' ? previousStatus : 'pending';
                    dataToSave['assignedSalesmanId'] = assignedSalesmanId;
                    dataToSave['assignedSalesmanName'] = assignedSalesmanName;
                  } else {
                    dataToSave['kycStatus'] = 'not_required';
                    dataToSave['assignedSalesmanId'] = FieldValue.delete();
                    dataToSave['assignedSalesmanName'] = FieldValue.delete();
                  }
                } else {
                  dataToSave['kycRequired'] = false;
                  dataToSave['kycStatus'] = 'not_required';
                  dataToSave['assignedSalesmanId'] = FieldValue.delete();
                  dataToSave['assignedSalesmanName'] = FieldValue.delete();
                }

                if (distributor == null) {
                  dataToSave['sessionToken'] = null;
                  dataToSave.removeWhere((key, value) => value is FieldValue);
                  await _firestoreService.addDocument('distributors', dataToSave);
                } else {
                  await _firestoreService.updateDocument('distributors', distributor.id, dataToSave);
                }
                if (mounted) Navigator.pop(context);
              },
              child: const Text('Save User'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.blue.shade100)),
            color: Colors.blue.shade50,
            child: ListTile(
              leading: const CircleAvatar(backgroundColor: Colors.blue, child: Icon(Icons.support_agent, color: Colors.white)),
              title: const Text('Customer Support Contact', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(_contactNumber, style: const TextStyle(fontSize: 16)),
              trailing: ElevatedButton.icon(
                onPressed: _showContactNumberDialog,
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('Edit'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firestoreService.getCities(),
              builder: (context, citySnapshot) {
                if (citySnapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                final cities = citySnapshot.data?.docs ?? [];
                if (cities.isEmpty) return const Center(child: Text('No cities added yet.'));
                return ListView.builder(
                  itemCount: cities.length,
                  itemBuilder: (context, index) => _buildCityTile(cities[index]),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: () => _showCityDialog(),
              icon: const Icon(Icons.location_city),
              label: const Text('Add New City / Territory', style: TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCityTile(DocumentSnapshot cityDoc) {
    final data = cityDoc.data() as Map<String, dynamic>;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        backgroundColor: Colors.grey.shade50,
        leading: const Icon(Icons.map, color: Colors.indigo),
        title: Text(data['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(icon: const Icon(Icons.edit_note, color: Colors.blue), onPressed: () => _showCityDialog(city: cityDoc)),
            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _firestoreService.deleteCityAndChildren(cityDoc.id)),
          ],
        ),
        children: [
          _buildDistributorsList(cityDoc.id),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextButton.icon(
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add User to this City'),
              onPressed: () => _showDistributorDialog(cityId: cityDoc.id),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDistributorsList(String cityId) {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestoreService.getDistributors(cityId),
      builder: (context, distributorSnapshot) {
        if (!distributorSnapshot.hasData) return const LinearProgressIndicator();
        final docs = distributorSnapshot.data!.docs;
        return Column(
          children: docs.map((distributorDoc) {
            final data = distributorDoc.data() as Map<String, dynamic>;
            final String role = data['role'] ?? 'distributor';
            final bool isOnline = data['sessionToken'] != null;
            final bool kycRequired = data['kycRequired'] == true;
            final String kycStatus = (data['kycStatus'] ?? 'not_required').toString();
            final String assignedSalesmanName = (data['assignedSalesmanName'] ?? '').toString();

            IconData icon;
            Color iconColor;
            if (role == 'manager') {
              icon = Icons.admin_panel_settings;
              iconColor = Colors.teal;
            } else if (role == 'salesman') {
              icon = Icons.directions_run;
              iconColor = Colors.orange;
            } else if (role == 'driver') {
              icon = Icons.local_shipping;
              iconColor = Colors.purple;
            } else {
              icon = Icons.storefront;
              iconColor = Colors.blue;
            }

            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade200)),
              child: ListTile(
                leading: Icon(icon, color: iconColor),
                title: Row(
                  children: [
                    Flexible(child: Text(data['name'], style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 8),
                    _miniBadge(isOnline ? 'ONLINE' : 'OFFLINE', isOnline ? Colors.green : Colors.grey),
                    if (kycRequired) ...[
                      const SizedBox(width: 6),
                      _miniBadge('KYC ${kycStatus.toUpperCase()}', _kycColor(kycStatus)),
                    ],
                  ],
                ),
                subtitle: Text([
                  "Code: ${data['loginCode']}",
                  'Role: ${role.toUpperCase()}',
                  if (assignedSalesmanName.isNotEmpty) 'KYC Sales: $assignedSalesmanName',
                ].join(' • ')),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (role != 'driver' && role != 'manager')
                      IconButton(
                        icon: const Icon(Icons.security, color: Colors.teal, size: 20),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PermissionsScreen(distributorId: distributorDoc.id, distributorName: data['name']),
                          ),
                        ),
                      ),
                    IconButton(icon: const Icon(Icons.edit, size: 20, color: Colors.blue), onPressed: () => _showDistributorDialog(distributor: distributorDoc, cityId: cityId)),
                    IconButton(icon: const Icon(Icons.delete_forever, size: 20, color: Colors.red), onPressed: () => _firestoreService.deleteDocument('distributors', distributorDoc.id)),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _miniBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
    );
  }

  Color _kycColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'submitted':
      case 'pending':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:price_list_app/screens/login_screen.dart';

class KycFormScreen extends StatefulWidget {
  final String? distributorId;
  final String distributorName;
  final String submittedById;
  final String submittedByName;
  final String submittedByRole;
  final bool isNewDistributorRequest;
  final bool forceGate;

  const KycFormScreen({
    super.key,
    this.distributorId,
    required this.distributorName,
    required this.submittedById,
    required this.submittedByName,
    required this.submittedByRole,
    this.isNewDistributorRequest = false,
    this.forceGate = false,
  });

  @override
  State<KycFormScreen> createState() => _KycFormScreenState();
}

class _KycFormScreenState extends State<KycFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _db = FirebaseFirestore.instance;

  final _proprietorController = TextEditingController();
  final _firmNameController = TextEditingController();
  final _gstController = TextEditingController();
  final _panController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _gstCertificateController = TextEditingController();
  final _panCardController = TextEditingController();
  final _addressProofController = TextEditingController();
  final _cancelledChequeController = TextEditingController();
  final _additionalDocumentController = TextEditingController();

  String _firmType = 'Sole Proprietor';
  String _kycStatus = 'pending';
  String _rejectionReason = '';
  bool _loading = true;
  bool _submitting = false;
  String? _selectedCityId;
  String? _selectedCityName;

  static const List<String> _firmTypes = [
    'Sole Proprietor',
    'Partnership',
    'Private Limited',
    'LLP',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _loadExistingKyc();
  }

  Future<void> _loadExistingKyc() async {
    if (widget.isNewDistributorRequest || widget.distributorId == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      final doc = await _db.collection('distributors').doc(widget.distributorId).get();
      final data = doc.data() ?? {};
      final kyc = Map<String, dynamic>.from(data['kycDetails'] ?? {});
      final docs = Map<String, dynamic>.from(kyc['documentLinks'] ?? {});

      _kycStatus = (data['kycStatus'] ?? 'pending').toString();
      _rejectionReason = (data['kycRejectionReason'] ?? '').toString();
      _proprietorController.text = (kyc['proprietorDirectorName'] ?? '').toString();
      _firmNameController.text = (kyc['firmName'] ?? data['name'] ?? widget.distributorName).toString();
      _firmType = (kyc['firmType'] ?? 'Sole Proprietor').toString();
      if (!_firmTypes.contains(_firmType)) _firmType = 'Other';
      _gstController.text = (kyc['gstNo'] ?? '').toString();
      _panController.text = (kyc['panNo'] ?? '').toString();
      _phoneController.text = (kyc['phone'] ?? '').toString();
      _emailController.text = (kyc['email'] ?? '').toString();
      _addressController.text = (kyc['registeredAddress'] ?? '').toString();
      _gstCertificateController.text = (docs['gstCertificate'] ?? '').toString();
      _panCardController.text = (docs['panCard'] ?? '').toString();
      _addressProofController.text = (docs['addressProof'] ?? '').toString();
      _cancelledChequeController.text = (docs['cancelledCheque'] ?? '').toString();
      _additionalDocumentController.text = (docs['additionalDocument'] ?? '').toString();
    } catch (e) {
      debugPrint('KYC load error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _proprietorController.dispose();
    _firmNameController.dispose();
    _gstController.dispose();
    _panController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _gstCertificateController.dispose();
    _panCardController.dispose();
    _addressProofController.dispose();
    _cancelledChequeController.dispose();
    _additionalDocumentController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _buildKycDetails() {
    return {
      'proprietorDirectorName': _proprietorController.text.trim(),
      'firmName': _firmNameController.text.trim(),
      'firmType': _firmType,
      'gstNo': _gstController.text.trim().toUpperCase(),
      'panNo': _panController.text.trim().toUpperCase(),
      'phone': _phoneController.text.trim(),
      'email': _emailController.text.trim(),
      'registeredAddress': _addressController.text.trim(),
      'documentLinks': {
        'gstCertificate': _gstCertificateController.text.trim(),
        'panCard': _panCardController.text.trim(),
        'addressProof': _addressProofController.text.trim(),
        'cancelledCheque': _cancelledChequeController.text.trim(),
        'additionalDocument': _additionalDocumentController.text.trim(),
      },
      'submittedById': widget.submittedById,
      'submittedByName': widget.submittedByName,
      'submittedByRole': widget.submittedByRole,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Future<void> _submitKyc() async {
    if (!_formKey.currentState!.validate()) return;

    if (widget.isNewDistributorRequest && _selectedCityId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select city/territory.'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final details = _buildKycDetails();

      if (widget.isNewDistributorRequest) {
        await _db.collection('kycRequests').add({
          'type': 'new_distributor',
          'status': 'pending',
          'name': _firmNameController.text.trim(),
          'cityId': _selectedCityId,
          'cityName': _selectedCityName,
          'assignedSalesmanId': widget.submittedById,
          'assignedSalesmanName': widget.submittedByName,
          'submittedById': widget.submittedById,
          'submittedByName': widget.submittedByName,
          'submittedByRole': widget.submittedByRole,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'kycDetails': details,
        });
      } else {
        await _db.collection('distributors').doc(widget.distributorId).update({
          'kycRequired': true,
          'kycStatus': 'submitted',
          'kycDetails': details,
          'kycSubmittedAt': FieldValue.serverTimestamp(),
          'kycSubmittedById': widget.submittedById,
          'kycSubmittedByName': widget.submittedByName,
          'kycSubmittedByRole': widget.submittedByRole,
          'kycRejectionReason': FieldValue.delete(),
        });
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('KYC submitted for admin approval.'), backgroundColor: Colors.green),
      );

      if (widget.forceGate) {
        setState(() => _kycStatus = 'submitted');
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('KYC submit failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        backgroundColor: Colors.indigo[900],
        foregroundColor: Colors.white,
        title: Text(widget.isNewDistributorRequest ? 'New Distributor KYC' : 'KYC Verification'),
        automaticallyImplyLeading: !widget.forceGate,
        actions: [
          if (widget.forceGate)
            IconButton(
              tooltip: 'Logout',
              icon: const Icon(Icons.logout),
              onPressed: _logout,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildStatusCard(),
                        if (widget.isNewDistributorRequest) ...[
                          const SizedBox(height: 12),
                          _buildCityDropdown(),
                        ],
                        const SizedBox(height: 12),
                        _sectionCard(
                          title: 'Firm Details',
                          icon: Icons.business,
                          children: [
                            _requiredTextField(_firmNameController, 'Firm Name'),
                            const SizedBox(height: 12),
                            _requiredTextField(_proprietorController, 'Proprietor / Director Name'),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: _firmType,
                              decoration: const InputDecoration(labelText: 'Type of Firm', border: OutlineInputBorder()),
                              items: _firmTypes.map((type) => DropdownMenuItem(value: type, child: Text(type))).toList(),
                              onChanged: (value) => setState(() => _firmType = value ?? 'Sole Proprietor'),
                            ),
                            const SizedBox(height: 12),
                            _requiredTextField(_gstController, 'GST No.'),
                            const SizedBox(height: 12),
                            _requiredTextField(_panController, 'PAN No.'),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _sectionCard(
                          title: 'Contact Details',
                          icon: Icons.contact_phone,
                          children: [
                            _requiredTextField(_phoneController, 'Phone Number', keyboardType: TextInputType.phone),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                            ),
                            const SizedBox(height: 12),
                            _requiredTextField(_addressController, 'Registered Address', maxLines: 3),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _sectionCard(
                          title: 'Document Links',
                          icon: Icons.drive_folder_upload,
                          subtitle: 'Paste Google Drive links for now. Direct Drive upload can be connected once the Drive folder/API details are shared.',
                          children: [
                            _linkTextField(_gstCertificateController, 'GST Certificate Link'),
                            const SizedBox(height: 12),
                            _linkTextField(_panCardController, 'PAN Card Link'),
                            const SizedBox(height: 12),
                            _linkTextField(_addressProofController, 'Address Proof Link'),
                            const SizedBox(height: 12),
                            _linkTextField(_cancelledChequeController, 'Cancelled Cheque Link'),
                            const SizedBox(height: 12),
                            _linkTextField(_additionalDocumentController, 'Additional Document Link'),
                          ],
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: _submitting ? null : _submitKyc,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.indigo[900],
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: _submitting
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.verified_user_outlined),
                            label: Text(widget.isNewDistributorRequest ? 'Submit Distributor Request' : 'Submit KYC'),
                          ),
                        ),
                        if (widget.forceGate) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Your dashboard will unlock only after admin approval.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey[700]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildStatusCard() {
    final status = widget.isNewDistributorRequest ? 'pending' : _kycStatus.toLowerCase();
    Color color = Colors.orange;
    IconData icon = Icons.pending_actions;
    String title = widget.isNewDistributorRequest ? 'New distributor request' : 'KYC required';
    String message = 'Fill the details below and submit for admin approval.';

    if (status == 'submitted') {
      title = 'KYC submitted';
      message = 'Admin approval is pending. You can update and resubmit if needed.';
    } else if (status == 'rejected') {
      color = Colors.red;
      icon = Icons.report_problem_outlined;
      title = 'KYC rejected';
      message = _rejectionReason.isNotEmpty ? _rejectionReason : 'Please correct the details and submit again.';
    } else if (status == 'approved') {
      color = Colors.green;
      icon = Icons.verified;
      title = 'KYC approved';
      message = 'Your account is approved.';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
                const SizedBox(height: 4),
                Text(message, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCityDropdown() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('cities').orderBy('name').snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        return DropdownButtonFormField<String>(
          value: _selectedCityId,
          decoration: const InputDecoration(labelText: 'City / Territory', border: OutlineInputBorder()),
          items: docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return DropdownMenuItem<String>(
              value: doc.id,
              child: Text((data['name'] ?? 'Unnamed City').toString()),
            );
          }).toList(),
          onChanged: (value) {
            final selectedDoc = docs.firstWhere((doc) => doc.id == value);
            final data = selectedDoc.data() as Map<String, dynamic>;
            setState(() {
              _selectedCityId = value;
              _selectedCityName = (data['name'] ?? '').toString();
            });
          },
          validator: (value) => value == null ? 'Select city/territory' : null,
        );
      },
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
    String? subtitle,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.indigo[900]),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
            ],
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }

  TextFormField _requiredTextField(
    TextEditingController controller,
    String label, {
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      validator: (value) => value == null || value.trim().isEmpty ? '$label is required' : null,
    );
  }

  TextFormField _linkTextField(TextEditingController controller, String label) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.url,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.link),
      ),
    );
  }
}

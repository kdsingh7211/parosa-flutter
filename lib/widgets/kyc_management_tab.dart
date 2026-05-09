import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class KycManagementTab extends StatefulWidget {
  const KycManagementTab({super.key});

  @override
  State<KycManagementTab> createState() => _KycManagementTabState();
}

class _KycManagementTabState extends State<KycManagementTab> {
  final _db = FirebaseFirestore.instance;

  Future<void> _approveExistingDistributor(String distributorId) async {
    await _db.collection('distributors').doc(distributorId).update({
      'kycStatus': 'approved',
      'kycApprovedAt': FieldValue.serverTimestamp(),
      'kycRejectedAt': FieldValue.delete(),
      'kycRejectionReason': FieldValue.delete(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Distributor KYC approved.'), backgroundColor: Colors.green),
      );
    }
  }

  Future<void> _rejectExistingDistributor(String distributorId) async {
    final reason = await _askText('Reject KYC', 'Reason visible to distributor/salesman');
    if (reason == null) return;
    await _db.collection('distributors').doc(distributorId).update({
      'kycStatus': 'rejected',
      'kycRejectedAt': FieldValue.serverTimestamp(),
      'kycRejectionReason': reason.trim(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('KYC rejected.'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _approveNewDistributorRequest(DocumentSnapshot requestDoc) async {
    final request = requestDoc.data() as Map<String, dynamic>;
    final loginCode = await _askText('Approve New Distributor', 'Enter login code for this distributor');
    if (loginCode == null || loginCode.trim().isEmpty) return;

    final kycDetails = Map<String, dynamic>.from(request['kycDetails'] ?? {});
    final distributorName = (request['name'] ?? kycDetails['firmName'] ?? 'New Distributor').toString();

    await _db.runTransaction((transaction) async {
      final newDistributorRef = _db.collection('distributors').doc();
      transaction.set(newDistributorRef, {
        'name': distributorName,
        'loginCode': loginCode.trim(),
        'cityId': request['cityId'],
        'role': 'distributor',
        'sessionToken': null,
        'visibleVariantIds': <String>[],
        'kycRequired': true,
        'kycStatus': 'approved',
        'kycDetails': kycDetails,
        'kycApprovedAt': FieldValue.serverTimestamp(),
        'kycSubmittedAt': request['createdAt'] ?? FieldValue.serverTimestamp(),
        'kycSubmittedById': request['submittedById'],
        'kycSubmittedByName': request['submittedByName'],
        'kycSubmittedByRole': request['submittedByRole'],
        'assignedSalesmanId': request['assignedSalesmanId'],
        'assignedSalesmanName': request['assignedSalesmanName'],
        'createdFromKycRequestId': requestDoc.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
      transaction.update(requestDoc.reference, {
        'status': 'approved',
        'approvedAt': FieldValue.serverTimestamp(),
        'createdDistributorId': newDistributorRef.id,
        'loginCode': loginCode.trim(),
      });
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Distributor created and KYC approved.'), backgroundColor: Colors.green),
      );
    }
  }

  Future<void> _rejectNewDistributorRequest(String requestId) async {
    final reason = await _askText('Reject Distributor Request', 'Reason for rejection');
    if (reason == null) return;
    await _db.collection('kycRequests').doc(requestId).update({
      'status': 'rejected',
      'rejectionReason': reason.trim(),
      'rejectedAt': FieldValue.serverTimestamp(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Distributor request rejected.'), backgroundColor: Colors.red),
      );
    }
  }

  Future<String?> _askText(String title, String label) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: label.toLowerCase().contains('reason') ? 3 : 1,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Submit')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            child: const TabBar(
              labelColor: Colors.indigo,
              unselectedLabelColor: Colors.grey,
              indicatorColor: Colors.indigo,
              tabs: [
                Tab(icon: Icon(Icons.verified_user_outlined), text: 'Distributor KYC'),
                Tab(icon: Icon(Icons.person_add_alt_1), text: 'New Requests'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _existingDistributorKycList(),
                _newDistributorRequestsList(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _existingDistributorKycList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('distributors').where('kycRequired', isEqualTo: true).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        final docs = [...(snapshot.data?.docs ?? [])];
        if (docs.isEmpty) return _emptyState('No distributor KYC records yet.');

        docs.sort((a, b) {
          final ad = a.data() as Map<String, dynamic>;
          final bd = b.data() as Map<String, dynamic>;
          return _statusPriority(ad['kycStatus']).compareTo(_statusPriority(bd['kycStatus']));
        });

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          itemBuilder: (context, index) => _kycCard(docs[index], isRequest: false),
        );
      },
    );
  }

  Widget _newDistributorRequestsList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('kycRequests').where('type', isEqualTo: 'new_distributor').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        final docs = [...(snapshot.data?.docs ?? [])];
        if (docs.isEmpty) return _emptyState('No new distributor requests.');

        docs.sort((a, b) {
          final ad = a.data() as Map<String, dynamic>;
          final bd = b.data() as Map<String, dynamic>;
          return _statusPriority(ad['status']).compareTo(_statusPriority(bd['status']));
        });

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          itemBuilder: (context, index) => _kycCard(docs[index], isRequest: true),
        );
      },
    );
  }

  int _statusPriority(dynamic status) {
    switch ((status ?? 'pending').toString().toLowerCase()) {
      case 'submitted':
      case 'pending':
        return 0;
      case 'rejected':
        return 1;
      case 'approved':
        return 2;
      default:
        return 3;
    }
  }

  Widget _kycCard(DocumentSnapshot doc, {required bool isRequest}) {
    final data = doc.data() as Map<String, dynamic>;
    final kyc = Map<String, dynamic>.from(data['kycDetails'] ?? {});
    final docs = Map<String, dynamic>.from(kyc['documentLinks'] ?? {});
    final status = (isRequest ? data['status'] : data['kycStatus'] ?? 'pending').toString();
    final name = (data['name'] ?? kyc['firmName'] ?? 'Unnamed').toString();
    final submittedBy = (data['submittedByName'] ?? data['kycSubmittedByName'] ?? 'Self').toString();
    final cityName = (data['cityName'] ?? '').toString();

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.grey.shade200)),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: _statusColor(status).withOpacity(0.12),
          child: Icon(Icons.fact_check_outlined, color: _statusColor(status)),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text([
          'Status: ${status.toUpperCase()}',
          if (submittedBy.isNotEmpty) 'By: $submittedBy',
          if (cityName.isNotEmpty) 'City: $cityName',
        ].join(' • ')),
        trailing: _statusBadge(status),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          const Divider(),
          _detailRow('Firm Name', kyc['firmName']),
          _detailRow('Proprietor / Director', kyc['proprietorDirectorName']),
          _detailRow('Type of Firm', kyc['firmType']),
          _detailRow('GST No.', kyc['gstNo']),
          _detailRow('PAN No.', kyc['panNo']),
          _detailRow('Phone', kyc['phone']),
          _detailRow('Email', kyc['email']),
          _detailRow('Address', kyc['registeredAddress']),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Documents', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo[900])),
          ),
          _detailRow('GST Certificate', docs['gstCertificate']),
          _detailRow('PAN Card', docs['panCard']),
          _detailRow('Address Proof', docs['addressProof']),
          _detailRow('Cancelled Cheque', docs['cancelledCheque']),
          _detailRow('Additional Document', docs['additionalDocument']),
          if (_timestamp(data['createdAt'] ?? data['kycSubmittedAt']) != null)
            _detailRow('Submitted On', DateFormat('dd MMM yyyy, hh:mm a').format(_timestamp(data['createdAt'] ?? data['kycSubmittedAt'])!)),
          const SizedBox(height: 12),
          if (status.toLowerCase() != 'approved')
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => isRequest ? _rejectNewDistributorRequest(doc.id) : _rejectExistingDistributor(doc.id),
                    icon: const Icon(Icons.close),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => isRequest ? _approveNewDistributorRequest(doc) : _approveExistingDistributor(doc.id),
                    icon: const Icon(Icons.check),
                    label: Text(isRequest ? 'Approve & Create' : 'Approve'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700], foregroundColor: Colors.white),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  DateTime? _timestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    return null;
  }

  Widget _detailRow(String label, dynamic value) {
    final text = (value ?? '').toString().trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 145, child: Text(label, style: TextStyle(color: Colors.grey[700], fontSize: 12))),
          Expanded(child: SelectableText(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20), border: Border.all(color: color)),
      child: Text(status.toUpperCase(), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'submitted':
      case 'pending':
        return Colors.orange;
      default:
        return Colors.blueGrey;
    }
  }

  Widget _emptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_user_outlined, size: 72, color: Colors.grey[300]),
          const SizedBox(height: 12),
          Text(message, style: TextStyle(color: Colors.grey[600])),
        ],
      ),
    );
  }
}

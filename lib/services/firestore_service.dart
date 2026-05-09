import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math'; 

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ==========================================
  // 1. GETTERS (STREAMS & FUTURES)
  // ==========================================

  Stream<QuerySnapshot> getCategories() {
    return _db.collection('categories').orderBy('name').snapshots();
  }

  Stream<QuerySnapshot> getVariantsByCategory(String categoryId) {
    return _db.collection('variants').where('categoryId', isEqualTo: categoryId).orderBy('name').snapshots();
  }

  Stream<List<DocumentSnapshot>> getStreamedVariants() {
    return _db.collection('variants').orderBy('name').snapshots().map((snapshot) => snapshot.docs);
  }

  Future<DocumentSnapshot> getAppSettings() {
    return _db.collection('settings').doc('app_info').get();
  }

  Future<QuerySnapshot> getDistributorByCode(String code) {
    return _db.collection('distributors').where('loginCode', isEqualTo: code).limit(1).get();
  }

  Stream<QuerySnapshot> getProducts(String categoryId) {
    return _db.collection('products').where('categoryId', isEqualTo: categoryId).orderBy('name').snapshots();
  }

  Stream<QuerySnapshot> getVariants(String productId) {
    return _db.collection('variants').where('productId', isEqualTo: productId).orderBy('name').snapshots();
  }

  Stream<QuerySnapshot> getCities() {
    return _db.collection('cities').orderBy('name').snapshots();
  }

  Stream<QuerySnapshot> getDistributors(String cityId) {
    return _db.collection('distributors').where('cityId', isEqualTo: cityId).orderBy('name').snapshots();
  }

  Stream<QuerySnapshot> getAllDistributors() {
    return _db.collection('distributors').where('role', isEqualTo: 'distributor').orderBy('name').snapshots();
  }

  Stream<QuerySnapshot> getAllVariants() {
    return _db.collection('variants').orderBy('name').snapshots();
  }

  Future<DocumentSnapshot> getDistributor(String distributorId) {
    return _db.collection('distributors').doc(distributorId).get();
  }

  Future<QuerySnapshot> getPublicVariants() {
    return _db.collection('variants').where('visibility', isEqualTo: 'public').get();
  }

  Future<List<DocumentSnapshot>> getVariantsByIdsChunked(List<String> variantIds) async {
    if (variantIds.isEmpty) return [];
    List<DocumentSnapshot> allVariants = [];
    for (var i = 0; i < variantIds.length; i += 30) {
      var chunk = variantIds.sublist(i, i + 30 > variantIds.length ? variantIds.length : i + 30);
      var snapshot = await _db.collection('variants').where(FieldPath.documentId, whereIn: chunk).get();
      allVariants.addAll(snapshot.docs);
    }
    return allVariants;
  }

  Stream<QuerySnapshot> getVariantsByIds(List<String> variantIds) {
    if (variantIds.isEmpty) return const Stream.empty();
    return _db.collection('variants').where(FieldPath.documentId, whereIn: variantIds.take(30).toList()).snapshots();
  }

  Future<QuerySnapshot> getCollection(String collectionPath) {
    return _db.collection(collectionPath).get();
  }

  // ==========================================
  // 2. ANALYTICS & HEARTBEAT
  // ==========================================

  Future<void> logUserActivity(String userId, {bool isOrder = false}) async {
    final docRef = _db.collection('distributors').doc(userId);
    final now = DateTime.now();
    final dateKey = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    return _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;

      final data = snapshot.data() as Map<String, dynamic>;
      final lastReset = data['lastResetDate'] as String? ?? "";

      int newCount = 1;
      if (lastReset == dateKey) {
        newCount = (data['openedCountToday'] ?? 0) + 1;
      }

      transaction.update(docRef, {
        'lastOpenedAt': Timestamp.fromDate(now),
        'openedCountToday': newCount,
        'lastResetDate': dateKey,
        'isOnline': true,
      });

      final activityRef = docRef.collection('activity').doc(dateKey);
      transaction.set(activityRef, {
        'status': isOrder ? 'ordered' : 'opened',
        'timestamp': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  Future<void> setUserOnlineStatus(String userId, bool isOnline) {
    return _db.collection('distributors').doc(userId).update({'isOnline': isOnline});
  }

  // ==========================================
  // 3. ORDER OPERATIONS
  // ==========================================

  Stream<QuerySnapshot> getOrdersForManager() {
    return getOrdersByStatus(['Approved', 'Packed', 'Shipped']);
  }

  Future<void> placeOrder(Map<String, dynamic> orderData) async {
    final double subTotal = (orderData['subTotal'] ?? 0.0).toDouble();
    final double totalAmount = (orderData['totalAmount'] ?? 0.0).toDouble();
    final double gstAmount = (orderData['gstAmount'] ?? 0.0).toDouble();

    await _db.collection('orders').add({
      ...orderData,
      'subTotal': subTotal,
      'totalAmount': totalAmount,
      'gstAmount': gstAmount,
      'status': orderData['status'] ?? 'Processing', 
      'isOtpRequired': true, 
      'createdAt': FieldValue.serverTimestamp(),
      'orderDate': orderData['orderDate'] ?? FieldValue.serverTimestamp(),
    });

    final String? actorId = orderData['distributorId'] ?? orderData['salesmanId'];
    if (actorId != null) {
      await logUserActivity(actorId, isOrder: true);
    }
  }

  Future<void> updateOrderStatus(String orderId, String status) {
    final normalizedStatus = status.trim().toLowerCase();
    final Map<String, dynamic> updateData = {
      'status': status,
      'processedAt': FieldValue.serverTimestamp(),
    };

    // Orders should remain visible to distributor/salesman until 7 days
    // after delivery, not 7 days after ordering.
    if (normalizedStatus == 'delivered') {
      final deliveredAt = DateTime.now();
      updateData['deliveredAt'] = Timestamp.fromDate(deliveredAt);
      updateData['visibleUntil'] = Timestamp.fromDate(deliveredAt.add(const Duration(days: 7)));
    } else {
      updateData['visibleUntil'] = FieldValue.delete();
    }

    return _db.collection('orders').doc(orderId).update(updateData);
  }

  Future<void> updateOrderGst(String orderId, int percent, double amount, double total) async {
    return _db.collection('orders').doc(orderId).update({
      'gstPercent': percent,
      'gstAmount': amount,
      'totalAmount': total,
    });
  }

  Stream<QuerySnapshot> getOrdersByStatus(List<String> statuses) {
    final DateTime sevenDaysAgo = DateTime.now().subtract(const Duration(days: 7));
    return _db.collection('orders')
        .where('status', whereIn: statuses)
        .where('orderDate', isGreaterThanOrEqualTo: Timestamp.fromDate(sevenDaysAgo))
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot> getRecentOrders(String distributorId) {
    return _db.collection('orders')
        .where('distributorId', isEqualTo: distributorId)
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot> getOrdersBySalesman(String salesmanId) {
    return _db.collection('orders')
        .where('salesmanId', isEqualTo: salesmanId)
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  bool isOrderVisibleAfterDelivery(Map<String, dynamic> order) {
    final status = (order['status'] ?? '').toString().toLowerCase();
    if (status != 'delivered') return true;

    final Timestamp? visibleUntil = order['visibleUntil'] as Timestamp?;
    if (visibleUntil != null) {
      return visibleUntil.toDate().isAfter(DateTime.now());
    }

    final Timestamp? deliveredAt = order['deliveredAt'] as Timestamp?;
    if (deliveredAt == null) return true;
    return deliveredAt.toDate().add(const Duration(days: 7)).isAfter(DateTime.now());
  }

  Stream<QuerySnapshot> getOrdersBySalesmanAndDate(String salesmanId, DateTime date) {
    DateTime start = DateTime(date.year, date.month, date.day, 0, 0, 0);
    DateTime end = DateTime(date.year, date.month, date.day, 23, 59, 59);
    return _db.collection('orders')
        .where('salesmanId', isEqualTo: salesmanId)
        .where('orderDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('orderDate', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  Future<List<QueryDocumentSnapshot>> getApprovedOrdersForDate(DateTime date) async {
    DateTime start = DateTime(date.year, date.month, date.day, 0, 0, 0);
    DateTime end = DateTime(date.year, date.month, date.day, 23, 59, 59);
    final query = await _db.collection('orders')
        .where('orderDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('orderDate', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .where('status', isEqualTo: 'Approved')
        .get();
    return query.docs;
  }

  Stream<QuerySnapshot> getOrdersByDate(DateTime date) {
    DateTime start = DateTime(date.year, date.month, date.day, 0, 0, 0);
    DateTime end = DateTime(date.year, date.month, date.day, 23, 59, 59);
    return _db.collection('orders')
        .where('orderDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('orderDate', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  // ADDED: Get all active dispatch orders
  Stream<QuerySnapshot> getActiveOrders() {
    return _db.collection('orders')
        .where('status', whereIn: ['Approved', 'Packed', 'Shipped'])
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot> getDistributorOrdersByDate(String distributorId, DateTime date) {
    DateTime start = DateTime(date.year, date.month, date.day, 0, 0, 0);
    DateTime end = DateTime(date.year, date.month, date.day, 23, 59, 59);
    return _db.collection('orders')
        .where('distributorId', isEqualTo: distributorId)
        .where('orderDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('orderDate', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .orderBy('orderDate', descending: true)
        .snapshots();
  }

  // ==========================================
  // 4. WRITE OPERATIONS
  // ==========================================

  Future<void> addDocument(String collectionPath, Map<String, dynamic> data) {
    return _db.collection(collectionPath).add(data);
  }

  Future<void> updateDocument(String collectionPath, String docId, Map<String, dynamic> data) {
    return _db.collection(collectionPath).doc(docId).update(data);
  }

  Future<void> updateVariantStockStatus(String variantId, bool isOutOfStock) {
    return _db.collection('variants').doc(variantId).update({'isOutOfStock': isOutOfStock});
  }

  Future<void> deleteDocument(String collectionPath, String docId) {
    return _db.collection(collectionPath).doc(docId).delete();
  }

  Future<void> updateDistributorPermissions(String distributorId, List<String> newVariantIds) {
    return _db.collection('distributors').doc(distributorId).update({'visibleVariantIds': newVariantIds});
  }

  // ==========================================
  // 5. SYNC OPERATIONS
  // ==========================================

  Future<void> updateCategoryAndSync(String categoryId, String oldName, String newName, [String? terms]) async {
    final WriteBatch batch = _db.batch();
    Map<String, dynamic> categoryData = {'name': newName};
    if (terms != null) categoryData['termsAndConditions'] = terms;
    batch.update(_db.collection('categories').doc(categoryId), categoryData);
    if (oldName != newName) {
      final variantsSnapshot = await _db.collection('variants').where('categoryId', isEqualTo: categoryId).get();
      for (var variantDoc in variantsSnapshot.docs) {
        batch.update(variantDoc.reference, {'categoryName': newName});
      }
    }
    return batch.commit();
  }

  Future<void> updateProductAndSync(String productId, String newName, double newBasePrice) async {
    final WriteBatch batch = _db.batch();
    batch.update(_db.collection('products').doc(productId), {
      'name': newName,
      'basePrice': newBasePrice,
      'lastPriceUpdate': FieldValue.serverTimestamp(),
    });

    final variantsSnapshot = await _db.collection('variants').where('productId', isEqualTo: productId).get();
    for (var variantDoc in variantsSnapshot.docs) {
      final data = variantDoc.data();
      
      // FIX: Use 'multiplier' instead of 'unitsPerPack' for price sync
      final double multiplier = (data['multiplier'] ?? 1.0).toDouble(); 
      final double offset = (data['offset'] ?? 0.0).toDouble();
      
      final double calculatedPrice = (newBasePrice * multiplier) + offset;
      
      batch.update(variantDoc.reference, {
        'productName': newName,
        'price': calculatedPrice,
        'lastSyncedAt': FieldValue.serverTimestamp(),
      });
    }
    return batch.commit();
  }

  // ==========================================
  // 6. DATABASE CLEANUP & SAFE DELETES
  // ==========================================

  Future<void> deleteCityAndChildren(String cityId) async {
    final WriteBatch batch = _db.batch();
    final distributorsSnapshot = await _db.collection('distributors').where('cityId', isEqualTo: cityId).get();
    for (var doc in distributorsSnapshot.docs) { batch.delete(doc.reference); }
    batch.delete(_db.collection('cities').doc(cityId));
    return batch.commit();
  }

  Future<void> runGlobalDatabaseCleanup() async {
    final variantsSnapshot = await _db.collection('variants').get();
    final Set<String> existingVariantIds = variantsSnapshot.docs.map((doc) => doc.id).toSet();
    final distributorsSnapshot = await _db.collection('distributors').get();
    final WriteBatch batch = _db.batch();
    int updateCount = 0;
    for (var distDoc in distributorsSnapshot.docs) {
      final List<dynamic> currentIds = distDoc.data()['visibleVariantIds'] ?? [];
      final List<String> cleanedIds = currentIds.where((id) => existingVariantIds.contains(id)).cast<String>().toList();
      if (currentIds.length != cleanedIds.length) {
        batch.update(distDoc.reference, {'visibleVariantIds': cleanedIds});
        updateCount++;
      }
    }
    if (updateCount > 0) await batch.commit();
  }

  Future<void> deleteProductAndChildren(String productId) async {
    final WriteBatch batch = _db.batch();
    final variantsSnapshot = await _db.collection('variants').where('productId', isEqualTo: productId).get();
    for (final variantDoc in variantsSnapshot.docs) {
      String variantId = variantDoc.id;
      final impactedDistributors = await _db.collection('distributors').where('visibleVariantIds', arrayContains: variantId).get();
      for (var dist in impactedDistributors.docs) {
        batch.update(dist.reference, {'visibleVariantIds': FieldValue.arrayRemove([variantId])});
      }
      batch.delete(variantDoc.reference);
    }
    batch.delete(_db.collection('products').doc(productId));
    return batch.commit();
  }

  Future<void> deleteCategoryAndChildren(String categoryId) async {
    final WriteBatch batch = _db.batch();
    final productsSnapshot = await _db.collection('products').where('categoryId', isEqualTo: categoryId).get();
    for (final productDoc in productsSnapshot.docs) {
      final variantsSnapshot = await _db.collection('variants').where('productId', isEqualTo: productDoc.id).get();
      for (final variantDoc in variantsSnapshot.docs) {
        String vId = variantDoc.id;
        final impactedDistributors = await _db.collection('distributors').where('visibleVariantIds', arrayContains: vId).get();
        for (var dist in impactedDistributors.docs) {
          batch.update(dist.reference, {'visibleVariantIds': FieldValue.arrayRemove([vId])});
        }
        batch.delete(variantDoc.reference);
      }
      batch.delete(productDoc.reference);
    }
    batch.delete(_db.collection('categories').doc(categoryId));
    return batch.commit();
  }

  // ==========================================
  // 7. DRIVER & DELIVERY OPERATIONS
  // ==========================================

  Stream<QuerySnapshot> getAllDrivers() {
    return _db.collection('distributors').where('role', isEqualTo: 'driver').orderBy('name').snapshots();
  }

  Future<void> shipOrderWithDriver(String orderId, String driverId, String driverName) {
    String randomOtp = (Random().nextInt(9000) + 1000).toString();
    return _db.collection('orders').doc(orderId).update({
      'status': 'Shipped',
      'driverId': driverId,
      'driverName': driverName,
      'deliveryOtp': randomOtp,
      'shippedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot> getDriverActiveOrders(String driverId) {
    return _db.collection('orders').where('driverId', isEqualTo: driverId).where('status', isEqualTo: 'Shipped').orderBy('shippedAt', descending: true).snapshots();
  }

  // ==========================================
  // 8. KYC OPERATIONS
  // ==========================================

  Future<bool> isDistributorKycApproved(String distributorId) async {
    final doc = await _db.collection('distributors').doc(distributorId).get();
    final data = doc.data();
    if (data == null) return true;
    final bool kycRequired = data['kycRequired'] == true;
    final String status = (data['kycStatus'] ?? 'not_required').toString().toLowerCase();
    return !kycRequired || status == 'approved';
  }

  Stream<QuerySnapshot> getSalespeople() {
    return _db.collection('distributors').where('role', isEqualTo: 'salesman').snapshots();
  }

  Stream<QuerySnapshot> getAssignedKycDistributors(String salesmanId) {
    return _db.collection('distributors')
        .where('assignedSalesmanId', isEqualTo: salesmanId)
        .where('kycRequired', isEqualTo: true)
        .snapshots();
  }

  Stream<QuerySnapshot> getKycRequestsBySalesman(String salesmanId) {
    return _db.collection('kycRequests')
        .where('submittedById', isEqualTo: salesmanId)
        .snapshots();
  }

}
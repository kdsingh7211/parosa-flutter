import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class UserActivityCalendar extends StatefulWidget {
  final String userId;
  final String userName;

  const UserActivityCalendar({
    super.key, 
    required this.userId, 
    required this.userName
  });

  @override
  State<UserActivityCalendar> createState() => _UserActivityCalendarState();
}

class _UserActivityCalendarState extends State<UserActivityCalendar> {
  // Stores raw activity (e.g., 'ordered', 'opened')
  Map<DateTime, String> _activityMap = {};
  
  // Deduction logic: Was there an order placed by a salesman on this day?
  Map<DateTime, bool> _isSalesmanActivityDay = {}; 
  
  bool _isLoading = true;
  DateTime _focusedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    _fetchAndDeductActivity();
  }

  Future<void> _fetchAndDeductActivity() async {
    try {
      // 1. Fetch the activity collection for the user
      final activitySnapshot = await FirebaseFirestore.instance
          .collection('distributors')
          .doc(widget.userId)
          .collection('activity')
          .get();

      // 2. Fetch orders for this distributor to identify who actually placed them
      final ordersSnapshot = await FirebaseFirestore.instance
          .collection('orders')
          .where('distributorId', isEqualTo: widget.userId)
          .get();

      Map<DateTime, String> tempActivity = {};
      Map<DateTime, bool> tempSalesmanDays = {};

      // Analyze orders to see which days have Salesman-led activity
      for (var doc in ordersSnapshot.docs) {
        final data = doc.data();
        final timestamp = data['orderDate'] as Timestamp?;
        if (timestamp != null) {
          DateTime date = timestamp.toDate();
          DateTime norm = DateTime(date.year, date.month, date.day);
          
          // DEDUCTION: If salesmanId exists and is NOT the distributorId, 
          // then activity on this day was triggered by a salesman.
          if (data['salesmanId'] != null && data['salesmanId'] != widget.userId) {
            tempSalesmanDays[norm] = true;
          }
        }
      }

      // Process the raw activity records
      for (var doc in activitySnapshot.docs) {
        try {
          DateTime date = DateTime.parse(doc.id);
          DateTime normalizedDate = DateTime(date.year, date.month, date.day);
          tempActivity[normalizedDate] = doc['status'] ?? 'opened';
        } catch (e) {
          debugPrint("Error parsing date ${doc.id}: $e");
        }
      }

      if (mounted) {
        setState(() {
          _activityMap = tempActivity;
          _isSalesmanActivityDay = tempSalesmanDays;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching activity: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("${widget.userName}'s History", overflow: TextOverflow.ellipsis),
        backgroundColor: Colors.indigo[900],
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800), 
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  child: Column(
                    children: [
                      _buildHeaderStats(),
                      _buildLegend(),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: TableCalendar(
                          firstDay: DateTime.utc(2024, 1, 1),
                          lastDay: DateTime.now().add(const Duration(days: 1)),
                          focusedDay: _focusedDay,
                          calendarFormat: CalendarFormat.month,
                          startingDayOfWeek: StartingDayOfWeek.monday,
                          headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
                          calendarBuilders: CalendarBuilders(
                            defaultBuilder: (context, day, focusedDay) => _buildCustomDayCell(day),
                            todayBuilder: (context, day, focusedDay) => _buildCustomDayCell(day, isToday: true),
                            outsideBuilder: (context, day, focusedDay) => Opacity(
                              opacity: 0.3,
                              child: _buildCustomDayCell(day),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildHeaderStats() {
    // Correctly count actual "User Opens" by filtering out salesman-only days
    int actualOpens = 0;
    _activityMap.forEach((date, status) {
      if (status == 'opened' && !(_isSalesmanActivityDay[date] ?? false)) {
        actualOpens++;
      }
    });

    return Container(
      width: double.infinity,
      color: Colors.indigo[900],
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statColumn(actualOpens.toString(), "Actual App Opens"),
          _statColumn(_isSalesmanActivityDay.length.toString(), "Salesman Orders"),
        ],
      ),
    );
  }

  Widget _statColumn(String value, String label) {
    return Column(children: [
      Text(value, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
      Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
    ]);
  }

  Widget _buildCustomDayCell(DateTime day, {bool isToday = false}) {
    final normalizedDay = DateTime(day.year, day.month, day.day);
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    
    String? status = _activityMap[normalizedDay];
    bool isSalesmanActivity = _isSalesmanActivityDay[normalizedDay] ?? false;

    Color bgColor = Colors.transparent;
    Color textColor = Colors.black87;

    // LOGIC FIX: Check if it's salesman activity first
    if (isSalesmanActivity) {
      bgColor = Colors.yellow[700]!; // It was a Salesman Order
      textColor = Colors.black;
    } else if (status == 'opened') {
      bgColor = Colors.indigo[100]!; // Actual Customer Login
      textColor = Colors.indigo[900]!;
    } else if (normalizedDay.isBefore(today) && status == null) {
      bgColor = Colors.red[50]!; // Missed Day
      textColor = Colors.red[900]!;
    }

    return Container(
      margin: const EdgeInsets.all(3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: isToday ? Border.all(color: Colors.indigo[900]!, width: 2) : null,
      ),
      child: Text('${day.day}', style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildLegend() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 8,
        children: [
          _legendItem(Colors.indigo[100]!, "Customer Login"),
          _legendItem(Colors.yellow[700]!, "Salesman Order"),
          _legendItem(Colors.red[50]!, "Missed"),
        ],
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 14, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
    ]);
  }
}
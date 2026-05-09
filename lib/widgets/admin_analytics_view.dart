import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'user_activity_calendar.dart';

class AdminAnalyticsView extends StatelessWidget {
  const AdminAnalyticsView({super.key});

  Color _getRowColor(DateTime? lastOpened) {
    if (lastOpened == null) return Colors.red.shade50;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lastDate = DateTime(lastOpened.year, lastOpened.month, lastOpened.day);
    final difference = today.difference(lastDate).inDays;

    if (difference >= 3) return Colors.red.shade50; 
    if (difference >= 1) return Colors.orange.shade50; 
    return Colors.white; 
  }

  int _calculateInactiveDays(DateTime? lastOpened) {
    if (lastOpened == null) return 99;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lastDate = DateTime(lastOpened.year, lastOpened.month, lastOpened.day);
    return today.difference(lastDate).inDays;
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: DefaultTabController(
          key: const PageStorageKey('inner_analytics_tabs'), // FIXED: Prevents conflict with parent tabs
          length: 2,
          child: Column(
            children: [
              Container(
                color: Colors.white,
                child: TabBar(
                  labelColor: Colors.indigo[900], // Matches Dashboard
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: Colors.amber, // Matches Dashboard indicator
                  indicatorWeight: 3,
                  tabs: [
                    Tab(icon: Icon(Icons.store_outlined), text: "Distributors"),
                    Tab(icon: Icon(Icons.badge_outlined), text: "Salesmen"),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _buildUserList('distributor'),
                    _buildUserList('salesman'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserList(String role) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('distributors')
          .where('role', isEqualTo: role)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text("Error loading data"));
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final users = snapshot.data!.docs;
        if (users.isEmpty) return Center(child: Text("No ${role}s found"));

        return LayoutBuilder(
          builder: (context, constraints) {
            bool isMobile = constraints.maxWidth < 600;

            return Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  color: Colors.grey[200],
                  child: Row(
                    children: [
                      Expanded(flex: isMobile ? 3 : 4, child: _headerText("USER NAME")),
                      Expanded(child: Center(child: _headerText("STATUS"))),
                      Expanded(child: Center(child: _headerText("TODAY"))),
                      Expanded(child: Center(child: _headerText("LAST ACT"))),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: users.length,
                    separatorBuilder: (context, index) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final data = users[index].data() as Map<String, dynamic>;
                      final userId = users[index].id;
                      final String name = data['name'] ?? 'Unknown';
                      final DateTime? lastOpened = (data['lastOpenedAt'] as Timestamp?)?.toDate();
                      final bool isOnline = data['isOnline'] ?? false;
                      final int openedToday = data['openedCountToday'] ?? 0;
                      final int inactiveDays = _calculateInactiveDays(lastOpened);

                      return InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => UserActivityCalendar(userId: userId, userName: name),
                          ),
                        ),
                        child: Container(
                          color: _getRowColor(lastOpened),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                          child: Row(
                            children: [
                              Expanded(
                                flex: isMobile ? 3 : 4,
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: isMobile ? 14 : 16,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Icon(
                                  isOnline ? Icons.circle : Icons.circle_outlined,
                                  color: isOnline ? Colors.green : Colors.grey[300],
                                  size: 14,
                                ),
                              ),
                              Expanded(
                                child: Center(
                                  child: Text(
                                    "$openedToday",
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Center(
                                  child: Text(
                                    inactiveDays == 0 ? "Today" : "${inactiveDays}d ago",
                                    style: TextStyle(
                                      color: inactiveDays >= 3 ? Colors.red : Colors.black87,
                                      fontSize: 12,
                                      fontWeight: inactiveDays >= 1 ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _headerText(String text) {
    return Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.black54),
    );
  }
}
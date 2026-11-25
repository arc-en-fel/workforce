/// Manager Dashboard - Team-focused view of key metrics
library manager_dashboard;

import 'package:flutter/material.dart';
import '../../data/models/report_models.dart';
import '../../data/services/report_service.dart';

class ManagerDashboardScreen extends StatefulWidget {
  final String companyId;
  final String managerId;
  final String companyName;

  const ManagerDashboardScreen({
    Key? key,
    required this.companyId,
    required this.managerId,
    required this.companyName,
  }) : super(key: key);

  @override
  State<ManagerDashboardScreen> createState() => _ManagerDashboardScreenState();
}

class _ManagerDashboardScreenState extends State<ManagerDashboardScreen> {
  late ReportService _reportService;
  List<AttendanceReportRow> _teamAttendance = [];
  List<LeaveReportRow> _teamLeave = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(supabase: null);
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);
    try {
      final startDate = DateTime.now().subtract(const Duration(days: 30));
      final endDate = DateTime.now();

      final attendance = await _reportService.getAttendanceReport(
        companyId: widget.companyId,
        startDate: startDate,
        endDate: endDate,
      );

      final leave = await _reportService.getLeaveReport(
        companyId: widget.companyId,
        startDate: startDate,
        endDate: endDate,
      );

      setState(() {
        _teamAttendance = attendance;
        _teamLeave = leave;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Team Dashboard'),
        centerTitle: true,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Team Summary Cards
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    children: [
                      _buildMetricCard(
                        'Team Members',
                        _teamAttendance.length.toString(),
                        Icons.people,
                        Colors.blue,
                      ),
                      _buildMetricCard(
                        'Present Today',
                        _calculatePresentToday().toString(),
                        Icons.check_circle,
                        Colors.green,
                      ),
                      _buildMetricCard(
                        'Absent Today',
                        _calculateAbsentToday().toString(),
                        Icons.cancel,
                        Colors.red,
                      ),
                      _buildMetricCard(
                        'On Leave',
                        _calculateOnLeave().toString(),
                        Icons.calendar_month,
                        Colors.orange,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Attendance Section
                  const Text(
                    'Team Attendance (Last 30 Days)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _buildAttendanceStat(
                            'Average Attendance',
                            _calculateAverageAttendance().toStringAsFixed(1) + '%',
                          ),
                          const Divider(),
                          _buildAttendanceStat(
                            'Total Present',
                            _teamAttendance
                                .fold<int>(0, (sum, row) => sum + row.presentDays)
                                .toString(),
                          ),
                          const Divider(),
                          _buildAttendanceStat(
                            'Total Absent',
                            _teamAttendance
                                .fold<int>(0, (sum, row) => sum + row.absentDays)
                                .toString(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Leave Balance Section
                  const Text(
                    'Team Leave Balance',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  ..._buildLeaveTypeCards(),

                  const SizedBox(height: 24),

                  // Pending Approvals Section
                  const Text(
                    'Pending Approvals',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.pending_actions),
                      title: const Text('Leave Requests'),
                      subtitle: const Text('Awaiting your approval'),
                      trailing: const Icon(Icons.arrow_forward),
                      onTap: () {
                        Navigator.pushNamed(context, '/leave/pending');
                      },
                    ),
                  ),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.trending_down),
                      title: const Text('Advance Requests'),
                      subtitle: const Text('Pending manager review'),
                      trailing: const Icon(Icons.arrow_forward),
                      onTap: () {
                        Navigator.pushNamed(context, '/advances/pending');
                      },
                    ),
                  ),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.receipt),
                      title: const Text('Expense Claims'),
                      subtitle: const Text('Awaiting your review'),
                      trailing: const Icon(Icons.arrow_forward),
                      onTap: () {
                        Navigator.pushNamed(context, '/expenses/pending');
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  int _calculatePresentToday() {
    // In a real app, this would check today's attendance
    return _teamAttendance.length;
  }

  int _calculateAbsentToday() {
    // In a real app, this would check today's absences
    return 0;
  }

  int _calculateOnLeave() {
    // In a real app, this would check active leaves for today
    return 0;
  }

  double _calculateAverageAttendance() {
    if (_teamAttendance.isEmpty) return 0;
    final total = _teamAttendance.fold<double>(
      0,
      (sum, row) => sum + row.attendancePercentage,
    );
    return total / _teamAttendance.length;
  }

  List<Widget> _buildLeaveTypeCards() {
    final leaveTypes = <String, (double, double)>{};
    for (final row in _teamLeave) {
      final key = row.leaveType;
      if (leaveTypes.containsKey(key)) {
        final (used, remaining) = leaveTypes[key]!;
        leaveTypes[key] = (used + row.usedDays, remaining + row.remainingDays);
      } else {
        leaveTypes[key] = (row.usedDays, row.remainingDays);
      }
    }

    return leaveTypes.entries.map((entry) {
      final (used, remaining) = entry.value;
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          title: Text(entry.key),
          subtitle: Text(
            'Used: ${used.toStringAsFixed(1)} / Remaining: ${remaining.toStringAsFixed(1)}',
          ),
          trailing: Text(
            (used + remaining).toStringAsFixed(0),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      );
    }).toList();
  }

  Widget _buildMetricCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      elevation: 2,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: color.withOpacity(0.1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceStat(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 14),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

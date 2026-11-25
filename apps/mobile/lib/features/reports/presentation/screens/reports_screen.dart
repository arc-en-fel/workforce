/// Phase 8: Reports and Dashboards UI
library reports_screen;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/models/report_models.dart';
import '../../data/services/report_service.dart';

// ============================================================================
// ADMIN DASHBOARD
// ============================================================================

class AdminDashboardScreen extends StatefulWidget {
  final String companyId;
  final String companyName;

  const AdminDashboardScreen({
    Key? key,
    required this.companyId,
    required this.companyName,
  }) : super(key: key);

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late ReportService _reportService;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(supabase: null); // Will be injected via context
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Summary Cards
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              children: [
                _buildSummaryCard(
                  'Total Employees',
                  '245',
                  Icons.people,
                  Colors.blue,
                ),
                _buildSummaryCard(
                  'Payroll This Period',
                  formatCurrency(2500000),
                  Icons.attach_money,
                  Colors.green,
                ),
                _buildSummaryCard(
                  'Pending Approvals',
                  '12',
                  Icons.pending_actions,
                  Colors.orange,
                ),
                _buildSummaryCard(
                  'Outstanding Advances',
                  formatCurrency(450000),
                  Icons.trending_down,
                  Colors.red,
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
              'Quick Links',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildQuickLink(
                  'Attendance Report',
                  'View attendance trends',
                  Icons.check_circle,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AttendanceReportScreen(
                        companyId: widget.companyId,
                      ),
                    ),
                  ),
                ),
                _buildQuickLink(
                  'Leave Report',
                  'Leave balances and usage',
                  Icons.calendar_month,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => LeaveReportScreen(
                        companyId: widget.companyId,
                      ),
                    ),
                  ),
                ),
                _buildQuickLink(
                  'Payroll Report',
                  'Salary and allowances',
                  Icons.receipt_long,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => PayrollReportScreen(
                        companyId: widget.companyId,
                      ),
                    ),
                  ),
                ),
                _buildQuickLink(
                  'Loans & Advances',
                  'Outstanding balances',
                  Icons.credit_card,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => LoanAdvanceReportScreen(
                        companyId: widget.companyId,
                      ),
                    ),
                  ),
                ),
                _buildQuickLink(
                  'Expense Report',
                  'Submitted and approved',
                  Icons.receipt,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ExpenseReportScreen(
                        companyId: widget.companyId,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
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
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickLink(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.arrow_forward),
          onTap: onTap,
        ),
      ),
    );
  }
}

// ============================================================================
// ATTENDANCE REPORT SCREEN
// ============================================================================

class AttendanceReportScreen extends StatefulWidget {
  final String companyId;

  const AttendanceReportScreen({
    Key? key,
    required this.companyId,
  }) : super(key: key);

  @override
  State<AttendanceReportScreen> createState() => _AttendanceReportScreenState();
}

class _AttendanceReportScreenState extends State<AttendanceReportScreen> {
  late ReportService _reportService;
  List<AttendanceReportRow> _rows = [];
  AttendanceReportSummary? _summary;
  bool _isLoading = false;
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _endDate = DateTime.now();
  String? _selectedDepartment;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(supabase: null);
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    try {
      final rows = await _reportService.getAttendanceReport(
        companyId: widget.companyId,
        startDate: _startDate,
        endDate: _endDate,
        department: _selectedDepartment,
      );
      setState(() {
        _rows = rows;
        _summary = AttendanceReportSummary.fromRows(rows);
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
        title: const Text('Attendance Report'),
      ),
      body: Column(
        children: [
          // Filters
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[100],
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _pickDate(true),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Start Date',
                            border: OutlineInputBorder(),
                          ),
                          child: Text(formatDate(_startDate)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _pickDate(false),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'End Date',
                            border: OutlineInputBorder(),
                          ),
                          child: Text(formatDate(_endDate)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _loadReport,
                  child: const Text('Apply Filters'),
                ),
              ],
            ),
          ),
          // Summary
          if (_summary != null)
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.blue[50],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Summary',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStat('Present', _summary!.totalPresent.toString()),
                      _buildStat('Absent', _summary!.totalAbsent.toString()),
                      _buildStat('Late', _summary!.totalLate.toString()),
                      _buildStat(
                        'Avg %',
                        formatPercentage(_summary!.averageAttendancePercentage),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          // Report Table
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _rows.length,
                    itemBuilder: (context, index) {
                      final row = _rows[index];
                      return ListTile(
                        title: Text(row.employeeName),
                        subtitle: Text(row.department ?? 'N/A'),
                        trailing: Text(
                          formatPercentage(row.attendancePercentage),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text(row.employeeName),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildDetailRow('Present', '${row.presentDays}'),
                                  _buildDetailRow('Absent', '${row.absentDays}'),
                                  _buildDetailRow('Late', '${row.lateArrivals}'),
                                  _buildDetailRow(
                                    'Overtime',
                                    '${row.overtimeHours.toStringAsFixed(1)}h',
                                  ),
                                  _buildDetailRow(
                                    'Attendance %',
                                    formatPercentage(row.attendancePercentage),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Close'),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
    }
  }

  Widget _buildStat(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// ============================================================================
// LEAVE REPORT SCREEN
// ============================================================================

class LeaveReportScreen extends StatefulWidget {
  final String companyId;

  const LeaveReportScreen({
    Key? key,
    required this.companyId,
  }) : super(key: key);

  @override
  State<LeaveReportScreen> createState() => _LeaveReportScreenState();
}

class _LeaveReportScreenState extends State<LeaveReportScreen> {
  late ReportService _reportService;
  List<LeaveReportRow> _rows = [];
  bool _isLoading = false;
  String? _selectedLeaveType;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(supabase: null);
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    try {
      final rows = await _reportService.getLeaveReport(
        companyId: widget.companyId,
        leaveType: _selectedLeaveType,
      );
      setState(() {
        _rows = rows;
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
        title: const Text('Leave Report'),
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _rows.length,
                    itemBuilder: (context, index) {
                      final row = _rows[index];
                      return Card(
                        margin: const EdgeInsets.all(8),
                        child: ListTile(
                          title: Text(row.employeeName),
                          subtitle: Text('${row.leaveType} • ${row.remainingDays} remaining'),
                          trailing: Text(
                            '${row.usedDays}/${row.totalDays}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onTap: () => _showLeaveDetails(row),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _showLeaveDetails(LeaveReportRow row) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(row.employeeName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDetailRow('Leave Type', row.leaveType),
            _buildDetailRow('Total Days', row.totalDays.toString()),
            _buildDetailRow('Used Days', row.usedDays.toString()),
            _buildDetailRow('Remaining', row.remainingDays.toString()),
            _buildDetailRow('Pending', row.pendingRequests.toString()),
            _buildDetailRow('Approved', row.approvedRequests.toString()),
            _buildDetailRow('Rejected', row.rejectedRequests.toString()),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// ============================================================================
// PAYROLL REPORT SCREEN
// ============================================================================

class PayrollReportScreen extends StatefulWidget {
  final String companyId;

  const PayrollReportScreen({
    Key? key,
    required this.companyId,
  }) : super(key: key);

  @override
  State<PayrollReportScreen> createState() => _PayrollReportScreenState();
}

class _PayrollReportScreenState extends State<PayrollReportScreen> {
  late ReportService _reportService;
  List<PayrollReportRow> _rows = [];
  PayrollReportSummary? _summary;
  bool _isLoading = false;
  String _selectedPeriodId = '';

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(supabase: null);
    _loadReport();
  }

  Future<void> _loadReport() async {
    if (_selectedPeriodId.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      final rows = await _reportService.getPayrollReport(
        companyId: widget.companyId,
        periodId: _selectedPeriodId,
      );
      setState(() {
        _rows = rows;
        _summary = PayrollReportSummary.fromRows(rows);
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
        title: const Text('Payroll Report'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                labelText: 'Select Period',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                setState(() => _selectedPeriodId = value);
                _loadReport();
              },
            ),
          ),
          if (_summary != null)
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.green[50],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Summary',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  _buildDetailRow('Total Base Salary', formatCurrency(_summary!.totalBaseSalary)),
                  _buildDetailRow('Total Allowances', formatCurrency(_summary!.totalAllowances)),
                  _buildDetailRow('Total Deductions', formatCurrency(_summary!.totalDeductions)),
                  _buildDetailRow('Total Net Salary', formatCurrency(_summary!.totalNetSalary)),
                ],
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _rows.length,
                    itemBuilder: (context, index) {
                      final row = _rows[index];
                      return Card(
                        margin: const EdgeInsets.all(8),
                        child: ListTile(
                          title: Text(row.employeeName),
                          subtitle: Text('${formatCurrency(row.baseSalary)} base'),
                          trailing: Text(
                            formatCurrency(row.netSalary),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// ============================================================================
// LOAN & ADVANCE REPORT SCREEN
// ============================================================================

class LoanAdvanceReportScreen extends StatefulWidget {
  final String companyId;

  const LoanAdvanceReportScreen({
    Key? key,
    required this.companyId,
  }) : super(key: key);

  @override
  State<LoanAdvanceReportScreen> createState() => _LoanAdvanceReportScreenState();
}

class _LoanAdvanceReportScreenState extends State<LoanAdvanceReportScreen>
    with SingleTickerProviderStateMixin {
  late ReportService _reportService;
  late TabController _tabController;
  List<LoanReportRow> _loanRows = [];
  List<AdvanceReportRow> _advanceRows = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(supabase: null);
    _tabController = TabController(length: 2, vsync: this);
    _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() => _isLoading = true);
    try {
      final loans = await _reportService.getLoanReport(
        companyId: widget.companyId,
      );
      final advances = await _reportService.getAdvanceReport(
        companyId: widget.companyId,
      );
      setState(() {
        _loanRows = loans;
        _advanceRows = advances;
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
        title: const Text('Loans & Advances'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Loans'),
            Tab(text: 'Advances'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildLoanView(),
          _buildAdvanceView(),
        ],
      ),
    );
  }

  Widget _buildLoanView() {
    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : ListView.builder(
            itemCount: _loanRows.length,
            itemBuilder: (context, index) {
              final row = _loanRows[index];
              return Card(
                margin: const EdgeInsets.all(8),
                child: ListTile(
                  title: Text(row.employeeName),
                  subtitle: Text('${row.activeLoans} active loan(s)'),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Outstanding: ${formatCurrency(row.totalOutstanding)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        'Repaid: ${formatCurrency(row.totalRepaid)}',
                        style: const TextStyle(fontSize: 12, color: Colors.green),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
  }

  Widget _buildAdvanceView() {
    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : ListView.builder(
            itemCount: _advanceRows.length,
            itemBuilder: (context, index) {
              final row = _advanceRows[index];
              return Card(
                margin: const EdgeInsets.all(8),
                child: ListTile(
                  title: Text(row.employeeName),
                  subtitle: Text('${row.activeAdvances} active advance(s)'),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Outstanding: ${formatCurrency(row.totalOutstanding)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        'Repaid: ${formatCurrency(row.totalRepaid)}',
                        style: const TextStyle(fontSize: 12, color: Colors.green),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
  }
}

// ============================================================================
// EXPENSE REPORT SCREEN
// ============================================================================

class ExpenseReportScreen extends StatefulWidget {
  final String companyId;

  const ExpenseReportScreen({
    Key? key,
    required this.companyId,
  }) : super(key: key);

  @override
  State<ExpenseReportScreen> createState() => _ExpenseReportScreenState();
}

class _ExpenseReportScreenState extends State<ExpenseReportScreen> {
  late ReportService _reportService;
  List<ExpenseReportRow> _rows = [];
  bool _isLoading = false;
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _endDate = DateTime.now();
  String? _selectedStatus;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(supabase: null);
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    try {
      final rows = await _reportService.getExpenseReport(
        companyId: widget.companyId,
        startDate: _startDate,
        endDate: _endDate,
        status: _selectedStatus,
      );
      setState(() {
        _rows = rows;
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
        title: const Text('Expense Report'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        hint: const Text('Select Status'),
                        value: _selectedStatus,
                        items: const [
                          DropdownMenuItem(value: 'SUBMITTED', child: Text('Submitted')),
                          DropdownMenuItem(value: 'APPROVED', child: Text('Approved')),
                          DropdownMenuItem(value: 'REJECTED', child: Text('Rejected')),
                        ],
                        onChanged: (value) {
                          setState(() => _selectedStatus = value);
                          _loadReport();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _rows.length,
                    itemBuilder: (context, index) {
                      final row = _rows[index];
                      return Card(
                        margin: const EdgeInsets.all(8),
                        child: ListTile(
                          title: Text(row.employeeName),
                          subtitle: Text(row.category),
                          trailing: Text(
                            formatCurrency(row.totalSubmitted),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

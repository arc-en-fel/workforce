import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/models/expense_model.dart';
import '../../data/services/expense_service.dart';
import '../../../workspace/domain/models.dart';

class MyExpensesScreen extends StatefulWidget {
  final String companyId;
  final String employeeId;
  final Membership membership;

  const MyExpensesScreen({
    Key? key,
    required this.companyId,
    required this.employeeId,
    required this.membership,
  }) : super(key: key);

  @override
  State<MyExpensesScreen> createState() => _MyExpensesScreenState();
}

class _MyExpensesScreenState extends State<MyExpensesScreen> {
  late ExpenseService _expenseService;
  List<ExpenseClaim> _claims = [];
  bool _isLoading = true;
  String? _error;
  String _filterStatus = 'ALL';

  @override
  void initState() {
    super.initState();
    _expenseService = ExpenseService(null);
    _loadClaims();
  }

  Future<void> _loadClaims() async {
    try {
      setState(() => _isLoading = true);
      final claims = await _expenseService.getEmployeeExpenseClaims(
        companyId: widget.companyId,
        employeeId: widget.employeeId,
      );
      setState(() {
        _claims = claims;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Failed to load claims: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  List<ExpenseClaim> get _filteredClaims {
    if (_filterStatus == 'ALL') return _claims;
    return _claims.where((c) => c.status == _filterStatus).toList();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'DRAFT':
        return Colors.grey;
      case 'SUBMITTED':
      case 'PENDING_REVIEW':
        return Colors.orange;
      case 'APPROVED':
        return Colors.green;
      case 'REJECTED':
        return Colors.red;
      case 'REIMBURSED':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'PENDING_REVIEW':
        return 'Pending Review';
      default:
        return status.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Expense Claims'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadClaims,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_error!),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadClaims,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // Filter chips
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            FilterChip(
                              label: const Text('All'),
                              selected: _filterStatus == 'ALL',
                              onSelected: (selected) => setState(
                                () => _filterStatus = 'ALL',
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: const Text('Draft'),
                              selected: _filterStatus == 'DRAFT',
                              onSelected: (selected) => setState(
                                () => _filterStatus = 'DRAFT',
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: const Text('Submitted'),
                              selected: _filterStatus == 'SUBMITTED',
                              onSelected: (selected) => setState(
                                () => _filterStatus = 'SUBMITTED',
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: const Text('Approved'),
                              selected: _filterStatus == 'APPROVED',
                              onSelected: (selected) => setState(
                                () => _filterStatus = 'APPROVED',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // List
                    Expanded(
                      child: _filteredClaims.isEmpty
                          ? Center(
                              child: Text(
                                _filterStatus == 'ALL'
                                    ? 'No expense claims'
                                    : 'No claims with status: ${_statusLabel(_filterStatus)}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            )
                          : ListView.builder(
                              itemCount: _filteredClaims.length,
                              itemBuilder: (context, index) {
                                final claim = _filteredClaims[index];
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: ListTile(
                                    title: Text(
                                      'Rs. ${claim.totalAmount.toStringAsFixed(2)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${claim.items?.length ?? 0} items',
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          DateFormat('MMM dd, yyyy').format(
                                            claim.createdAt,
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                    trailing: Chip(
                                      label: Text(_statusLabel(claim.status)),
                                      backgroundColor:
                                          _statusColor(claim.status),
                                      labelStyle: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                    ),
                                    onTap: () {
                                      // Navigate to detail screen
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              ExpenseDetailScreen(
                                            companyId: widget.companyId,
                                            claimId: claim.id,
                                            membership: widget.membership,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => SubmitExpenseScreen(
                companyId: widget.companyId,
                employeeId: widget.employeeId,
              ),
            ),
          );
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

// Import the submit screen
import 'submit_expense_screen.dart';

class ExpenseDetailScreen extends StatefulWidget {
  final String companyId;
  final String claimId;
  final Membership membership;

  const ExpenseDetailScreen({
    Key? key,
    required this.companyId,
    required this.claimId,
    required this.membership,
  }) : super(key: key);

  @override
  State<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends State<ExpenseDetailScreen> {
  late ExpenseService _expenseService;
  ExpenseClaim? _claim;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _expenseService = ExpenseService(null);
    _loadClaim();
  }

  Future<void> _loadClaim() async {
    try {
      setState(() => _isLoading = true);
      final claim = await _expenseService.getExpenseClaim(
        companyId: widget.companyId,
        claimId: widget.claimId,
      );
      setState(() {
        _claim = claim;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Failed to load claim: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'DRAFT':
        return Colors.grey;
      case 'SUBMITTED':
      case 'PENDING_REVIEW':
        return Colors.orange;
      case 'APPROVED':
        return Colors.green;
      case 'REJECTED':
        return Colors.red;
      case 'REIMBURSED':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense Claim Details'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Text(_error!),
                )
              : _claim == null
                  ? const Center(child: Text('Claim not found'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        // Status card
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Status',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    Chip(
                                      label: Text(_claim!.status
                                          .replaceAll('_', ' ')),
                                      backgroundColor:
                                          _statusColor(_claim!.status),
                                      labelStyle: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Total Amount',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    Text(
                                      'Rs. ${_claim!.totalAmount.toStringAsFixed(2)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(color: Colors.green),
                                    ),
                                  ],
                                ),
                                if (_claim!.reviewNotes != null) ...[
                                  const SizedBox(height: 16),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Review Notes',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(_claim!.reviewNotes!),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Items
                        Text(
                          'Items (${_claim!.items?.length ?? 0})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        if (_claim!.items?.isEmpty ?? true)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text('No items'),
                            ),
                          )
                        else
                          Column(
                            children: (_claim!.items ?? [])
                                .map(
                                  (item) => Card(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment
                                                    .spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  item.description,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium,
                                                ),
                                              ),
                                              Text(
                                                'Rs. ${item.amount.toStringAsFixed(2)}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            DateFormat('MMM dd, yyyy')
                                                .format(item.expenseDate),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                      ],
                    ),
    );
  }
}

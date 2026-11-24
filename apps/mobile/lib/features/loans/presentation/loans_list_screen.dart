import 'package:flutter/material.dart';
import '../../../services/loans_service.dart';
import '../../workspace/domain/models.dart';

class LoansListScreen extends StatefulWidget {
  const LoansListScreen({
    super.key,
    required this.membership,
    required this.loansService,
  });

  final Membership membership;
  final LoansService loansService;

  @override
  State<LoansListScreen> createState() => _LoansListScreenState();
}

class _LoansListScreenState extends State<LoansListScreen> {
  String _selectedStatus = 'ALL';
  late Future<List<dynamic>> _loansFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _loansFuture = Future<List<dynamic>>(() async {
        final loans = await widget.loansService.getCompanyLoans();
        return loans.map((l) {
          final loan = l as Map<String, dynamic>;
          // Add employee_name field if not present
          if (!loan.containsKey('employee_name')) {
            loan['employee_name'] = 'Employee';
          }
          return loan;
        }).toList();
      });
    });
  }

  List<dynamic> _filterByStatus(List<dynamic> loans) {
    if (_selectedStatus == 'ALL') {
      return loans;
    }
    return loans
        .where((l) => (l as Map<String, dynamic>)['status'] == _selectedStatus)
        .toList();
  }

  String _getStatusColor(String status) {
    switch (status) {
      case 'PENDING':
        return 'orange';
      case 'APPROVED':
        return 'blue';
      case 'DISBURSED':
        return 'green';
      case 'REJECTED':
        return 'red';
      default:
        return 'gray';
    }
  }

  bool _isPendingReview(String status) {
    return status.contains('PENDING');
  }

  String _getStatusDisplayName(String status) {
    switch (status) {
      case 'PENDING_MANAGER_REVIEW':
        return 'Awaiting Manager Review';
      case 'PENDING_ADMIN_APPROVAL':
        return 'Awaiting Admin Approval';
      case 'SUBMITTED':
        return 'Submitted';
      case 'APPROVED':
        return 'Approved';
      case 'ACTIVE':
        return 'Active';
      case 'REJECTED':
        return 'Rejected';
      case 'CANCELLED':
        return 'Cancelled';
      case 'CLOSED':
        return 'Closed';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Loans Management'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                'ALL',
                'PENDING',
                'APPROVED',
                'DISBURSED',
                'REJECTED',
              ]
                  .map((status) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FilterChip(
                          label: Text(status),
                          selected: _selectedStatus == status,
                          onSelected: (selected) {
                            setState(() {
                              _selectedStatus = selected ? status : 'ALL';
                            });
                          },
                        ),
                      ))
                  .toList(),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<dynamic>>(
              future: _loansFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Error: ${snapshot.error}'),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _reload,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }

                final allLoans = snapshot.data ?? [];
                final loans = _filterByStatus(allLoans);

                if (loans.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 64,
                          color: Colors.grey[300],
                        ),
                        const SizedBox(height: 16),
                        const Text('No loans found'),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: loans.length,
                  padding: const EdgeInsets.all(16),
                  itemBuilder: (context, index) {
                    final loan = loans[index] as Map<String, dynamic>;
                    final status = loan['status'] as String? ?? 'UNKNOWN';
                    final principal =
                        loan['approved_principal_amount'] as num? ?? 0;
                    final employeeName =
                        loan['employee_name'] as String? ?? 'Unknown';
                    final term = loan['approved_months'] as int? ?? 0;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        title: Text(employeeName),
                        subtitle: Text(
                          'Principal: ₹${principal.toStringAsFixed(2)} - $term months',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _getStatusColor(status) == 'orange'
                                ? Colors.orange[100]
                                : _getStatusColor(status) == 'blue'
                                    ? Colors.blue[100]
                                    : _getStatusColor(status) == 'green'
                                        ? Colors.green[100]
                                        : Colors.red[100],
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: _getStatusColor(status) == 'orange'
                                  ? Colors.orange[900]
                                  : _getStatusColor(status) == 'blue'
                                      ? Colors.blue[900]
                                      : _getStatusColor(status) == 'green'
                                          ? Colors.green[900]
                                          : Colors.red[900],
                            ),
                          ),
                        ),
                        onTap: (_isPendingReview(status) || status == 'APPROVED')
                            ? () => _showLoanDetail(loan)
                            : null,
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

  void _showLoanDetail(Map<String, dynamic> loan) {
    final status = loan['status'] as String? ?? 'UNKNOWN';
    final principal = loan['approved_principal_amount'] as num? ?? 0;
    final term = loan['approved_months'] as int? ?? 0;
    final reason = loan['reason'] as String? ?? '';
    final screenContext = context;

    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Loan Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Status: $status'),
              const SizedBox(height: 12),
              Text('Principal: ₹${principal.toStringAsFixed(2)}'),
              const SizedBox(height: 8),
              Text('Term: $term months'),
              const SizedBox(height: 8),
              Text('Reason: $reason'),
            ],
          ),
        ),
        actions: [
          if (_isPendingReview(status)) ...[
            TextButton(
              onPressed: () => _approveLoan(loan),
              child: const Text('Approve'),
            ),
            TextButton(
              onPressed: () => _rejectLoan(loan),
              child: const Text('Reject'),
            ),
          ],
          if (status == 'APPROVED') ...[
            TextButton(
              onPressed: () => _disburseLoan(loan),
              child: const Text('Disburse'),
            ),
          ],
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _approveLoan(Map<String, dynamic> loan) async {
    Navigator.pop(context);

    final loanId = loan['id'] as String? ?? '';
    final principal = loan['requested_principal_amount'] as num? ?? 0;
    final screenContext = context;

    // ignore: use_build_context_synchronously
    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Approve Loan'),
        content: Text('Approve loan of ₹${principal.toStringAsFixed(2)}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              if (!mounted) return;
              try {
                await widget.loansService.approveLoanByAdmin(
                  loanId: loanId,
                  approvalReason: 'Approved by admin',
                );
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  const SnackBar(content: Text('Loan approved')),
                );
                _reload();
              } catch (e) {
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  SnackBar(content: Text('Error: $e')),
                );
              }
            },
            child: const Text('Approve'),
          ),
        ],
      ),
    );
  }

  Future<void> _rejectLoan(Map<String, dynamic> loan) async {
    Navigator.pop(context);

    final loanId = loan['id'] as String? ?? '';
    final screenContext = context;

    // ignore: use_build_context_synchronously
    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reject Loan'),
        content: const Text('Reject this loan application?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              if (!mounted) return;
              try {
                await widget.loansService.rejectLoanByAdmin(
                  loanId: loanId,
                  rejectionReason: 'Rejected by admin',
                );
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  const SnackBar(content: Text('Loan rejected')),
                );
                _reload();
              } catch (e) {
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  SnackBar(content: Text('Error: $e')),
                );
              }
            },
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  Future<void> _disburseLoan(Map<String, dynamic> loan) async {
    Navigator.pop(context);

    final loanId = loan['id'] as String? ?? '';
    final principal = loan['approved_principal_amount'] as num? ?? 0;
    final screenContext = context;

    // ignore: use_build_context_synchronously
    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disburse Loan'),
        content: Text('Disburse ₹${principal.toStringAsFixed(2)}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              if (!mounted) return;
              try {
                await widget.loansService.disburseLoanNow(
                  loanId: loanId,
                );
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  const SnackBar(content: Text('Loan disbursed')),
                );
                _reload();
              } catch (e) {
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  SnackBar(content: Text('Error: $e')),
                );
              }
            },
            child: const Text('Disburse'),
          ),
        ],
      ),
    );
  }
}

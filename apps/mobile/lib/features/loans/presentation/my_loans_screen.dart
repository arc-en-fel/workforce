import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/loans_service.dart';
import '../../../models/loan.dart';
import '../../workspace/domain/models.dart';

class MyLoansScreen extends StatefulWidget {
  const MyLoansScreen({
    super.key,
    required this.membership,
    required this.loansService,
  });

  final Membership membership;
  final LoansService loansService;

  @override
  State<MyLoansScreen> createState() => _MyLoansScreenState();
}

class _MyLoansScreenState extends State<MyLoansScreen> {
  late Future<List<LoanApplication>> _loansFuture;
  String? _expandedLoanId;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _loansFuture = widget.loansService.getEmployeeLoans(
        widget.membership.employeeId ?? widget.membership.id,
      ).then((loans) => List<LoanApplication>.from(loans));
    });
  }

  String _getStatusColor(String status) {
    switch (status) {
      case 'SUBMITTED':
        return 'orange';
      case 'PENDING_MANAGER_REVIEW':
        return 'orange';
      case 'PENDING_ADMIN_APPROVAL':
        return 'orange';
      case 'APPROVED':
        return 'blue';
      case 'DISBURSED':
        return 'green';
      case 'ACTIVE':
        return 'green';
      case 'REJECTED':
        return 'red';
      case 'CANCELLED':
        return 'gray';
      case 'CLOSED':
        return 'gray';
      default:
        return 'gray';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Loans'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.go('/loans/apply'),
        tooltip: 'Apply for Loan',
        child: const Icon(Icons.add),
      ),
      body: FutureBuilder<List<LoanApplication>>(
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

          final loans = snapshot.data ?? [];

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
                  const Text('No loans yet'),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: loans.length,
            padding: const EdgeInsets.all(16),
            itemBuilder: (context, index) {
              final loan = loans[index];
              final status = loan.status.toString().split('.').last.replaceAll('_', ' ').toUpperCase();
              final principal = loan.approvedPrincipalAmount ?? loan.principalAmount;
              final term = loan.approvedMonths ?? loan.requestedMonths;
              final reason = loan.reason;
              final loanId = loan.id;
              final isExpanded = _expandedLoanId == loanId;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    ListTile(
                      title: Text('Loan: ₹${principal.toStringAsFixed(2)}'),
                      subtitle: Text('Term: $term months'),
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
                      onTap: () {
                        setState(() {
                          _expandedLoanId = isExpanded ? null : loanId;
                        });
                      },
                    ),
                    if (isExpanded) ...[
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reason: $reason',
                              style: const TextStyle(fontSize: 13),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 12),
                            if (status == 'DISBURSED') ...[
                              const Text(
                                'Repayment Schedule:',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              FutureBuilder<List<dynamic>>(
                                future: widget.loansService
                                    .getLoanRepaymentSchedule(loanId),
                                builder: (context, scheduleSnapshot) {
                                  if (scheduleSnapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const SizedBox(
                                      height: 40,
                                      child: Center(
                                        child: CircularProgressIndicator(),
                                      ),
                                    );
                                  }

                                  final schedules =
                                      scheduleSnapshot.data ?? [];
                                  if (schedules.isEmpty) {
                                    return const Text('No schedule available');
                                  }

                                  return Column(
                                    children: schedules
                                        .take(3)
                                        .map((schedule) {
                                          final s =
                                              schedule as Map<String, dynamic>;
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 8),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                  'Month ${s['installment_number']}',
                                                  style: const TextStyle(
                                                      fontSize: 12),
                                                ),
                                                Text(
                                                  '₹${(s['total_due'] as num? ?? 0).toStringAsFixed(2)}',
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600),
                                                ),
                                              ],
                                            ),
                                          );
                                        })
                                        .toList() +
                                        (schedules.length > 3
                                            ? [
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 8),
                                                  child: Text(
                                                    'and ${schedules.length - 3} more...',
                                                    style: const TextStyle(
                                                        fontSize: 12,
                                                        fontStyle:
                                                            FontStyle.italic),
                                                  ),
                                                ),
                                              ]
                                            : []),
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
              );
            },
          );
        },
      ),
    );
  }
}

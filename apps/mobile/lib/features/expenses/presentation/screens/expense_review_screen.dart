import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/models/expense_model.dart';
import '../../data/services/expense_service.dart';
import '../../../workspace/domain/models.dart';

class ExpenseReviewScreen extends StatefulWidget {
  final String companyId;
  final Membership membership;

  const ExpenseReviewScreen({
    Key? key,
    required this.companyId,
    required this.membership,
  }) : super(key: key);

  @override
  State<ExpenseReviewScreen> createState() => _ExpenseReviewScreenState();
}

class _ExpenseReviewScreenState extends State<ExpenseReviewScreen> {
  late ExpenseService _expenseService;
  List<ExpenseClaim> _claims = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _expenseService = ExpenseService(null);
    _loadPendingClaims();
  }

  Future<void> _loadPendingClaims() async {
    try {
      setState(() => _isLoading = true);
      final claims = await _expenseService.getPendingExpenseClaims(
        companyId: widget.companyId,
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

  Color _statusColor(String status) {
    switch (status) {
      case 'SUBMITTED':
      case 'PENDING_REVIEW':
        return Colors.orange;
      case 'APPROVED':
        return Colors.green;
      case 'REJECTED':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense Claims to Review'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadPendingClaims,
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
                        onPressed: _loadPendingClaims,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _claims.isEmpty
                  ? const Center(
                      child: Text('No pending expense claims'),
                    )
                  : ListView.builder(
                      itemCount: _claims.length,
                      itemBuilder: (context, index) {
                        final claim = _claims[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: ListTile(
                            title: Text(
                              'Rs. ${claim.totalAmount.toStringAsFixed(2)}',
                              style:
                                  Theme.of(context).textTheme.titleMedium,
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${claim.items?.length ?? 0} items',
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  DateFormat('MMM dd, yyyy')
                                      .format(claim.submittedAt ?? claim.createdAt),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall,
                                ),
                              ],
                            ),
                            trailing: Chip(
                              label: Text(claim.status.replaceAll('_', ' ')),
                              backgroundColor:
                                  _statusColor(claim.status),
                              labelStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) =>
                                      ExpenseApprovalScreen(
                                        companyId: widget.companyId,
                                        claimId: claim.id,
                                        membership: widget.membership,
                                        onApprovalChanged:
                                            _loadPendingClaims,
                                      ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
    );
  }
}

class ExpenseApprovalScreen extends StatefulWidget {
  final String companyId;
  final String claimId;
  final Membership membership;
  final VoidCallback onApprovalChanged;

  const ExpenseApprovalScreen({
    Key? key,
    required this.companyId,
    required this.claimId,
    required this.membership,
    required this.onApprovalChanged,
  }) : super(key: key);

  @override
  State<ExpenseApprovalScreen> createState() => _ExpenseApprovalScreenState();
}

class _ExpenseApprovalScreenState extends State<ExpenseApprovalScreen> {
  late ExpenseService _expenseService;
  ExpenseClaim? _claim;
  bool _isLoading = true;
  bool _isProcessing = false;
  String? _error;
  late TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _expenseService = ExpenseService(null);
    _notesController = TextEditingController();
    _loadClaim();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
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

  Future<void> _approveClaim() async {
    setState(() => _isProcessing = true);
    try {
      await _expenseService.approveExpenseClaim(
        companyId: widget.companyId,
        claimId: widget.claimId,
        notes: _notesController.text.isNotEmpty
            ? _notesController.text
            : null,
      );

      if (!mounted) return;
      widget.onApprovalChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense claim approved')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _rejectClaim() async {
    if (_notesController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please provide a reason for rejection'),
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);
    try {
      await _expenseService.rejectExpenseClaim(
        companyId: widget.companyId,
        claimId: widget.claimId,
        reason: _notesController.text,
      );

      if (!mounted) return;
      widget.onApprovalChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense claim rejected')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'SUBMITTED':
      case 'PENDING_REVIEW':
        return Colors.orange;
      case 'APPROVED':
        return Colors.green;
      case 'REJECTED':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Expense Claim'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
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
                        const SizedBox(height: 24),

                        // Notes/Decision
                        Text(
                          'Notes / Decision',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _notesController,
                          decoration: const InputDecoration(
                            hintText:
                                'Add notes or reason for rejection...',
                            border: OutlineInputBorder(),
                            filled: true,
                          ),
                          maxLines: 4,
                          enabled: !_isProcessing,
                        ),
                        const SizedBox(height: 24),

                        // Action buttons
                        if (_claim!.status != 'APPROVED' &&
                            _claim!.status != 'REJECTED')
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _isProcessing ? null : _approveClaim,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                  ),
                                  child: _isProcessing
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text('Approve'),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _isProcessing
                                      ? null
                                      : _rejectClaim,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red,
                                  ),
                                  child: const Text('Reject'),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
    );
  }
}

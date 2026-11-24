import 'package:flutter/material.dart';
import '../../../services/advances_service.dart';
import '../../workspace/domain/models.dart';

class AdvancesListScreen extends StatefulWidget {
  const AdvancesListScreen({
    super.key,
    required this.membership,
    required this.advancesService,
  });

  final Membership membership;
  final AdvancesService advancesService;

  @override
  State<AdvancesListScreen> createState() => _AdvancesListScreenState();
}

class _AdvancesListScreenState extends State<AdvancesListScreen> {
  String _selectedStatus = 'ALL';
  late Future<List<dynamic>> _advancesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _advancesFuture = Future<List<dynamic>>(() async {
        final advances = await widget.advancesService.getCompanyAdvances();
        return advances.map((a) {
          final advance = a as Map<String, dynamic>;
          // Add employee_name field if not present
          if (!advance.containsKey('employee_name')) {
            advance['employee_name'] = 'Employee';
          }
          return advance;
        }).toList();
      });
    });
  }

  List<dynamic> _filterByStatus(List<dynamic> advances) {
    if (_selectedStatus == 'ALL') {
      return advances;
    }
    return advances
        .where((a) => (a as Map<String, dynamic>)['status'] == _selectedStatus)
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
      case 'DISBURSED':
        return 'Disbursed';
      case 'REJECTED':
        return 'Rejected';
      case 'CANCELLED':
        return 'Cancelled';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Advances Management'),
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
              future: _advancesFuture,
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

                final allAdvances = snapshot.data ?? [];
                final advances = _filterByStatus(allAdvances);

                if (advances.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.monetization_on_outlined,
                          size: 64,
                          color: Colors.grey[300],
                        ),
                        const SizedBox(height: 16),
                        const Text('No advances found'),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: advances.length,
                  padding: const EdgeInsets.all(16),
                  itemBuilder: (context, index) {
                    final advance = advances[index] as Map<String, dynamic>;
                    final status = advance['status'] as String? ?? 'UNKNOWN';
                    final amount = advance['requested_amount'] as num? ?? 0;
                    final employeeName =
                        advance['employee_name'] as String? ?? 'Unknown';
                    final reason = advance['reason'] as String? ?? '';

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        title: Text(employeeName),
                        subtitle: Text(
                          'Amount: ₹${amount.toStringAsFixed(2)} - $reason',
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
                            ? () => _showAdvanceDetail(advance)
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

  void _showAdvanceDetail(Map<String, dynamic> advance) {
    final status = advance['status'] as String? ?? 'UNKNOWN';
    final amount = advance['requested_amount'] as num? ?? 0;
    final approvedAmount = advance['approved_amount'] as num? ?? amount;
    final reason = advance['reason'] as String? ?? '';
    final screenContext = context;

    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Advance Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Status: $status'),
              const SizedBox(height: 12),
              Text('Requested: ₹${amount.toStringAsFixed(2)}'),
              const SizedBox(height: 8),
              Text('Approved: ₹${approvedAmount.toStringAsFixed(2)}'),
              const SizedBox(height: 8),
              Text('Reason: $reason'),
            ],
          ),
        ),
        actions: [
          if (_isPendingReview(status)) ...[
            TextButton(
              onPressed: () => _approveAdvance(advance),
              child: const Text('Approve'),
            ),
            TextButton(
              onPressed: () => _rejectAdvance(advance),
              child: const Text('Reject'),
            ),
          ],
          if (status == 'APPROVED') ...[
            TextButton(
              onPressed: () => _disburseAdvance(advance),
              child: const Text('Record Disbursement'),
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

  Future<void> _approveAdvance(Map<String, dynamic> advance) async {
    Navigator.pop(context); // Close detail dialog

    final advanceId = advance['id'] as String? ?? '';
    final amount = advance['requested_amount'] as num? ?? 0;
    final screenContext = context;

    // ignore: use_build_context_synchronously
    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Approve Advance'),
        content: Text('Approve advance of ₹${amount.toStringAsFixed(2)}?'),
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
                await widget.advancesService.approveAdvanceByAdmin(
                  advanceId: advanceId,
                  approvalReason: 'Approved by admin',
                );
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  const SnackBar(content: Text('Advance approved')),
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

  Future<void> _rejectAdvance(Map<String, dynamic> advance) async {
    Navigator.pop(context);

    final advanceId = advance['id'] as String? ?? '';
    final screenContext = context;

    // ignore: use_build_context_synchronously
    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reject Advance'),
        content: const Text('Reject this advance request?'),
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
                await widget.advancesService.rejectAdvanceByAdmin(
                  advanceId: advanceId,
                  rejectionReason: 'Rejected by admin',
                );
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  const SnackBar(content: Text('Advance rejected')),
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

  Future<void> _disburseAdvance(Map<String, dynamic> advance) async {
    Navigator.pop(context);

    final advanceId = advance['id'] as String? ?? '';
    final amount = advance['approved_amount'] as num? ?? 0;
    final screenContext = context;

    // ignore: use_build_context_synchronously
    showDialog(
      context: screenContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Record Disbursement'),
        content: Text('Disburse ₹${amount.toStringAsFixed(2)}?'),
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
                await widget.advancesService.disburseAdvanceNow(
                  advanceId: advanceId,
                );
                if (!mounted) return;
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(screenContext).showSnackBar(
                  const SnackBar(content: Text('Advance disbursed')),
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

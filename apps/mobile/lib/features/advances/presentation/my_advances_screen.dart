import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/advances_service.dart';
import '../../../models/advance.dart';
import '../../workspace/domain/models.dart';

class MyAdvancesScreen extends StatefulWidget {
  const MyAdvancesScreen({
    super.key,
    required this.membership,
    required this.advancesService,
  });

  final Membership membership;
  final AdvancesService advancesService;

  @override
  State<MyAdvancesScreen> createState() => _MyAdvancesScreenState();
}

class _MyAdvancesScreenState extends State<MyAdvancesScreen> {
  late Future<List<AdvanceRequest>> _advancesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _advancesFuture = widget.advancesService.getEmployeeAdvances(
        widget.membership.employeeId ?? widget.membership.id,
      ).then((advances) => List<AdvanceRequest>.from(advances));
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
      case 'REJECTED':
        return 'red';
      case 'CANCELLED':
        return 'gray';
      default:
        return 'gray';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Advances'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.go('/advances/request'),
        tooltip: 'Request Advance',
        child: const Icon(Icons.add),
      ),
      body: FutureBuilder<List<AdvanceRequest>>(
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

          final advances = snapshot.data ?? [];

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
                  const Text('No advance requests yet'),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: advances.length,
            padding: const EdgeInsets.all(16),
            itemBuilder: (context, index) {
              final advance = advances[index];
              final status = advance.status.toString().split('.').last.replaceAll('_', ' ').toUpperCase();
              final amount = advance.requestedAmount;
              final reason = advance.reason;
              final requestedAt = advance.submittedAt;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Amount: ₹${amount.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Container(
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
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Reason: $reason',
                        style: const TextStyle(fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Requested: $requestedAt',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

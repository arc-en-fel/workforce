import 'package:flutter/material.dart';
import '../../../services/advances_service.dart';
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
  late Future<List<dynamic>> _advancesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _advancesFuture = Future<List<dynamic>>(() async {
        final advances = await widget.advancesService.getEmployeeAdvances(
          widget.membership.employeeId ?? widget.membership.id,
        );
        return advances.map((a) {
          final advance = a as Map<String, dynamic>;
          return advance;
        }).toList();
      });
    });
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
      body: FutureBuilder<List<dynamic>>(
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
              final advance = advances[index] as Map<String, dynamic>;
              final status = advance['status'] as String? ?? 'UNKNOWN';
              final amount = advance['requested_amount'] as num? ?? 0;
              final reason = advance['reason'] as String? ?? '';
              final requestedAt = advance['requested_at'] as String? ?? '';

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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/offline_models.dart';
import '../domain/sync_engine.dart';

class SyncQueueScreen extends StatefulWidget {
  final Membership membership;

  const SyncQueueScreen({
    super.key,
    required this.membership,
  });

  @override
  State<SyncQueueScreen> createState() =>
      _SyncQueueScreenState();
}

class _SyncQueueScreenState
    extends State<SyncQueueScreen> {
  @override
  Widget build(BuildContext context) {
    return WorkspacePage(
      children: [
        Row(
          mainAxisAlignment:
              MainAxisAlignment.spaceBetween,
          children: [
            PageHeader(
              title: 'Sync Queue',
              subtitle:
                  'Pending attendance operations',
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () =>
                  Navigator.of(context).pop(),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Consumer<SyncEngine>(
          builder: (context, syncEngine, _) {
            return _buildStatusSection(syncEngine);
          },
        ),
        const SizedBox(height: 24),
        Consumer<SyncEngine>(
          builder: (context, syncEngine, _) {
            return _buildQueueSection(
                context, syncEngine);
          },
        ),
      ],
    );
  }

  Widget _buildStatusSection(
      SyncEngine syncEngine) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.grey[300]!,
        ),
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment:
                MainAxisAlignment
                    .spaceBetween,
            children: [
              Text(
                'Status',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(
                      fontWeight:
                          FontWeight.bold,
                    ),
              ),
              Chip(
                label: Text(
                  syncEngine.status.name
                      .toUpperCase(),
                ),
                backgroundColor:
                    _getStatusColor(
                        syncEngine.status,
                        syncEngine.isOnline),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment:
                MainAxisAlignment
                    .spaceBetween,
            children: [
              Text(
                'Connection',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(
                      fontWeight:
                          FontWeight.bold,
                    ),
              ),
              Chip(
                label: Text(
                  syncEngine.isOnline
                      ? 'Online'
                      : 'Offline',
                ),
                backgroundColor: syncEngine.isOnline
                    ? Colors.green[100]
                    : Colors.grey[300],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment:
                MainAxisAlignment
                    .spaceBetween,
            children: [
              Text(
                'Pending Operations',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(
                      fontWeight:
                          FontWeight.bold,
                    ),
              ),
              Text(
                '${syncEngine.pendingCount}',
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge!
                    .copyWith(
                      fontWeight:
                          FontWeight.bold,
                      color: Colors.blue,
                    ),
              ),
            ],
          ),
          if (syncEngine.isOnline &&
              syncEngine.status ==
                  SyncStatus.failed)
            Padding(
              padding: const EdgeInsets.only(
                  top: 16),
              child: ElevatedButton.icon(
                onPressed: () {
                  syncEngine.manualRetry();
                },
                icon: const Icon(Icons.refresh),
                label:
                    const Text('Retry Sync'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQueueSection(
    BuildContext context,
    SyncEngine syncEngine,
  ) {
    return FutureBuilder<
        (
          List<PendingCheckIn>,
          List<PendingCheckOut>
        )>(
      future: Future.wait([
        syncEngine.getPendingCheckIns(),
        syncEngine.getPendingCheckOuts(),
      ]).then((values) =>
          (
            values[0] as List<PendingCheckIn>,
            values[1] as List<PendingCheckOut>
          )),
      builder: (context, snapshot) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child:
                CircularProgressIndicator(),
          );
        }

        if (!snapshot.hasData ||
            (snapshot.data!.$1.isEmpty &&
                snapshot.data!.$2.isEmpty)) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 48,
                    color: Colors.green[300],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No pending operations',
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge,
                  ),
                ],
              ),
            ),
          );
        }

        final checkIns = snapshot.data!.$1;
        final checkOuts = snapshot.data!.$2;

        return Column(
          children: [
            if (checkIns.isNotEmpty)
              _buildOperationsSection(
                context,
                'Check-Ins',
                checkIns
                    .map((ci) =>
                        _CheckInItem(
                          checkIn: ci,
                        ))
                    .toList(),
              ),
            if (checkIns.isNotEmpty &&
                checkOuts.isNotEmpty)
              const SizedBox(height: 24),
            if (checkOuts.isNotEmpty)
              _buildOperationsSection(
                context,
                'Check-Outs',
                checkOuts
                    .map((co) =>
                        _CheckOutItem(
                          checkOut: co,
                        ))
                    .toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildOperationsSection(
    BuildContext context,
    String title,
    List<Widget> items,
  ) {
    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleMedium!
              .copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 12),
        ListView.separated(
          shrinkWrap: true,
          physics:
              const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          separatorBuilder: (_, _) =>
              const SizedBox(height: 12),
          itemBuilder: (_, index) =>
              items[index],
        ),
      ],
    );
  }

  Color _getStatusColor(
      SyncStatus status, bool isOnline) {
    if (!isOnline) {
      return Colors.grey[300]!;
    }
    return switch (status) {
      SyncStatus.synced =>
        Colors.green[100]!,
      SyncStatus.syncing =>
        Colors.blue[100]!,
      SyncStatus.failed =>
        Colors.red[100]!,
      SyncStatus.pending =>
        Colors.orange[100]!,
    };
  }
}

class _CheckInItem extends StatelessWidget {
  final PendingCheckIn checkIn;

  const _CheckInItem({
    required this.checkIn,
  });

  @override
  Widget build(BuildContext context) {
    return _buildOperationCard(
      context,
      title: 'Check-In',
      timestamp: checkIn.timestamp,
      status: checkIn.status,
      location: checkIn.location,
      retryCount: checkIn.retryCount,
      errorMessage: checkIn.errorMessage,
    );
  }
}

class _CheckOutItem extends StatelessWidget {
  final PendingCheckOut checkOut;

  const _CheckOutItem({
    required this.checkOut,
  });

  @override
  Widget build(BuildContext context) {
    return _buildOperationCard(
      context,
      title: 'Check-Out',
      timestamp: checkOut.timestamp,
      status: checkOut.status,
      location: checkOut.location,
      retryCount: checkOut.retryCount,
      errorMessage: checkOut.errorMessage,
    );
  }
}

Widget _buildOperationCard(
  BuildContext context, {
  required String title,
  required DateTime timestamp,
  required String status,
  String? location,
  required int retryCount,
  String? errorMessage,
}) {
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border:
          Border.all(color: Colors.grey[300]!),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment:
          CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment:
              MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            Chip(
              label: Text(status),
              backgroundColor:
                  _getOperationStatusColor(
                      status),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          DateFormat('yyyy-MM-dd HH:mm:ss')
              .format(timestamp),
          style: Theme.of(context)
              .textTheme
              .bodySmall,
        ),
        if (location != null) ...[
          const SizedBox(height: 4),
          Text(
            'Location: $location',
            style: Theme.of(context)
                .textTheme
                .bodySmall,
          ),
        ],
        if (retryCount > 0) ...[
          const SizedBox(height: 4),
          Text(
            'Retry attempts: $retryCount',
            style: Theme.of(context)
                .textTheme
                .bodySmall,
          ),
        ],
        if (errorMessage != null) ...[
          const SizedBox(height: 8),
          Container(
            padding:
                const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red[50],
              borderRadius:
                  BorderRadius.circular(4),
            ),
            child: Text(
              errorMessage,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(
                    color: Colors.red[700],
                  ),
            ),
          ),
        ],
      ],
    ),
  );
}

Color _getOperationStatusColor(
    String status) {
  return switch (status) {
    'SYNCED' =>
      Colors.green[100]!,
    'SYNCING' =>
      Colors.blue[100]!,
    'FAILED' =>
      Colors.red[100]!,
    'PENDING' =>
      Colors.orange[100]!,
    _ => Colors.grey[100]!,
  };
}

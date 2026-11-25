import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/offline_models.dart';
import '../domain/sync_engine.dart';

class SyncStatusIndicator extends StatelessWidget {
  final VoidCallback? onTap;

  const SyncStatusIndicator({
    super.key,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<SyncEngine>(
      builder: (context, syncEngine, _) {
        if (syncEngine.isOnline &&
            syncEngine.status == SyncStatus.synced &&
            syncEngine.pendingCount == 0) {
          return const SizedBox.shrink();
        }

        return GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: _getBackgroundColor(
                  syncEngine.status,
                  syncEngine.isOnline),
              borderRadius:
                  BorderRadius.circular(8),
              border: Border.all(
                color: _getBorderColor(
                    syncEngine.status,
                    syncEngine.isOnline),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _getIcon(syncEngine.status,
                    syncEngine.isOnline),
                const SizedBox(width: 8),
                Text(
                  _getStatusText(
                    syncEngine.status,
                    syncEngine.isOnline,
                    syncEngine.pendingCount,
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _getTextColor(
                        syncEngine.status,
                        syncEngine.isOnline),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _getBackgroundColor(
      SyncStatus status, bool isOnline) {
    if (!isOnline) {
      return Colors.grey[100]!;
    }
    return switch (status) {
      SyncStatus.synced =>
        Colors.green[50]!,
      SyncStatus.syncing =>
        Colors.blue[50]!,
      SyncStatus.failed =>
        Colors.red[50]!,
      SyncStatus.pending =>
        Colors.orange[50]!,
    };
  }

  Color _getBorderColor(
      SyncStatus status, bool isOnline) {
    if (!isOnline) {
      return Colors.grey[300]!;
    }
    return switch (status) {
      SyncStatus.synced =>
        Colors.green[300]!,
      SyncStatus.syncing =>
        Colors.blue[300]!,
      SyncStatus.failed =>
        Colors.red[300]!,
      SyncStatus.pending =>
        Colors.orange[300]!,
    };
  }

  Color _getTextColor(
      SyncStatus status, bool isOnline) {
    if (!isOnline) {
      return Colors.grey[700]!;
    }
    return switch (status) {
      SyncStatus.synced =>
        Colors.green[700]!,
      SyncStatus.syncing =>
        Colors.blue[700]!,
      SyncStatus.failed =>
        Colors.red[700]!,
      SyncStatus.pending =>
        Colors.orange[700]!,
    };
  }

  Widget _getIcon(
      SyncStatus status, bool isOnline) {
    if (!isOnline) {
      return Icon(Icons.cloud_off_outlined,
          size: 14, color: Colors.grey[700]);
    }

    return switch (status) {
      SyncStatus.synced => Icon(Icons.check_circle,
          size: 14, color: Colors.green[700]),
      SyncStatus.syncing =>
        SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(
                Colors.blue[700]!),
          ),
        ),
      SyncStatus.failed => Icon(Icons.error_outline,
          size: 14, color: Colors.red[700]),
      SyncStatus.pending => Icon(Icons.schedule,
          size: 14, color: Colors.orange[700]),
    };
  }

  String _getStatusText(
    SyncStatus status,
    bool isOnline,
    int pendingCount,
  ) {
    if (!isOnline) {
      return 'Offline';
    }

    return switch (status) {
      SyncStatus.synced =>
        'All synced',
      SyncStatus.syncing =>
        'Syncing...',
      SyncStatus.failed =>
        'Sync failed',
      SyncStatus.pending =>
        '$pendingCount pending',
    };
  }
}

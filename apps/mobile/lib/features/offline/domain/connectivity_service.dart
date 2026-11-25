import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';

abstract class ConnectivityService {
  /// Stream of connectivity changes
  Stream<bool> get connectionStatusStream;

  /// Current connectivity status
  Future<bool> isConnected();

  /// Start monitoring connectivity
  Future<void> startMonitoring();

  /// Stop monitoring connectivity
  Future<void> stopMonitoring();
}

class ConnectivityPlusService implements ConnectivityService {
  final Connectivity _connectivity = Connectivity();
  late StreamSubscription<List<ConnectivityResult>> _subscription;
  final _connectionStatusController =
      StreamController<bool>.broadcast();

  @override
  Stream<bool> get connectionStatusStream =>
      _connectionStatusController.stream;

  @override
  Future<bool> isConnected() async {
    try {
      final result = await _connectivity.checkConnectivity();
      return result.contains(ConnectivityResult.none) == false;
    } catch (e) {
      return false;
    }
  }

  @override
  Future<void> startMonitoring() async {
    final isConnected = await this.isConnected();
    _connectionStatusController.add(isConnected);

    _subscription =
        _connectivity.onConnectivityChanged
            .listen((result) {
      final connected =
          result.contains(ConnectivityResult.none) == false;
      _connectionStatusController.add(connected);
    });
  }

  @override
  Future<void> stopMonitoring() async {
    await _subscription.cancel();
    await _connectionStatusController.close();
  }

  void dispose() {
    _connectionStatusController.close();
  }
}

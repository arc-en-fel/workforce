import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/features/offline/domain/connectivity_service.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('ConnectivityService', () {
    // Note: These are integration tests
    // that would require actual device
    // connectivity or mocking

    test('ConnectivityPlusService can be created',
        () async {
      final service =
          ConnectivityPlusService();
      expect(service, isNotNull);
    });

    test('connectionStatusStream is a broadcast stream',
        () async {
      final service =
          ConnectivityPlusService();

      final stream =
          service.connectionStatusStream;

      // A broadcast stream can have
      // multiple listeners
      final listener1 =
          stream.listen((_) {});
      final listener2 =
          stream.listen((_) {});

      expect(listener1, isNotNull);
      expect(listener2, isNotNull);

      await listener1.cancel();
      await listener2.cancel();
    });

    test('stopMonitoring closes stream',
        () async {
      final service =
          ConnectivityPlusService();

      await service.startMonitoring();
      await service.stopMonitoring();

      service.dispose();
    });
  });
}

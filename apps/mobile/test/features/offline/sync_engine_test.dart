import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:workforce_app/features/offline/domain/connectivity_service.dart';
import 'package:workforce_app/features/offline/domain/offline_models.dart';
import 'package:workforce_app/features/offline/domain/offline_repository.dart';
import 'package:workforce_app/features/offline/domain/sync_engine.dart';
import 'package:workforce_app/features/attendance/domain/attendance_repository.dart';

class MockOfflineRepository extends Mock
    implements OfflineRepository {}

class MockConnectivityService extends Mock
    implements ConnectivityService {}

class MockAttendanceRepository extends Mock
    implements AttendanceRepository {}

void main() {
  group('SyncEngine', () {
    late MockOfflineRepository
        mockOfflineRepository;
    late MockConnectivityService
        mockConnectivityService;
    late MockAttendanceRepository
        mockAttendanceRepository;
    late SyncEngine syncEngine;

    setUp(() {
      mockOfflineRepository =
          MockOfflineRepository();
      mockConnectivityService =
          MockConnectivityService();
      mockAttendanceRepository =
          MockAttendanceRepository();

      when(mockOfflineRepository
              .initialize())
          .thenAnswer((_) =>
              Future.value());
      when(mockConnectivityService
              .startMonitoring())
          .thenAnswer((_) =>
              Future.value());

      syncEngine = SyncEngine(
        offlineRepository:
            mockOfflineRepository,
        connectivityService:
            mockConnectivityService,
        attendanceRepository:
            mockAttendanceRepository,
      );
    });

    tearDown(() {
      syncEngine.dispose();
    });

    test('queueCheckIn adds to storage',
        () async {
      when(mockConnectivityService
              .isConnected())
          .thenAnswer((_) =>
              Future.value(false));
      when(mockOfflineRepository
              .addPendingCheckIn(
                  any))
          .thenAnswer((_) =>
              Future.value());
      when(mockOfflineRepository
              .addToSyncQueue(
                  any))
          .thenAnswer((_) =>
              Future.value());
      when(mockOfflineRepository
              .getPendingCount())
          .thenAnswer((_) =>
              Future.value(1));

      await syncEngine.initialize(
        companyId: 'company_1',
        employeeId: 'emp_1',
      );

      await syncEngine.queueCheckIn(
        id: 'check_in_1',
        employeeId: 'emp_1',
        timestamp: DateTime.now(),
        location: 'Office',
      );

      verify(mockOfflineRepository
              .addPendingCheckIn(
                  any))
          .called(1);
      verify(mockOfflineRepository
              .addToSyncQueue(
                  any))
          .called(1);
    });

    test('queueCheckOut adds to storage',
        () async {
      when(mockConnectivityService
              .isConnected())
          .thenAnswer((_) =>
              Future.value(false));
      when(mockOfflineRepository
              .addPendingCheckOut(
                  any))
          .thenAnswer((_) =>
              Future.value());
      when(mockOfflineRepository
              .addToSyncQueue(
                  any))
          .thenAnswer((_) =>
              Future.value());
      when(mockOfflineRepository
              .getPendingCount())
          .thenAnswer((_) =>
              Future.value(1));

      await syncEngine.initialize(
        companyId: 'company_1',
        employeeId: 'emp_1',
      );

      await syncEngine.queueCheckOut(
        id: 'check_out_1',
        checkInId: 'check_in_1',
        timestamp: DateTime.now(),
      );

      verify(mockOfflineRepository
              .addPendingCheckOut(
                  any))
          .called(1);
    });

    test('sync retry backoff is correct',
        () {
      expect(SyncEngine.retryBackoff[0],
          const Duration(seconds: 5));
      expect(SyncEngine.retryBackoff[1],
          const Duration(seconds: 15));
      expect(SyncEngine.retryBackoff[2],
          const Duration(seconds: 45));
      expect(SyncEngine.retryBackoff[3],
          const Duration(minutes: 5));
    });

    test('max retries is 10',
        () {
      expect(SyncEngine.maxRetries, 10);
    });

    test('getPendingCheckIns returns list',
        () async {
      final checkIns = [
        PendingCheckIn(
          id: 'check_in_1',
          employeeId: 'emp_1',
          timestamp: DateTime.now(),
        ),
      ];

      when(mockConnectivityService
              .isConnected())
          .thenAnswer((_) =>
              Future.value(false));
      when(mockOfflineRepository
              .getPendingCheckIns())
          .thenAnswer((_) =>
              Future.value(checkIns));
      when(mockOfflineRepository
              .getPendingCount())
          .thenAnswer((_) =>
              Future.value(1));

      await syncEngine.initialize(
        companyId: 'company_1',
        employeeId: 'emp_1',
      );

      final result = await syncEngine
          .getPendingCheckIns();

      expect(result.length, 1);
      expect(result[0].id, 'check_in_1');
    });

    test('clearFailed removes failed operations',
        () async {
      final failedCheckIn =
          PendingCheckIn(
        id: 'check_in_1',
        employeeId: 'emp_1',
        timestamp: DateTime.now(),
      );
      failedCheckIn.status = 'FAILED';

      when(mockConnectivityService
              .isConnected())
          .thenAnswer((_) =>
              Future.value(false));
      when(mockOfflineRepository
              .getPendingCheckIns())
          .thenAnswer((_) =>
              Future.value([
                failedCheckIn
              ]));
      when(mockOfflineRepository
              .getPendingCheckOuts())
          .thenAnswer((_) =>
              Future.value([]));
      when(mockOfflineRepository
              .deletePendingCheckIn(
                  'check_in_1'))
          .thenAnswer((_) =>
              Future.value());
      when(mockOfflineRepository
              .getPendingCount())
          .thenAnswer((_) =>
              Future.value(0));

      await syncEngine.initialize(
        companyId: 'company_1',
        employeeId: 'emp_1',
      );

      await syncEngine.clearFailed();

      verify(mockOfflineRepository
              .deletePendingCheckIn(
                  'check_in_1'))
          .called(1);
    });

    test('status notifier updates on changes',
        () async {
      when(mockConnectivityService
              .isConnected())
          .thenAnswer((_) =>
              Future.value(false));
      when(mockOfflineRepository
              .getPendingCount())
          .thenAnswer((_) =>
              Future.value(0));

      var statusChanged = false;
      syncEngine.addListener(() {
        statusChanged = true;
      });

      await syncEngine.initialize(
        companyId: 'company_1',
        employeeId: 'emp_1',
      );

      expect(statusChanged, true);
    });
  });
}

import 'models.dart';

abstract class WorkforceRepository {
  Future<void> acceptInvitations();
  Future<void> completePasswordSetup();
  Future<List<Membership>> memberships();
  Future<DashboardData> dashboard(String companyId);
  Future<EmployeePage> employees(
    String companyId, {
    String search = '',
    String status = 'all',
    int offset = 0,
    int limit = 25,
  });
  Future<Employee> employee(String employeeId);
  Future<List<Branch>> branches(String companyId);
  Future<List<ManagerOption>> managers(String companyId);
  Future<List<AccessMember>> accessMembers(String companyId);
  Future<List<PendingInvitation>> pendingInvitations(String companyId);
  Future<void> revokeInvitation(String invitationId);
  Future<Employee> saveEmployee(
    String companyId,
    Map<String, dynamic> values,
    String idempotencyKey,
  );
  Future<Employee> deactivateEmployee(Employee employee, String idempotencyKey);
  Future<Branch> saveBranch(
    String companyId,
    Map<String, dynamic> values,
    String idempotencyKey,
  );
  Future<AccessMember> setAccess(
    AccessMember member,
    AppRole role,
    String status,
    String idempotencyKey,
  );
  Future<Map<String, dynamic>> invite({
    required String companyId,
    required String email,
    required AppRole role,
    required String idempotencyKey,
    String? employeeId,
  });
}

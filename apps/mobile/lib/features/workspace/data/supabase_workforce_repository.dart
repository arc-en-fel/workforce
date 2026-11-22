import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';

class SupabaseWorkforceRepository implements WorkforceRepository {
  SupabaseWorkforceRepository(this.client);
  final SupabaseClient client;

  Map<String, dynamic> _object(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
  List<T> _list<T>(dynamic value, T Function(Map<String, dynamic>) parse) =>
      (value as List).map((item) => parse(_object(item))).toList();

  @override
  Future<void> acceptInvitations() async {
    await client.rpc('accept_my_invitations');
  }

  @override
  Future<void> completePasswordSetup() async {
    await client.rpc('complete_invited_password_setup');
  }

  @override
  Future<List<Membership>> memberships() async =>
      _list(await client.rpc('get_my_memberships'), Membership.fromJson);
  @override
  Future<DashboardData> dashboard(String companyId) async =>
      DashboardData.fromJson(
        _object(
          await client.rpc(
            'get_dashboard',
            params: {'p_company_id': companyId},
          ),
        ),
      );
  @override
  Future<EmployeePage> employees(
    String companyId, {
    String search = '',
    String status = 'all',
    int offset = 0,
    int limit = 25,
  }) async => EmployeePage.fromJson(
    _object(
      await client.rpc(
        'list_employees',
        params: {
          'p_company_id': companyId,
          'p_search': search,
          'p_status': status,
          'p_offset': offset,
          'p_limit': limit,
        },
      ),
    ),
  );
  @override
  Future<Employee> employee(String employeeId) async => Employee.fromJson(
    _object(
      await client.rpc('get_employee', params: {'p_employee_id': employeeId}),
    ),
  );
  @override
  Future<List<Branch>> branches(String companyId) async => _list(
    await client.rpc('list_branches', params: {'p_company_id': companyId}),
    Branch.fromJson,
  );
  @override
  Future<List<ManagerOption>> managers(String companyId) async => _list(
    await client.rpc('list_managers', params: {'p_company_id': companyId}),
    ManagerOption.fromJson,
  );
  @override
  Future<List<AccessMember>> accessMembers(String companyId) async => _list(
    await client.rpc('list_memberships', params: {'p_company_id': companyId}),
    AccessMember.fromJson,
  );
  @override
  Future<List<PendingInvitation>> pendingInvitations(String companyId) async =>
      _list(
        await client
            .from('employee_invitations')
            .select('id,email,role,employee_id,delivery_status,expires_at')
            .eq('company_id', companyId)
            .inFilter('status', ['pending', 'sent'])
            .order('created_at', ascending: false)
            .limit(100),
        PendingInvitation.fromJson,
      );
  @override
  Future<void> revokeInvitation(String invitationId) async {
    await client.rpc(
      'revoke_employee_invitation',
      params: {'p_invitation_id': invitationId},
    );
  }

  @override
  Future<Employee> saveEmployee(
    String companyId,
    Map<String, dynamic> values,
    String idempotencyKey,
  ) async => Employee.fromJson(
    _object(
      await client.rpc(
        'save_employee',
        params: {
          'p_company_id': companyId,
          'p_employee': values,
          'p_idempotency_key': idempotencyKey,
        },
      ),
    ),
  );
  @override
  Future<Employee> deactivateEmployee(
    Employee employee,
    String idempotencyKey,
  ) async => Employee.fromJson(
    _object(
      await client.rpc(
        'deactivate_employee',
        params: {
          'p_employee_id': employee.id,
          'p_expected_version': employee.rowVersion,
          'p_idempotency_key': idempotencyKey,
        },
      ),
    ),
  );
  @override
  Future<Branch> saveBranch(
    String companyId,
    Map<String, dynamic> values,
    String idempotencyKey,
  ) async => Branch.fromJson(
    _object(
      await client.rpc(
        'save_branch',
        params: {
          'p_company_id': companyId,
          'p_branch': values,
          'p_idempotency_key': idempotencyKey,
        },
      ),
    ),
  );
  @override
  Future<AccessMember> setAccess(
    AccessMember member,
    AppRole role,
    String status,
    String idempotencyKey,
  ) async => AccessMember.fromJson(
    _object(
      await client.rpc(
        'set_membership_access',
        params: {
          'p_membership_id': member.id,
          'p_role': role.name,
          'p_status': status,
          'p_expected_version': member.rowVersion,
          'p_idempotency_key': idempotencyKey,
        },
      ),
    ),
  );
  @override
  Future<Map<String, dynamic>> invite({
    required String companyId,
    required String email,
    required AppRole role,
    required String idempotencyKey,
    String? employeeId,
  }) async {
    final response = await client.functions.invoke(
      'invite-employee',
      body: {
        'company_id': companyId,
        'employee_id': employeeId,
        'email': email.trim(),
        'role': role.name,
        'idempotency_key': idempotencyKey,
      },
    );
    return _object(response.data);
  }
}

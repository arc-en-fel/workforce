enum AppRole {
  admin,
  manager,
  employee;

  String get label => switch (this) {
    admin => 'Admin',
    manager => 'Manager',
    employee => 'Employee',
  };

  static AppRole parse(String value) => AppRole.values.firstWhere(
    (role) => role.name == value,
    orElse: () => throw const FormatException('Unknown account role'),
  );
}

class Membership {
  const Membership({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.companyTimezone,
    required this.displayName,
    required this.role,
    this.employeeId,
    this.mustSetPassword = false,
  });

  final String id;
  final String companyId;
  final String companyName;
  final String companyTimezone;
  final String displayName;
  final AppRole role;
  final String? employeeId;
  final bool mustSetPassword;
  bool get isAdmin => role == AppRole.admin;
  bool get canViewDirectory => role != AppRole.employee;

  factory Membership.fromJson(Map<String, dynamic> json) => Membership(
    id: json['id'] as String,
    companyId: json['company_id'] as String,
    companyName: json['company_name'] as String,
    companyTimezone: json['company_timezone'] as String,
    displayName: json['display_name'] as String,
    role: AppRole.parse(json['role'] as String),
    employeeId: json['employee_id'] as String?,
    mustSetPassword: json['must_set_password'] == true,
  );
}

class Employee {
  const Employee({
    required this.id,
    required this.companyId,
    required this.employeeCode,
    required this.fullName,
    required this.employmentType,
    required this.hireDate,
    required this.status,
    required this.rowVersion,
    this.membershipId,
    this.jobTitle,
    this.endDate,
    this.branchId,
    this.branchName,
    this.managerMembershipId,
    this.managerName,
    this.email,
    this.phone,
  });

  final String id, companyId, employeeCode, fullName, employmentType, status;
  final int rowVersion;
  final DateTime hireDate;
  final DateTime? endDate;
  final String? membershipId, jobTitle, branchId, branchName;
  final String? managerMembershipId, managerName, email, phone;
  bool get isActive => status == 'active';
  String get initials => fullName
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((part) => part.isEmpty ? '' : part[0])
      .join()
      .toUpperCase();

  factory Employee.fromJson(Map<String, dynamic> json) => Employee(
    id: json['id'] as String,
    companyId: json['company_id'] as String,
    membershipId: json['membership_id'] as String?,
    employeeCode: json['employee_code'] as String,
    fullName: json['full_name'] as String,
    jobTitle: json['job_title'] as String?,
    employmentType: json['employment_type'] as String,
    hireDate: DateTime.parse(json['hire_date'] as String),
    endDate: json['end_date'] == null
        ? null
        : DateTime.parse(json['end_date'] as String),
    status: json['status'] as String,
    branchId: json['branch_id'] as String?,
    branchName: json['branch_name'] as String?,
    managerMembershipId: json['manager_membership_id'] as String?,
    managerName: json['manager_name'] as String?,
    rowVersion: (json['row_version'] as num).toInt(),
    email: json['email'] as String?,
    phone: json['phone'] as String?,
  );
}

class EmployeePage {
  const EmployeePage({required this.items, required this.total});
  final List<Employee> items;
  final int total;
  factory EmployeePage.fromJson(Map<String, dynamic> json) => EmployeePage(
    items: (json['items'] as List)
        .map(
          (item) => Employee.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(),
    total: (json['total'] as num).toInt(),
  );
}

class Branch {
  const Branch({
    required this.id,
    required this.code,
    required this.name,
    required this.timezone,
    required this.isActive,
    required this.rowVersion,
    this.address,
  });
  final String id, code, name, timezone;
  final String? address;
  final bool isActive;
  final int rowVersion;
  factory Branch.fromJson(Map<String, dynamic> json) => Branch(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    timezone: json['timezone'] as String,
    address: json['address'] as String?,
    isActive: json['is_active'] == true,
    rowVersion: (json['row_version'] as num).toInt(),
  );
}

class ManagerOption {
  const ManagerOption({required this.id, required this.displayName});
  final String id, displayName;
  factory ManagerOption.fromJson(Map<String, dynamic> json) => ManagerOption(
    id: json['id'] as String,
    displayName: json['display_name'] as String,
  );
}

class AccessMember {
  const AccessMember({
    required this.id,
    required this.displayName,
    required this.role,
    required this.status,
    required this.rowVersion,
    this.employeeId,
  });
  final String id, displayName, status;
  final AppRole role;
  final int rowVersion;
  final String? employeeId;
  factory AccessMember.fromJson(Map<String, dynamic> json) => AccessMember(
    id: json['id'] as String,
    displayName: json['display_name'] as String,
    role: AppRole.parse(json['role'] as String),
    status: json['status'] as String,
    rowVersion: (json['row_version'] as num).toInt(),
    employeeId: json['employee_id'] as String?,
  );
}

class PendingInvitation {
  const PendingInvitation({
    required this.id,
    required this.email,
    required this.role,
    required this.deliveryStatus,
    required this.expiresAt,
    this.employeeId,
  });
  final String id, email, deliveryStatus;
  final String? employeeId;
  final AppRole role;
  final DateTime expiresAt;
  factory PendingInvitation.fromJson(Map<String, dynamic> json) =>
      PendingInvitation(
        id: json['id'] as String,
        email: json['email'] as String,
        role: AppRole.parse(json['role'] as String),
        deliveryStatus: json['delivery_status'] as String,
        expiresAt: DateTime.parse(json['expires_at'] as String),
        employeeId: json['employee_id'] as String?,
      );
}

class DashboardData {
  const DashboardData({
    required this.totalEmployees,
    required this.activeEmployees,
    required this.inactiveEmployees,
    required this.recentEmployees,
    this.totalBranches,
  });
  final int totalEmployees, activeEmployees, inactiveEmployees;
  final int? totalBranches;
  final List<Employee> recentEmployees;
  factory DashboardData.fromJson(Map<String, dynamic> json) => DashboardData(
    totalEmployees: (json['total_employees'] as num).toInt(),
    activeEmployees: (json['active_employees'] as num).toInt(),
    inactiveEmployees: (json['inactive_employees'] as num).toInt(),
    totalBranches: (json['total_branches'] as num?)?.toInt(),
    recentEmployees: (json['recent_employees'] as List)
        .map(
          (item) => Employee.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(),
  );
}

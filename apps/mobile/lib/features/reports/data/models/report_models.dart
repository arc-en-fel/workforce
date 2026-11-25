/// Report Models for Phase 8
library report_models;

import 'package:intl/intl.dart';

// ============================================================================
// ATTENDANCE REPORT
// ============================================================================

class AttendanceReportRow {
  final String employeeId;
  final String employeeName;
  final String? department;
  final int presentDays;
  final int absentDays;
  final int lateArrivals;
  final double overtimeHours;
  final double attendancePercentage;

  AttendanceReportRow({
    required this.employeeId,
    required this.employeeName,
    this.department,
    required this.presentDays,
    required this.absentDays,
    required this.lateArrivals,
    required this.overtimeHours,
    required this.attendancePercentage,
  });

  factory AttendanceReportRow.fromJson(Map<String, dynamic> json) {
    return AttendanceReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      department: json['department'],
      presentDays: json['present_days'] ?? 0,
      absentDays: json['absent_days'] ?? 0,
      lateArrivals: json['late_arrivals'] ?? 0,
      overtimeHours: (json['overtime_hours'] ?? 0.0).toDouble(),
      attendancePercentage: (json['attendance_percentage'] ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'department': department,
    'present_days': presentDays,
    'absent_days': absentDays,
    'late_arrivals': lateArrivals,
    'overtime_hours': overtimeHours,
    'attendance_percentage': attendancePercentage,
  };
}

class AttendanceReportSummary {
  final int totalDays;
  final int totalPresent;
  final int totalAbsent;
  final int totalLate;
  final double totalOvertimeHours;
  final double averageAttendancePercentage;

  AttendanceReportSummary({
    required this.totalDays,
    required this.totalPresent,
    required this.totalAbsent,
    required this.totalLate,
    required this.totalOvertimeHours,
    required this.averageAttendancePercentage,
  });

  factory AttendanceReportSummary.fromRows(List<AttendanceReportRow> rows) {
    if (rows.isEmpty) {
      return AttendanceReportSummary(
        totalDays: 0,
        totalPresent: 0,
        totalAbsent: 0,
        totalLate: 0,
        totalOvertimeHours: 0,
        averageAttendancePercentage: 0,
      );
    }

    int totalPresent = 0;
    int totalAbsent = 0;
    int totalLate = 0;
    double totalOvertime = 0;
    double avgPercentage = 0;

    for (final row in rows) {
      totalPresent += row.presentDays;
      totalAbsent += row.absentDays;
      totalLate += row.lateArrivals;
      totalOvertime += row.overtimeHours;
      avgPercentage += row.attendancePercentage;
    }

    return AttendanceReportSummary(
      totalDays: totalPresent + totalAbsent,
      totalPresent: totalPresent,
      totalAbsent: totalAbsent,
      totalLate: totalLate,
      totalOvertimeHours: totalOvertime,
      averageAttendancePercentage: rows.isNotEmpty ? avgPercentage / rows.length : 0,
    );
  }
}

// ============================================================================
// LEAVE REPORT
// ============================================================================

class LeaveReportRow {
  final String employeeId;
  final String employeeName;
  final String leaveType;
  final double totalDays;
  final double usedDays;
  final double remainingDays;
  final int pendingRequests;
  final int approvedRequests;
  final int rejectedRequests;

  LeaveReportRow({
    required this.employeeId,
    required this.employeeName,
    required this.leaveType,
    required this.totalDays,
    required this.usedDays,
    required this.remainingDays,
    required this.pendingRequests,
    required this.approvedRequests,
    required this.rejectedRequests,
  });

  factory LeaveReportRow.fromJson(Map<String, dynamic> json) {
    return LeaveReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      leaveType: json['leave_type'] ?? '',
      totalDays: (json['total_days'] ?? 0.0).toDouble(),
      usedDays: (json['used_days'] ?? 0.0).toDouble(),
      remainingDays: (json['remaining_days'] ?? 0.0).toDouble(),
      pendingRequests: json['pending_requests'] ?? 0,
      approvedRequests: json['approved_requests'] ?? 0,
      rejectedRequests: json['rejected_requests'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'leave_type': leaveType,
    'total_days': totalDays,
    'used_days': usedDays,
    'remaining_days': remainingDays,
    'pending_requests': pendingRequests,
    'approved_requests': approvedRequests,
    'rejected_requests': rejectedRequests,
  };
}

class LeaveSummaryByType {
  final String leaveType;
  final double totalBalance;
  final double usedDays;
  final double availableDays;
  final int employeeCount;

  LeaveSummaryByType({
    required this.leaveType,
    required this.totalBalance,
    required this.usedDays,
    required this.availableDays,
    required this.employeeCount,
  });

  factory LeaveSummaryByType.fromRows(String type, List<LeaveReportRow> rows) {
    final filtered = rows.where((r) => r.leaveType == type).toList();
    if (filtered.isEmpty) {
      return LeaveSummaryByType(
        leaveType: type,
        totalBalance: 0,
        usedDays: 0,
        availableDays: 0,
        employeeCount: 0,
      );
    }

    double totalBalance = filtered.fold<double>(0, (sum, r) => sum + r.totalDays);
    double usedDays = filtered.fold<double>(0, (sum, r) => sum + r.usedDays);
    double availableDays = filtered.fold<double>(0, (sum, r) => sum + r.remainingDays);

    return LeaveSummaryByType(
      leaveType: type,
      totalBalance: totalBalance,
      usedDays: usedDays,
      availableDays: availableDays,
      employeeCount: filtered.length,
    );
  }
}

// ============================================================================
// PAYROLL REPORT
// ============================================================================

class PayrollReportRow {
  final String employeeId;
  final String employeeName;
  final double baseSalary;
  final double allowances;
  final double deductions;
  final double netSalary;
  final String paymentStatus;
  final DateTime paymentDate;

  PayrollReportRow({
    required this.employeeId,
    required this.employeeName,
    required this.baseSalary,
    required this.allowances,
    required this.deductions,
    required this.netSalary,
    required this.paymentStatus,
    required this.paymentDate,
  });

  factory PayrollReportRow.fromJson(Map<String, dynamic> json) {
    return PayrollReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      baseSalary: (json['base_salary'] ?? 0.0).toDouble(),
      allowances: (json['allowances'] ?? 0.0).toDouble(),
      deductions: (json['deductions'] ?? 0.0).toDouble(),
      netSalary: (json['net_salary'] ?? 0.0).toDouble(),
      paymentStatus: json['payment_status'] ?? 'DRAFT',
      paymentDate: json['payment_date'] != null
          ? DateTime.parse(json['payment_date'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'base_salary': baseSalary,
    'allowances': allowances,
    'deductions': deductions,
    'net_salary': netSalary,
    'payment_status': paymentStatus,
    'payment_date': paymentDate.toIso8601String(),
  };
}

class PayrollReportSummary {
  final double totalBaseSalary;
  final double totalAllowances;
  final double totalDeductions;
  final double totalNetSalary;
  final int employeeCount;

  PayrollReportSummary({
    required this.totalBaseSalary,
    required this.totalAllowances,
    required this.totalDeductions,
    required this.totalNetSalary,
    required this.employeeCount,
  });

  factory PayrollReportSummary.fromRows(List<PayrollReportRow> rows) {
    if (rows.isEmpty) {
      return PayrollReportSummary(
        totalBaseSalary: 0,
        totalAllowances: 0,
        totalDeductions: 0,
        totalNetSalary: 0,
        employeeCount: 0,
      );
    }

    return PayrollReportSummary(
      totalBaseSalary: rows.fold<double>(0, (sum, r) => sum + r.baseSalary),
      totalAllowances: rows.fold<double>(0, (sum, r) => sum + r.allowances),
      totalDeductions: rows.fold<double>(0, (sum, r) => sum + r.deductions),
      totalNetSalary: rows.fold<double>(0, (sum, r) => sum + r.netSalary),
      employeeCount: rows.length,
    );
  }
}

// ============================================================================
// LOAN REPORT
// ============================================================================

class LoanReportRow {
  final String employeeId;
  final String employeeName;
  final double totalOutstanding;
  final double totalDisbursed;
  final double totalRepaid;
  final int activeLoans;

  LoanReportRow({
    required this.employeeId,
    required this.employeeName,
    required this.totalOutstanding,
    required this.totalDisbursed,
    required this.totalRepaid,
    required this.activeLoans,
  });

  factory LoanReportRow.fromJson(Map<String, dynamic> json) {
    return LoanReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      totalOutstanding: (json['total_outstanding'] ?? 0.0).toDouble(),
      totalDisbursed: (json['total_disbursed'] ?? 0.0).toDouble(),
      totalRepaid: (json['total_repaid'] ?? 0.0).toDouble(),
      activeLoans: json['active_loans'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'total_outstanding': totalOutstanding,
    'total_disbursed': totalDisbursed,
    'total_repaid': totalRepaid,
    'active_loans': activeLoans,
  };
}

// ============================================================================
// ADVANCE REPORT
// ============================================================================

class AdvanceReportRow {
  final String employeeId;
  final String employeeName;
  final double totalOutstanding;
  final double totalDisbursed;
  final double totalRepaid;
  final int activeAdvances;

  AdvanceReportRow({
    required this.employeeId,
    required this.employeeName,
    required this.totalOutstanding,
    required this.totalDisbursed,
    required this.totalRepaid,
    required this.activeAdvances,
  });

  factory AdvanceReportRow.fromJson(Map<String, dynamic> json) {
    return AdvanceReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      totalOutstanding: (json['total_outstanding'] ?? 0.0).toDouble(),
      totalDisbursed: (json['total_disbursed'] ?? 0.0).toDouble(),
      totalRepaid: (json['total_repaid'] ?? 0.0).toDouble(),
      activeAdvances: json['active_advances'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'total_outstanding': totalOutstanding,
    'total_disbursed': totalDisbursed,
    'total_repaid': totalRepaid,
    'active_advances': activeAdvances,
  };
}

// ============================================================================
// EXPENSE REPORT
// ============================================================================

class ExpenseReportRow {
  final String employeeId;
  final String employeeName;
  final String category;
  final double totalSubmitted;
  final double totalApproved;
  final double totalRejected;
  final int pendingCount;

  ExpenseReportRow({
    required this.employeeId,
    required this.employeeName,
    required this.category,
    required this.totalSubmitted,
    required this.totalApproved,
    required this.totalRejected,
    required this.pendingCount,
  });

  factory ExpenseReportRow.fromJson(Map<String, dynamic> json) {
    return ExpenseReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      category: json['category'] ?? '',
      totalSubmitted: (json['total_submitted'] ?? 0.0).toDouble(),
      totalApproved: (json['total_approved'] ?? 0.0).toDouble(),
      totalRejected: (json['total_rejected'] ?? 0.0).toDouble(),
      pendingCount: json['pending_count'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'category': category,
    'total_submitted': totalSubmitted,
    'total_approved': totalApproved,
    'total_rejected': totalRejected,
    'pending_count': pendingCount,
  };
}

// ============================================================================
// ALLOWANCE REPORT
// ============================================================================

class AllowanceReportRow {
  final String employeeId;
  final String employeeName;
  final String allowanceType;
  final double monthlyAmount;
  final double totalForPeriod;

  AllowanceReportRow({
    required this.employeeId,
    required this.employeeName,
    required this.allowanceType,
    required this.monthlyAmount,
    required this.totalForPeriod,
  });

  factory AllowanceReportRow.fromJson(Map<String, dynamic> json) {
    return AllowanceReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      allowanceType: json['allowance_type'] ?? '',
      monthlyAmount: (json['monthly_amount'] ?? 0.0).toDouble(),
      totalForPeriod: (json['total_for_period'] ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'allowance_type': allowanceType,
    'monthly_amount': monthlyAmount,
    'total_for_period': totalForPeriod,
  };
}

// ============================================================================
// DEDUCTION REPORT
// ============================================================================

class DeductionReportRow {
  final String employeeId;
  final String employeeName;
  final String deductionType;
  final double amount;

  DeductionReportRow({
    required this.employeeId,
    required this.employeeName,
    required this.deductionType,
    required this.amount,
  });

  factory DeductionReportRow.fromJson(Map<String, dynamic> json) {
    return DeductionReportRow(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      deductionType: json['deduction_type'] ?? '',
      amount: (json['amount'] ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'employee_name': employeeName,
    'deduction_type': deductionType,
    'amount': amount,
  };
}

// ============================================================================
// REPORT FILTER
// ============================================================================

class ReportFilter {
  final DateTime? startDate;
  final DateTime? endDate;
  final String? employeeName;
  final String? department;
  final String? category;
  final String? leaveType;
  final String? status;
  final int limit;
  final int offset;

  ReportFilter({
    this.startDate,
    this.endDate,
    this.employeeName,
    this.department,
    this.category,
    this.leaveType,
    this.status,
    this.limit = 50,
    this.offset = 0,
  });

  Map<String, dynamic> toJson() => {
    if (startDate != null) 'start_date': startDate!.toIso8601String(),
    if (endDate != null) 'end_date': endDate!.toIso8601String(),
    if (employeeName != null) 'employee_name': employeeName,
    if (department != null) 'department': department,
    if (category != null) 'category': category,
    if (leaveType != null) 'leave_type': leaveType,
    if (status != null) 'status': status,
    'limit': limit,
    'offset': offset,
  };
}

String formatCurrency(double value, {String symbol = '₹'}) {
  final formatter = NumberFormat('#,##0.00', 'en_IN');
  return '$symbol${formatter.format(value)}';
}

String formatDate(DateTime date) {
  return DateFormat('dd MMM yyyy').format(date);
}

String formatPercentage(double value) {
  return '${value.toStringAsFixed(2)}%';
}

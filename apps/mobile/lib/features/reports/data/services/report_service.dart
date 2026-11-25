/// Report Service - Handles report generation and data fetching
library report_service;

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:csv/csv.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import '../models/report_models.dart';

class ReportService {
  final SupabaseClient _supabase;

  ReportService({required SupabaseClient supabase}) : _supabase = supabase;

  // ========================================================================
  // ATTENDANCE REPORT
  // ========================================================================

  Future<List<AttendanceReportRow>> getAttendanceReport({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? employeeId,
    String? department,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_attendance_report_v2',
        params: {
          'p_company_id': companyId,
          'p_start_date': startDate.toString().split(' ')[0],
          'p_end_date': endDate.toString().split(' ')[0],
          'p_employee_id': employeeId,
          'p_department': department,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => AttendanceReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching attendance report: $e');
      return [];
    }
  }

  // ========================================================================
  // LEAVE REPORT
  // ========================================================================

  Future<List<LeaveReportRow>> getLeaveReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? employeeId,
    String? leaveType,
    String? status,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_leave_report_v2',
        params: {
          'p_company_id': companyId,
          'p_start_date': startDate?.toString().split(' ')[0],
          'p_end_date': endDate?.toString().split(' ')[0],
          'p_employee_id': employeeId,
          'p_leave_type': leaveType,
          'p_status': status,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => LeaveReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching leave report: $e');
      return [];
    }
  }

  // ========================================================================
  // PAYROLL REPORT
  // ========================================================================

  Future<List<PayrollReportRow>> getPayrollReport({
    required String companyId,
    required String periodId,
    String? employeeId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_payroll_report_v2',
        params: {
          'p_company_id': companyId,
          'p_period_id': periodId,
          'p_employee_id': employeeId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => PayrollReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching payroll report: $e');
      return [];
    }
  }

  // ========================================================================
  // LOAN REPORT
  // ========================================================================

  Future<List<LoanReportRow>> getLoanReport({
    required String companyId,
    String? employeeId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_loan_report_v1',
        params: {
          'p_company_id': companyId,
          'p_employee_id': employeeId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => LoanReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching loan report: $e');
      return [];
    }
  }

  // ========================================================================
  // ADVANCE REPORT
  // ========================================================================

  Future<List<AdvanceReportRow>> getAdvanceReport({
    required String companyId,
    String? employeeId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_advance_report_v1',
        params: {
          'p_company_id': companyId,
          'p_employee_id': employeeId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => AdvanceReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching advance report: $e');
      return [];
    }
  }

  // ========================================================================
  // EXPENSE REPORT
  // ========================================================================

  Future<List<ExpenseReportRow>> getExpenseReport({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? employeeId,
    String? category,
    String? status,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_expense_report_v1',
        params: {
          'p_company_id': companyId,
          'p_start_date': startDate.toString().split(' ')[0],
          'p_end_date': endDate.toString().split(' ')[0],
          'p_employee_id': employeeId,
          'p_category': category,
          'p_status': status,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => ExpenseReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching expense report: $e');
      return [];
    }
  }

  // ========================================================================
  // ALLOWANCE REPORT
  // ========================================================================

  Future<List<AllowanceReportRow>> getAllowanceReport({
    required String companyId,
    required String periodId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_allowance_report_v1',
        params: {
          'p_company_id': companyId,
          'p_period_id': periodId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => AllowanceReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching allowance report: $e');
      return [];
    }
  }

  // ========================================================================
  // DEDUCTION REPORT
  // ========================================================================

  Future<List<DeductionReportRow>> getDeductionReport({
    required String companyId,
    required String periodId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_deduction_report_v1',
        params: {
          'p_company_id': companyId,
          'p_period_id': periodId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      if (result == null) return [];
      
      final rows = (result as List).cast<Map<String, dynamic>>();
      return rows.map((row) => DeductionReportRow.fromJson(row)).toList();
    } catch (e) {
      print('Error fetching deduction report: $e');
      return [];
    }
  }

  // ========================================================================
  // EXPORT FUNCTIONS
  // ========================================================================

  /// Generate CSV from attendance report
  String generateAttendanceCSV(
    List<AttendanceReportRow> rows,
    AttendanceReportSummary summary,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['Attendance Report'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      if (filters.isNotEmpty) ...[
        ['Filters Applied'],
        ...filters.entries.map((e) => [e.key, e.value]),
      ],
      [],
      ['Summary'],
      ['Total Days', summary.totalDays],
      ['Present', summary.totalPresent],
      ['Absent', summary.totalAbsent],
      ['Late Arrivals', summary.totalLate],
      ['Total Overtime Hours', summary.totalOvertimeHours.toStringAsFixed(2)],
      ['Average Attendance %', summary.averageAttendancePercentage.toStringAsFixed(2)],
      [],
      ['Employee Name', 'Department', 'Present', 'Absent', 'Late', 'Overtime Hours', 'Attendance %'],
      ...rows.map((row) => [
        row.employeeName,
        row.department ?? '-',
        row.presentDays,
        row.absentDays,
        row.lateArrivals,
        row.overtimeHours.toStringAsFixed(2),
        row.attendancePercentage.toStringAsFixed(2),
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Generate CSV from payroll report
  String generatePayrollCSV(
    List<PayrollReportRow> rows,
    PayrollReportSummary summary,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['Payroll Report'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      if (filters.isNotEmpty) ...[
        ['Filters Applied'],
        ...filters.entries.map((e) => [e.key, e.value]),
      ],
      [],
      ['Summary'],
      ['Total Base Salary', summary.totalBaseSalary.toStringAsFixed(2)],
      ['Total Allowances', summary.totalAllowances.toStringAsFixed(2)],
      ['Total Deductions', summary.totalDeductions.toStringAsFixed(2)],
      ['Total Net Salary', summary.totalNetSalary.toStringAsFixed(2)],
      ['Employee Count', summary.employeeCount],
      [],
      ['Employee Name', 'Base Salary', 'Allowances', 'Deductions', 'Net Salary', 'Status'],
      ...rows.map((row) => [
        row.employeeName,
        row.baseSalary.toStringAsFixed(2),
        row.allowances.toStringAsFixed(2),
        row.deductions.toStringAsFixed(2),
        row.netSalary.toStringAsFixed(2),
        row.paymentStatus,
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Log export to audit trail
  Future<void> logExport({
    required String companyId,
    required String reportType,
    required String exportFormat,
    required Map<String, dynamic> filters,
  }) async {
    try {
      await _supabase.rpc(
        'log_export_v1',
        params: {
          'p_company_id': companyId,
          'p_report_type': reportType,
          'p_export_format': exportFormat,
          'p_filters': jsonEncode(filters),
        },
      );
    } catch (e) {
      print('Error logging export: $e');
    }
  }
}

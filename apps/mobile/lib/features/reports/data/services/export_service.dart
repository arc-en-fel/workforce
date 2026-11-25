/// Export Service - Handles CSV, XLSX, and PDF export generation
library export_service;

import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import '../models/report_models.dart';

class ExportService {
  /// Export attendance report to CSV
  static String exportAttendanceCSV(
    List<AttendanceReportRow> rows,
    AttendanceReportSummary summary,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['ATTENDANCE REPORT'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      [],
      if (filters.isNotEmpty) ...[
        ['FILTERS APPLIED'],
        ...filters.entries.map((e) => [e.key, e.value]),
        [],
      ],
      ['SUMMARY'],
      ['Total Working Days', summary.totalDays],
      ['Present', summary.totalPresent],
      ['Absent', summary.totalAbsent],
      ['Late Arrivals', summary.totalLate],
      ['Total Overtime Hours', summary.totalOvertimeHours.toStringAsFixed(2)],
      ['Average Attendance %', summary.averageAttendancePercentage.toStringAsFixed(2)],
      [],
      ['DETAILED REPORT'],
      ['Employee Name', 'Department', 'Present Days', 'Absent Days', 'Late Arrivals', 'Overtime Hours', 'Attendance %'],
      ...rows.map((row) => [
        row.employeeName,
        row.department ?? 'Unassigned',
        row.presentDays,
        row.absentDays,
        row.lateArrivals,
        row.overtimeHours.toStringAsFixed(2),
        row.attendancePercentage.toStringAsFixed(2) + '%',
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Export leave report to CSV
  static String exportLeaveCSV(
    List<LeaveReportRow> rows,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['LEAVE REPORT'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      [],
      if (filters.isNotEmpty) ...[
        ['FILTERS APPLIED'],
        ...filters.entries.map((e) => [e.key, e.value]),
        [],
      ],
      ['DETAILED REPORT'],
      ['Employee Name', 'Leave Type', 'Total Days', 'Used Days', 'Remaining Days', 'Pending', 'Approved', 'Rejected'],
      ...rows.map((row) => [
        row.employeeName,
        row.leaveType,
        row.totalDays.toStringAsFixed(1),
        row.usedDays.toStringAsFixed(1),
        row.remainingDays.toStringAsFixed(1),
        row.pendingRequests,
        row.approvedRequests,
        row.rejectedRequests,
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Export payroll report to CSV
  static String exportPayrollCSV(
    List<PayrollReportRow> rows,
    PayrollReportSummary summary,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['PAYROLL REPORT'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      [],
      if (filters.isNotEmpty) ...[
        ['FILTERS APPLIED'],
        ...filters.entries.map((e) => [e.key, e.value]),
        [],
      ],
      ['SUMMARY'],
      ['Total Base Salary', formatCurrency(summary.totalBaseSalary)],
      ['Total Allowances', formatCurrency(summary.totalAllowances)],
      ['Total Deductions', formatCurrency(summary.totalDeductions)],
      ['Total Net Salary', formatCurrency(summary.totalNetSalary)],
      ['Employee Count', summary.employeeCount],
      [],
      ['DETAILED REPORT'],
      ['Employee Name', 'Base Salary', 'Allowances', 'Deductions', 'Net Salary', 'Payment Status', 'Payment Date'],
      ...rows.map((row) => [
        row.employeeName,
        formatCurrency(row.baseSalary),
        formatCurrency(row.allowances),
        formatCurrency(row.deductions),
        formatCurrency(row.netSalary),
        row.paymentStatus,
        formatDate(row.paymentDate),
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Export loan report to CSV
  static String exportLoanCSV(
    List<LoanReportRow> rows,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['LOAN REPORT'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      [],
      if (filters.isNotEmpty) ...[
        ['FILTERS APPLIED'],
        ...filters.entries.map((e) => [e.key, e.value]),
        [],
      ],
      ['DETAILED REPORT'],
      ['Employee Name', 'Total Outstanding', 'Total Disbursed', 'Total Repaid', 'Active Loans'],
      ...rows.map((row) => [
        row.employeeName,
        formatCurrency(row.totalOutstanding),
        formatCurrency(row.totalDisbursed),
        formatCurrency(row.totalRepaid),
        row.activeLoans,
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Export advance report to CSV
  static String exportAdvanceCSV(
    List<AdvanceReportRow> rows,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['ADVANCE REPORT'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      [],
      if (filters.isNotEmpty) ...[
        ['FILTERS APPLIED'],
        ...filters.entries.map((e) => [e.key, e.value]),
        [],
      ],
      ['DETAILED REPORT'],
      ['Employee Name', 'Total Outstanding', 'Total Disbursed', 'Total Repaid', 'Active Advances'],
      ...rows.map((row) => [
        row.employeeName,
        formatCurrency(row.totalOutstanding),
        formatCurrency(row.totalDisbursed),
        formatCurrency(row.totalRepaid),
        row.activeAdvances,
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Export expense report to CSV
  static String exportExpenseCSV(
    List<ExpenseReportRow> rows,
    Map<String, String> filters,
    String companyName,
  ) {
    final List<List<dynamic>> data = [
      ['EXPENSE REPORT'],
      ['Company', companyName],
      ['Generated', DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())],
      [],
      if (filters.isNotEmpty) ...[
        ['FILTERS APPLIED'],
        ...filters.entries.map((e) => [e.key, e.value]),
        [],
      ],
      ['DETAILED REPORT'],
      ['Employee Name', 'Category', 'Total Submitted', 'Approved', 'Rejected', 'Pending'],
      ...rows.map((row) => [
        row.employeeName,
        row.category,
        formatCurrency(row.totalSubmitted),
        formatCurrency(row.totalApproved),
        formatCurrency(row.totalRejected),
        row.pendingCount,
      ]),
    ];

    return const ListToCsvConverter().convert(data);
  }

  /// Generate filename for export
  static String generateFilename(
    String reportType,
    String format, {
    String companyName = 'report',
  }) {
    final date = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final sanitized = companyName.replaceAll(RegExp(r'[^\w\s-]'), '').replaceAll(' ', '_');
    return '${reportType}_${date}_$sanitized.$format'.toLowerCase();
  }

  /// Generate XLSX binary (placeholder - requires excel package)
  static List<int> generateXLSXBinary(
    String reportType,
    List<List<dynamic>> data,
  ) {
    // This would use the excel package to generate XLSX
    // For now, return UTF-8 encoded CSV as fallback
    final csv = const ListToCsvConverter().convert(data);
    return utf8.encode(csv);
  }

  /// Generate PDF binary (placeholder - requires pdf package)
  static List<int> generatePDFBinary(
    String reportType,
    String companyName,
    Map<String, String> filters,
    List<List<dynamic>> data,
  ) {
    // This would use the pdf/printable package to generate PDF
    // For now, return UTF-8 encoded text representation
    final buffer = StringBuffer();
    buffer.writeln('$reportType - $companyName');
    buffer.writeln('Generated: ${DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())}');
    buffer.writeln('');
    
    if (filters.isNotEmpty) {
      buffer.writeln('Filters Applied:');
      filters.forEach((k, v) => buffer.writeln('  $k: $v'));
      buffer.writeln('');
    }

    for (final row in data) {
      buffer.writeln(row.join(' | '));
    }

    return utf8.encode(buffer.toString());
  }
}

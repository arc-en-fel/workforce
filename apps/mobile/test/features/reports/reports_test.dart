/// Phase 8: Reports Tests
library reports_test;

import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/features/reports/data/models/report_models.dart';

void main() {
  group('Report Models', () {
    // =====================================================================
    // ATTENDANCE REPORT TESTS
    // =====================================================================

    group('AttendanceReportRow', () {
      test('fromJson creates AttendanceReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'department': 'Engineering',
          'present_days': 20,
          'absent_days': 2,
          'late_arrivals': 3,
          'overtime_hours': 15.5,
          'attendance_percentage': 90.5,
        };

        final row = AttendanceReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.employeeName, 'John Doe');
        expect(row.department, 'Engineering');
        expect(row.presentDays, 20);
        expect(row.absentDays, 2);
        expect(row.lateArrivals, 3);
        expect(row.overtimeHours, 15.5);
        expect(row.attendancePercentage, 90.5);
      });

      test('toJson serializes AttendanceReportRow correctly', () {
        final row = AttendanceReportRow(
          employeeId: 'emp-1',
          employeeName: 'John Doe',
          department: 'Engineering',
          presentDays: 20,
          absentDays: 2,
          lateArrivals: 3,
          overtimeHours: 15.5,
          attendancePercentage: 90.5,
        );

        final json = row.toJson();

        expect(json['employee_id'], 'emp-1');
        expect(json['employee_name'], 'John Doe');
        expect(json['department'], 'Engineering');
        expect(json['present_days'], 20);
      });

      test('JSON roundtrip maintains all fields', () {
        final original = AttendanceReportRow(
          employeeId: 'emp-1',
          employeeName: 'Jane Smith',
          department: 'Sales',
          presentDays: 22,
          absentDays: 0,
          lateArrivals: 1,
          overtimeHours: 8.0,
          attendancePercentage: 100.0,
        );

        final json = original.toJson();
        final restored = AttendanceReportRow.fromJson(json);

        expect(restored.employeeId, original.employeeId);
        expect(restored.employeeName, original.employeeName);
        expect(restored.department, original.department);
        expect(restored.presentDays, original.presentDays);
        expect(restored.absentDays, original.absentDays);
      });

      test('handles null optional fields', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'department': null,
          'present_days': 20,
          'absent_days': 2,
          'late_arrivals': 3,
          'overtime_hours': 15.5,
          'attendance_percentage': 90.5,
        };

        final row = AttendanceReportRow.fromJson(json);

        expect(row.department, isNull);
      });
    });

    group('AttendanceReportSummary', () {
      test('fromRows calculates summary correctly', () {
        final rows = [
          AttendanceReportRow(
            employeeId: 'emp-1',
            employeeName: 'John Doe',
            department: 'Engineering',
            presentDays: 20,
            absentDays: 2,
            lateArrivals: 1,
            overtimeHours: 10.0,
            attendancePercentage: 90.9,
          ),
          AttendanceReportRow(
            employeeId: 'emp-2',
            employeeName: 'Jane Smith',
            department: 'Sales',
            presentDays: 22,
            absentDays: 0,
            lateArrivals: 0,
            overtimeHours: 5.0,
            attendancePercentage: 100.0,
          ),
        ];

        final summary = AttendanceReportSummary.fromRows(rows);

        expect(summary.totalDays, 44);
        expect(summary.totalPresent, 42);
        expect(summary.totalAbsent, 2);
        expect(summary.totalLate, 1);
        expect(summary.totalOvertimeHours, 15.0);
        expect(summary.averageAttendancePercentage, closeTo(95.45, 0.1));
      });

      test('fromRows handles empty list', () {
        final summary = AttendanceReportSummary.fromRows([]);

        expect(summary.totalDays, 0);
        expect(summary.totalPresent, 0);
        expect(summary.totalAbsent, 0);
      });
    });

    // =====================================================================
    // LEAVE REPORT TESTS
    // =====================================================================

    group('LeaveReportRow', () {
      test('fromJson creates LeaveReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'leave_type': 'Annual Leave',
          'total_days': 20.0,
          'used_days': 5.0,
          'remaining_days': 15.0,
          'pending_requests': 1,
          'approved_requests': 2,
          'rejected_requests': 0,
        };

        final row = LeaveReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.employeeName, 'John Doe');
        expect(row.leaveType, 'Annual Leave');
        expect(row.totalDays, 20.0);
        expect(row.usedDays, 5.0);
        expect(row.remainingDays, 15.0);
      });

      test('toJson serializes LeaveReportRow correctly', () {
        final row = LeaveReportRow(
          employeeId: 'emp-1',
          employeeName: 'John Doe',
          leaveType: 'Annual Leave',
          totalDays: 20.0,
          usedDays: 5.0,
          remainingDays: 15.0,
          pendingRequests: 1,
          approvedRequests: 2,
          rejectedRequests: 0,
        );

        final json = row.toJson();

        expect(json['employee_id'], 'emp-1');
        expect(json['leave_type'], 'Annual Leave');
      });
    });

    group('LeaveSummaryByType', () {
      test('fromRows aggregates by leave type correctly', () {
        final rows = [
          LeaveReportRow(
            employeeId: 'emp-1',
            employeeName: 'John Doe',
            leaveType: 'Annual Leave',
            totalDays: 20.0,
            usedDays: 5.0,
            remainingDays: 15.0,
            pendingRequests: 0,
            approvedRequests: 0,
            rejectedRequests: 0,
          ),
          LeaveReportRow(
            employeeId: 'emp-2',
            employeeName: 'Jane Smith',
            leaveType: 'Annual Leave',
            totalDays: 20.0,
            usedDays: 10.0,
            remainingDays: 10.0,
            pendingRequests: 0,
            approvedRequests: 0,
            rejectedRequests: 0,
          ),
          LeaveReportRow(
            employeeId: 'emp-3',
            employeeName: 'Bob Wilson',
            leaveType: 'Sick Leave',
            totalDays: 10.0,
            usedDays: 2.0,
            remainingDays: 8.0,
            pendingRequests: 0,
            approvedRequests: 0,
            rejectedRequests: 0,
          ),
        ];

        final summary = LeaveSummaryByType.fromRows('Annual Leave', rows);

        expect(summary.leaveType, 'Annual Leave');
        expect(summary.employeeCount, 2);
        expect(summary.totalBalance, 40.0);
        expect(summary.usedDays, 15.0);
        expect(summary.availableDays, 25.0);
      });
    });

    // =====================================================================
    // PAYROLL REPORT TESTS
    // =====================================================================

    group('PayrollReportRow', () {
      test('fromJson creates PayrollReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'base_salary': 50000.0,
          'allowances': 5000.0,
          'deductions': 7500.0,
          'net_salary': 47500.0,
          'payment_status': 'PAID',
          'payment_date': '2026-11-30',
        };

        final row = PayrollReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.employeeName, 'John Doe');
        expect(row.baseSalary, 50000.0);
        expect(row.allowances, 5000.0);
        expect(row.deductions, 7500.0);
        expect(row.netSalary, 47500.0);
        expect(row.paymentStatus, 'PAID');
      });

      test('JSON roundtrip preserves salary data', () {
        final original = PayrollReportRow(
          employeeId: 'emp-1',
          employeeName: 'John Doe',
          baseSalary: 50000.0,
          allowances: 5000.0,
          deductions: 7500.0,
          netSalary: 47500.0,
          paymentStatus: 'PAID',
          paymentDate: DateTime(2026, 11, 30),
        );

        final json = original.toJson();
        final restored = PayrollReportRow.fromJson(json);

        expect(restored.baseSalary, original.baseSalary);
        expect(restored.netSalary, original.netSalary);
      });
    });

    group('PayrollReportSummary', () {
      test('fromRows calculates totals correctly', () {
        final rows = [
          PayrollReportRow(
            employeeId: 'emp-1',
            employeeName: 'John Doe',
            baseSalary: 50000.0,
            allowances: 5000.0,
            deductions: 7500.0,
            netSalary: 47500.0,
            paymentStatus: 'PAID',
            paymentDate: DateTime.now(),
          ),
          PayrollReportRow(
            employeeId: 'emp-2',
            employeeName: 'Jane Smith',
            baseSalary: 60000.0,
            allowances: 6000.0,
            deductions: 9000.0,
            netSalary: 57000.0,
            paymentStatus: 'PAID',
            paymentDate: DateTime.now(),
          ),
        ];

        final summary = PayrollReportSummary.fromRows(rows);

        expect(summary.totalBaseSalary, 110000.0);
        expect(summary.totalAllowances, 11000.0);
        expect(summary.totalDeductions, 16500.0);
        expect(summary.totalNetSalary, 104500.0);
        expect(summary.employeeCount, 2);
      });
    });

    // =====================================================================
    // LOAN REPORT TESTS
    // =====================================================================

    group('LoanReportRow', () {
      test('fromJson creates LoanReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'total_outstanding': 25000.0,
          'total_disbursed': 100000.0,
          'total_repaid': 75000.0,
          'active_loans': 1,
        };

        final row = LoanReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.employeeName, 'John Doe');
        expect(row.totalOutstanding, 25000.0);
        expect(row.activeLoans, 1);
      });

      test('JSON roundtrip preserves loan data', () {
        final original = LoanReportRow(
          employeeId: 'emp-1',
          employeeName: 'John Doe',
          totalOutstanding: 25000.0,
          totalDisbursed: 100000.0,
          totalRepaid: 75000.0,
          activeLoans: 1,
        );

        final json = original.toJson();
        final restored = LoanReportRow.fromJson(json);

        expect(restored.totalOutstanding, original.totalOutstanding);
        expect(restored.activeLoans, original.activeLoans);
      });
    });

    // =====================================================================
    // ADVANCE REPORT TESTS
    // =====================================================================

    group('AdvanceReportRow', () {
      test('fromJson creates AdvanceReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'total_outstanding': 15000.0,
          'total_disbursed': 50000.0,
          'total_repaid': 35000.0,
          'active_advances': 1,
        };

        final row = AdvanceReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.employeeName, 'John Doe');
        expect(row.totalOutstanding, 15000.0);
        expect(row.activeAdvances, 1);
      });
    });

    // =====================================================================
    // FORMATTING TESTS
    // =====================================================================

    group('Formatting Functions', () {
      test('formatCurrency formats currency correctly', () {
        final formatted = formatCurrency(50000.00);
        expect(formatted, contains('50,000'));
        expect(formatted, contains('₹'));
      });

      test('formatDate formats date correctly', () {
        final date = DateTime(2026, 11, 26);
        final formatted = formatDate(date);
        expect(formatted, contains('26'));
        expect(formatted, contains('Nov'));
        expect(formatted, contains('2026'));
      });

      test('formatPercentage formats percentage correctly', () {
        final formatted = formatPercentage(95.5);
        expect(formatted, '95.50%');
      });
    });

    // =====================================================================
    // FILTER TESTS
    // =====================================================================

    group('ReportFilter', () {
      test('toJson excludes null values', () {
        final filter = ReportFilter(
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30),
          department: 'Engineering',
          leaveType: null,
          limit: 50,
          offset: 0,
        );

        final json = filter.toJson();

        expect(json.containsKey('start_date'), true);
        expect(json.containsKey('end_date'), true);
        expect(json.containsKey('department'), true);
        expect(json.containsKey('leave_type'), false);
        expect(json['limit'], 50);
      });
    });

    // =====================================================================
    // EXPENSE REPORT TESTS
    // =====================================================================

    group('ExpenseReportRow', () {
      test('fromJson creates ExpenseReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'category': 'Travel',
          'total_submitted': 10000.0,
          'total_approved': 8000.0,
          'total_rejected': 2000.0,
          'pending_count': 0,
        };

        final row = ExpenseReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.category, 'Travel');
        expect(row.totalApproved, 8000.0);
      });
    });

    // =====================================================================
    // ALLOWANCE REPORT TESTS
    // =====================================================================

    group('AllowanceReportRow', () {
      test('fromJson creates AllowanceReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'allowance_type': 'Housing',
          'monthly_amount': 5000.0,
          'total_for_period': 5000.0,
        };

        final row = AllowanceReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.allowanceType, 'Housing');
        expect(row.monthlyAmount, 5000.0);
      });
    });

    // =====================================================================
    // DEDUCTION REPORT TESTS
    // =====================================================================

    group('DeductionReportRow', () {
      test('fromJson creates DeductionReportRow correctly', () {
        final json = {
          'employee_id': 'emp-1',
          'employee_name': 'John Doe',
          'deduction_type': 'Tax',
          'amount': 7500.0,
        };

        final row = DeductionReportRow.fromJson(json);

        expect(row.employeeId, 'emp-1');
        expect(row.deductionType, 'Tax');
        expect(row.amount, 7500.0);
      });
    });
  });
}

/// Phase 5: Unit tests for Advances & Loans models
/// These tests validate Dart model serialization, enum conversions, and computed properties
/// Status: Code written, ready to execute with `flutter test`

import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/models/advance.dart';
import 'package:workforce_app/models/loan.dart';

void main() {
  group('Advance Models', () {
    test('AdvanceStatus enum conversions', () {
      expect(AdvanceStatus.submitted.displayName(), 'submitted');
      expect(AdvanceStatus.approved.displayName(), 'approved');
      expect(AdvanceStatus.fromString('submitted'), AdvanceStatus.submitted);
      expect(AdvanceStatus.fromString('approved'), AdvanceStatus.approved);
      expect(AdvanceStatus.fromString('invalid'), AdvanceStatus.submitted); // fallback
    });

    test('AdvanceRequest JSON serialization roundtrip', () {
      final request = AdvanceRequest(
        id: 'test-123',
        companyId: 'company-456',
        employeeId: 'emp-789',
        requestedAmount: 10000,
        reason: 'Emergency medical expense',
        status: AdvanceStatus.approved,
        approvedAmount: 9500,
        submittedAt: DateTime(2026, 11, 21),
      );

      final json = request.toJson();
      expect(json['id'], 'test-123');
      expect(json['requested_amount'], 10000);
      expect(json['status'], 'APPROVED');

      final reconstructed = AdvanceRequest.fromJson(json);
      expect(reconstructed.id, request.id);
      expect(reconstructed.requestedAmount, request.requestedAmount);
      expect(reconstructed.status, AdvanceStatus.approved);
    });

    test('AdvanceRequest computed properties', () {
      final disbursed = AdvanceRequest(
        id: 'adv-1',
        companyId: 'co-1',
        employeeId: 'emp-1',
        requestedAmount: 5000,
        reason: 'Test',
        status: AdvanceStatus.disbursed,
        submittedAt: DateTime.now(),
      );
      expect(disbursed.isDisbursed, true);
      expect(disbursed.isPending, false);

      final pending = AdvanceRequest(
        id: 'adv-2',
        companyId: 'co-1',
        employeeId: 'emp-1',
        requestedAmount: 5000,
        reason: 'Test',
        status: AdvanceStatus.submitted,
        submittedAt: DateTime.now(),
      );
      expect(pending.isPending, true);
      expect(pending.isRejected, false);
    });

    test('AdvanceBalance calculations', () {
      final balance = AdvanceBalance(
        advanceId: 'adv-1',
        approvedAmount: 10000,
        totalRepaid: 3000,
        outstanding: 7000,
      );
      expect(balance.isPaid, false);
      expect(balance.hasOutstanding, true);

      final paid = AdvanceBalance(
        advanceId: 'adv-2',
        approvedAmount: 5000,
        totalRepaid: 5000,
        outstanding: 0,
      );
      expect(paid.isPaid, true);
      expect(paid.hasOutstanding, false);
    });

    test('AdvanceRepayment JSON serialization', () {
      final repayment = AdvanceRepayment(
        id: 'rep-1',
        companyId: 'co-1',
        employeeId: 'emp-1',
        advanceId: 'adv-1',
        kind: 'installment',
        amount: 1000,
        repaymentDate: DateTime(2026, 12, 31),
        reason: 'Scheduled installment 1 of 3',
        createdAt: DateTime(2026, 11, 21),
      );

      final json = repayment.toJson();
      expect(json['kind'], 'installment');
      expect(json['amount'], 1000);

      final reconstructed = AdvanceRepayment.fromJson(json);
      expect(reconstructed.kind, 'installment');
      expect(reconstructed.amount, 1000);
    });
  });

  group('Loan Models', () {
    test('LoanStatus enum conversions', () {
      expect(LoanStatus.submitted.displayName(), 'submitted');
      expect(LoanStatus.active.displayName(), 'active');
      expect(LoanStatus.fromString('active'), LoanStatus.active);
      expect(LoanStatus.fromString('invalid'), LoanStatus.submitted);
    });

    test('LoanApplication JSON serialization roundtrip', () {
      final app = LoanApplication(
        id: 'loan-123',
        companyId: 'company-456',
        employeeId: 'emp-789',
        principalAmount: 100000,
        requestedMonths: 36,
        requestedInterestRate: 5,
        reason: 'Home improvement',
        status: LoanStatus.approved,
        approvedPrincipalAmount: 100000,
        approvedMonths: 36,
        approvedInterestRate: 5,
        totalInterestAmount: 7500,
        totalAmountDue: 107500,
        monthlyInstallmentAmount: 2986.11,
        submittedAt: DateTime(2026, 11, 21),
      );

      final json = app.toJson();
      expect(json['id'], 'loan-123');
      expect(json['principal_amount'], 100000);
      expect(json['status'], 'APPROVED');

      final reconstructed = LoanApplication.fromJson(json);
      expect(reconstructed.id, app.id);
      expect(reconstructed.principalAmount, 100000);
      expect(reconstructed.status, LoanStatus.approved);
    });

    test('Loan interest calculation: simple, baked-in', () {
      // Formula: interest = principal × (rate/100) × (months/12)
      // Example: 10,000 @ 5% for 10 months
      // Interest = 10,000 × 0.05 × (10/12) = 416.67
      // Total = 10,416.67
      // Monthly = 10,416.67 / 10 = 1,041.67

      const principal = 10000.0;
      const rate = 5.0;
      const months = 10;
      const annualInterest = principal * (rate / 100);
      const totalInterest = annualInterest * (months / 12);
      const totalAmount = principal + totalInterest;
      const monthlyInstallment = totalAmount / months;

      expect(totalInterest, closeTo(416.67, 0.01));
      expect(totalAmount, closeTo(10416.67, 0.01));
      expect(monthlyInstallment, closeTo(1041.67, 0.01));
    });

    test('LoanScheduleEntry computed properties', () {
      final overdue = LoanScheduleEntry(
        id: 'sch-1',
        companyId: 'co-1',
        loanId: 'loan-1',
        installmentNumber: 1,
        dueDate: DateTime(2026, 10, 31), // past date
        principalAmount: 1000,
        interestAmount: 50,
        totalDue: 1050,
        paidAmount: 0,
        status: 'PENDING',
        createdAt: DateTime.now(),
      );
      expect(overdue.isOverdue, true);
      expect(overdue.isPaid, false);

      final paid = LoanScheduleEntry(
        id: 'sch-2',
        companyId: 'co-1',
        loanId: 'loan-1',
        installmentNumber: 1,
        dueDate: DateTime(2026, 12, 31),
        principalAmount: 1000,
        interestAmount: 50,
        totalDue: 1050,
        paidAmount: 1050,
        status: 'PAID',
        createdAt: DateTime.now(),
      );
      expect(paid.isPaid, true);
      expect(paid.remainingAmount, 0);
    });

    test('LoanBalance calculations', () {
      final active = LoanBalance(
        loanId: 'loan-1',
        totalAmountDue: 107500,
        totalRepaid: 30000,
        outstanding: 77500,
      );
      expect(active.isPaid, false);
      expect(active.hasOutstanding, true);

      final settled = LoanBalance(
        loanId: 'loan-2',
        totalAmountDue: 50000,
        totalRepaid: 50000,
        outstanding: 0,
      );
      expect(settled.isPaid, true);
      expect(settled.hasOutstanding, false);
    });

    test('LoanRepayment JSON serialization', () {
      final repayment = LoanRepayment(
        id: 'lrep-1',
        companyId: 'co-1',
        employeeId: 'emp-1',
        loanId: 'loan-1',
        scheduleInstallmentId: 'sch-1',
        kind: 'installment',
        amount: 1041.67,
        repaymentDate: DateTime(2026, 12, 31),
        reason: 'Monthly installment 1 of 36',
        createdAt: DateTime(2026, 12, 31),
      );

      final json = repayment.toJson();
      expect(json['kind'], 'installment');
      expect(json['amount'], 1041.67);

      final reconstructed = LoanRepayment.fromJson(json);
      expect(reconstructed.kind, 'installment');
      expect(reconstructed.amount, 1041.67);
    });

    test('Loan policy with zero default interest rate', () {
      final policy = LoanPolicy(
        id: 'policy-1',
        companyId: 'co-1',
        version: 1,
        effectiveFrom: DateTime(2026, 11, 1),
        effectiveTo: DateTime(2026, 12, 31),
        minServiceDays: 90,
        maxOutstandingBalance: 500000,
        maxSingleLoanAmount: 200000,
        maxSingleLoanMonths: 60,
        defaultInterestRate: 0,
        allowEmployeeInterestRateRequest: false,
        requireManagerApproval: false,
        requireSupportingDocument: false,
        adminApprovalThresholdMonths: 36,
        createdAt: DateTime.now(),
      );

      expect(policy.defaultInterestRate, 0);
      expect(policy.requireManagerApproval, false);
    });
  });

  group('Decimal Precision Tests', () {
    test('INR Paise precision (2 decimal places)', () {
      // Verify that amounts maintain 2 decimal precision
      const amount1 = 1234.56;
      const amount2 = 9999.99;
      const amount3 = 0.01;

      expect(amount1, 1234.56);
      expect(amount2, 9999.99);
      expect(amount3, 0.01);

      // Addition precision
      final sum = amount1 + amount2 + amount3;
      expect(sum, closeTo(11234.56, 0.001));
    });

    test('Loan schedule: equal distribution with remainder', () {
      // 10,416.67 total / 10 months = 1,041.67 per month
      // 1,041.67 × 10 = 10,416.70 (rounding accumulation)
      // Last installment adjusted to exact total

      const total = 10416.67;
      const months = 10;
      const monthlyBase = (total / months).floorToDouble();
      final remainder = total - (monthlyBase * months);

      expect(monthlyBase, closeTo(1041.66, 0.01));
      expect(remainder, closeTo(0.07, 0.01));

      // In production RPC, last installment = monthlyBase + remainder
      final lastInstallment = monthlyBase + remainder;
      expect(lastInstallment, closeTo(1041.73, 0.01));
    });
  });
}

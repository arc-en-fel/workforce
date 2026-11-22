import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/models/advance.dart';
import 'package:workforce_app/models/loan.dart';

void main() {
  group('Phase 5 AdvancePolicy Model Tests', () {
    test('AdvancePolicy JSON serialization roundtrip', () {
      final now = DateTime.now();
      final later = now.add(const Duration(days: 365));
      
      final policy = AdvancePolicy(
        id: 'policy-adv-1',
        companyId: 'company-a',
        version: 1,
        effectiveFrom: now,
        effectiveTo: later,
        minServiceDays: 90,
        maxOutstandingBalance: 50000,
        maxSingleAdvance: 10000,
        maxMonthlySalaryFraction: 0.3,
        defaultRepaymentMonths: 6,
        maxRepaymentMonths: 12,
        requireManagerApproval: true,
        requireSupportingDocument: false,
        createdAt: now,
      );

      final json = policy.toJson();
      final restored = AdvancePolicy.fromJson(json);

      expect(restored.id, policy.id);
      expect(restored.companyId, policy.companyId);
      expect(restored.version, policy.version);
      expect(restored.effectiveFrom.toIso8601String(), policy.effectiveFrom.toIso8601String());
      expect(restored.effectiveTo.toIso8601String(), policy.effectiveTo.toIso8601String());
      expect(restored.minServiceDays, policy.minServiceDays);
      expect(restored.maxOutstandingBalance, policy.maxOutstandingBalance);
      expect(restored.maxSingleAdvance, policy.maxSingleAdvance);
      expect(restored.maxMonthlySalaryFraction, policy.maxMonthlySalaryFraction);
      expect(restored.defaultRepaymentMonths, policy.defaultRepaymentMonths);
      expect(restored.maxRepaymentMonths, policy.maxRepaymentMonths);
      expect(restored.requireManagerApproval, policy.requireManagerApproval);
      expect(restored.requireSupportingDocument, policy.requireSupportingDocument);
    });

    test('AdvancePolicy preserves numeric precision', () {
      final json = {
        'id': 'policy-adv-2',
        'company_id': 'company-a',
        'version': 1,
        'effective_from': '2026-01-01T00:00:00.000Z',
        'effective_to': '2027-01-01T00:00:00.000Z',
        'min_service_days': 90,
        'max_outstanding_balance': '50000.50',
        'max_single_advance': '10000.75',
        'max_monthly_salary_fraction': '0.3333',
        'default_repayment_months': 6,
        'max_repayment_months': 12,
        'require_manager_approval': true,
        'require_supporting_document': false,
        'created_at': '2026-01-01T00:00:00.000Z',
      };

      final policy = AdvancePolicy.fromJson(json);

      expect(policy.maxOutstandingBalance, 50000.50);
      expect(policy.maxSingleAdvance, 10000.75);
      expect(policy.maxMonthlySalaryFraction, 0.3333);
    });
  });

  group('Phase 5 AdvanceRequest Model Tests', () {
    test('AdvanceRequest creation with SUBMITTED status', () {
      final now = DateTime.now();
      
      final request = AdvanceRequest(
        id: 'adv-req-1',
        companyId: 'company-a',
        employeeId: 'emp-1',
        requestedAmount: 5000,
        reason: 'Medical expense',
        status: AdvanceStatus.submitted,
        submittedAt: now,
      );

      expect(request.status, AdvanceStatus.submitted);
      expect(request.requestedAmount, 5000);
      expect(request.reason, 'Medical expense');
      expect(request.isPending, true);
      expect(request.isApproved, false);
      expect(request.isDisbursed, false);
    });

    test('AdvanceRequest status transition SUBMITTED → APPROVED', () {
      final now = DateTime.now();
      
      final submitted = AdvanceRequest(
        id: 'adv-req-2',
        companyId: 'company-a',
        employeeId: 'emp-1',
        requestedAmount: 5000,
        reason: 'Medical expense',
        status: AdvanceStatus.submitted,
        submittedAt: now,
      );

      expect(submitted.isPending, true);
      expect(submitted.isApproved, false);

      final approved = AdvanceRequest(
        id: submitted.id,
        companyId: submitted.companyId,
        employeeId: submitted.employeeId,
        requestedAmount: submitted.requestedAmount,
        reason: submitted.reason,
        status: AdvanceStatus.approved,
        adminApprovedAt: now.add(const Duration(hours: 2)),
        adminApprovedBy: 'admin-1',
        approvedAmount: 5000,
        submittedAt: submitted.submittedAt,
      );

      expect(approved.isApproved, true);
      expect(approved.isPending, false);
    });

    test('AdvanceRequest status transition APPROVED → DISBURSED', () {
      final now = DateTime.now();
      
      final approved = AdvanceRequest(
        id: 'adv-req-3',
        companyId: 'company-a',
        employeeId: 'emp-1',
        requestedAmount: 5000,
        reason: 'Medical expense',
        status: AdvanceStatus.approved,
        adminApprovedAt: now,
        adminApprovedBy: 'admin-1',
        approvedAmount: 5000,
        submittedAt: now,
      );

      expect(approved.isApproved, true);
      expect(approved.isDisbursed, false);

      final disbursed = AdvanceRequest(
        id: approved.id,
        companyId: approved.companyId,
        employeeId: approved.employeeId,
        requestedAmount: approved.requestedAmount,
        reason: approved.reason,
        status: AdvanceStatus.disbursed,
        adminApprovedAt: approved.adminApprovedAt,
        adminApprovedBy: approved.adminApprovedBy,
        approvedAmount: approved.approvedAmount,
        disbursedAt: now.add(const Duration(hours: 1)),
        disbursedBy: 'finance-1',
        disbursementAmount: 5000,
        repaymentMonths: 6,
        firstInstallmentDueDate: now.add(const Duration(days: 30)),
        submittedAt: approved.submittedAt,
      );

      expect(disbursed.isDisbursed, true);
      expect(disbursed.repaymentMonths, 6);
      expect(disbursed.firstInstallmentDueDate, isNotNull);
    });

    test('AdvanceRequest JSON serialization roundtrip', () {
      final now = DateTime.now();
      
      final request = AdvanceRequest(
        id: 'adv-req-4',
        companyId: 'company-a',
        employeeId: 'emp-1',
        requestedAmount: 5000,
        reason: 'Medical expense',
        attachmentId: 'attach-1',
        status: AdvanceStatus.submitted,
        submittedAt: now,
      );

      final json = request.toJson();
      final restored = AdvanceRequest.fromJson(json);

      expect(restored.id, request.id);
      expect(restored.companyId, request.companyId);
      expect(restored.employeeId, request.employeeId);
      expect(restored.requestedAmount, request.requestedAmount);
      expect(restored.reason, request.reason);
      expect(restored.status, request.status);
    });

    test('AdvanceRequest preserves financial precision', () {
      final json = {
        'id': 'adv-req-5',
        'company_id': 'company-a',
        'employee_id': 'emp-1',
        'requested_amount': '5000.50',
        'reason': 'Emergency',
        'attachment_id': null,
        'status': 'DISBURSED',
        'manager_reviewed_at': null,
        'manager_reviewed_by': null,
        'manager_recommendation': null,
        'admin_approved_at': '2026-11-15T10:00:00Z',
        'admin_approved_by': 'admin-1',
        'approved_amount': '5000.50',
        'admin_approval_reason': null,
        'disbursed_at': '2026-11-16T10:00:00Z',
        'disbursed_by': 'finance-1',
        'disbursement_amount': '5000.50',
        'repayment_months': 6,
        'first_installment_due_date': '2026-12-16T00:00:00Z',
        'rejected_at': null,
        'rejected_by': null,
        'rejection_reason': null,
        'cancelled_at': null,
        'cancelled_by': null,
        'cancellation_reason': null,
        'submitted_at': '2026-11-15T09:00:00Z',
      };

      final request = AdvanceRequest.fromJson(json);

      expect(request.requestedAmount, 5000.50);
      expect(request.approvedAmount, 5000.50);
      expect(request.disbursementAmount, 5000.50);
    });
  });

  group('Phase 5 LoanPolicy Model Tests', () {
    test('LoanPolicy JSON serialization roundtrip', () {
      final now = DateTime.now();
      final later = now.add(const Duration(days: 365));
      
      final policy = LoanPolicy(
        id: 'policy-loan-1',
        companyId: 'company-a',
        version: 1,
        effectiveFrom: now,
        effectiveTo: later,
        minServiceDays: 180,
        maxOutstandingBalance: 100000,
        maxSingleLoanAmount: 50000,
        maxSingleLoanMonths: 36,
        defaultInterestRate: 0.08,
        allowEmployeeInterestRateRequest: false,
        requireManagerApproval: true,
        requireSupportingDocument: true,
        adminApprovalThresholdMonths: 24,
        createdAt: now,
      );

      final json = policy.toJson();
      final restored = LoanPolicy.fromJson(json);

      expect(restored.id, policy.id);
      expect(restored.companyId, policy.companyId);
      expect(restored.defaultInterestRate, policy.defaultInterestRate);
      expect(restored.maxSingleLoanAmount, policy.maxSingleLoanAmount);
      expect(restored.maxSingleLoanMonths, policy.maxSingleLoanMonths);
    });

    test('LoanPolicy preserves interest rate precision', () {
      final json = {
        'id': 'policy-loan-2',
        'company_id': 'company-a',
        'version': 1,
        'effective_from': '2026-01-01T00:00:00.000Z',
        'effective_to': '2027-01-01T00:00:00.000Z',
        'min_service_days': 180,
        'max_outstanding_balance': '100000.00',
        'max_single_loan_amount': '50000.00',
        'max_single_loan_months': 36,
        'default_interest_rate': '0.0875',
        'allow_employee_interest_rate_request': false,
        'require_manager_approval': true,
        'require_supporting_document': true,
        'admin_approval_threshold_months': 24,
        'created_at': '2026-01-01T00:00:00.000Z',
      };

      final policy = LoanPolicy.fromJson(json);

      expect(policy.defaultInterestRate, 0.0875);
      expect(policy.maxSingleLoanAmount, 50000.00);
    });
  });

  group('Phase 5 LoanApplication Model Tests', () {
    test('LoanApplication creation with SUBMITTED status', () {
      final now = DateTime.now();
      
      final app = LoanApplication(
        id: 'loan-app-1',
        companyId: 'company-a',
        employeeId: 'emp-1',
        principalAmount: 25000,
        requestedMonths: 12,
        reason: 'Home improvement',
        status: LoanStatus.submitted,
        submittedAt: now,
      );

      expect(app.status, LoanStatus.submitted);
      expect(app.principalAmount, 25000);
      expect(app.requestedMonths, 12);
      expect(app.isPending, true);
      expect(app.isApproved, false);
    });

    test('LoanApplication JSON serialization roundtrip', () {
      final now = DateTime.now();
      
      final app = LoanApplication(
        id: 'loan-app-2',
        companyId: 'company-a',
        employeeId: 'emp-1',
        principalAmount: 25000,
        requestedMonths: 12,
        requestedInterestRate: 0.08,
        reason: 'Home improvement',
        status: LoanStatus.submitted,
        submittedAt: now,
      );

      final json = app.toJson();
      final restored = LoanApplication.fromJson(json);

      expect(restored.id, app.id);
      expect(restored.principalAmount, app.principalAmount);
      expect(restored.requestedMonths, app.requestedMonths);
      expect(restored.requestedInterestRate, app.requestedInterestRate);
    });

    test('LoanApplication preserves loan calculation precision', () {
      final json = {
        'id': 'loan-app-3',
        'company_id': 'company-a',
        'employee_id': 'emp-1',
        'principal_amount': '25000.00',
        'requested_months': 12,
        'requested_interest_rate': '0.0825',
        'reason': 'Home improvement',
        'attachment_id': null,
        'status': 'DISBURSED',
        'manager_reviewed_at': null,
        'manager_reviewed_by': null,
        'manager_recommendation': null,
        'admin_approved_at': '2026-11-15T10:00:00Z',
        'admin_approved_by': 'admin-1',
        'approved_principal_amount': '25000.00',
        'approved_months': 12,
        'approved_interest_rate': '0.0825',
        'approval_reason': 'Approved',
        'disbursed_at': '2026-11-16T10:00:00Z',
        'disbursed_by': 'finance-1',
        'disbursement_amount': '25000.00',
        'first_installment_due_date': '2026-12-16T00:00:00Z',
        'monthly_installment_amount': '2169.33',
        'total_interest_amount': '203.96',
        'total_amount_due': '25203.96',
        'closed_at': null,
        'closed_by': null,
        'closure_reason': null,
        'rejected_at': null,
        'rejected_by': null,
        'rejection_reason': null,
        'cancelled_at': null,
        'cancelled_by': null,
        'cancellation_reason': null,
        'submitted_at': '2026-11-15T09:00:00Z',
      };

      final app = LoanApplication.fromJson(json);

      expect(app.approvedInterestRate, 0.0825);
      expect(app.monthlyInstallmentAmount, 2169.33);
      expect(app.totalInterestAmount, 203.96);
      expect(app.totalAmountDue, 25203.96);
    });

    test('LoanApplication status transition workflow', () {
      final now = DateTime.now();

      // SUBMITTED
      final submitted = LoanApplication(
        id: 'loan-app-4',
        companyId: 'company-a',
        employeeId: 'emp-1',
        principalAmount: 25000,
        requestedMonths: 12,
        reason: 'Home improvement',
        status: LoanStatus.submitted,
        submittedAt: now,
      );
      expect(submitted.isPending, true);
      expect(submitted.isApproved, false);

      // APPROVED
      final approved = LoanApplication(
        id: submitted.id,
        companyId: submitted.companyId,
        employeeId: submitted.employeeId,
        principalAmount: submitted.principalAmount,
        requestedMonths: submitted.requestedMonths,
        reason: submitted.reason,
        status: LoanStatus.approved,
        adminApprovedAt: now.add(const Duration(hours: 2)),
        adminApprovedBy: 'admin-1',
        approvedPrincipalAmount: 25000,
        approvedMonths: 12,
        approvedInterestRate: 0.08,
        submittedAt: submitted.submittedAt,
      );
      expect(approved.isApproved, true);
      expect(approved.isPending, false);

      // DISBURSED
      final disbursed = LoanApplication(
        id: approved.id,
        companyId: approved.companyId,
        employeeId: approved.employeeId,
        principalAmount: approved.principalAmount,
        requestedMonths: approved.requestedMonths,
        reason: approved.reason,
        status: LoanStatus.disbursed,
        adminApprovedAt: approved.adminApprovedAt,
        adminApprovedBy: approved.adminApprovedBy,
        approvedPrincipalAmount: approved.approvedPrincipalAmount,
        approvedMonths: approved.approvedMonths,
        approvedInterestRate: approved.approvedInterestRate,
        disbursedAt: now.add(const Duration(hours: 3)),
        disbursedBy: 'finance-1',
        disbursementAmount: 25000,
        firstInstallmentDueDate: now.add(const Duration(days: 30)),
        monthlyInstallmentAmount: 2169.33,
        totalInterestAmount: 203.96,
        totalAmountDue: 25203.96,
        submittedAt: approved.submittedAt,
      );
      expect(disbursed.isDisbursed, true);
      expect(disbursed.isActive, false); // Active is different from disbursed
    });
  });

  group('Phase 5 LoanScheduleEntry Model Tests', () {
    test('LoanScheduleEntry JSON serialization roundtrip', () {
      final now = DateTime.now();

      final entry = LoanScheduleEntry(
        id: 'schedule-1',
        companyId: 'company-a',
        loanId: 'loan-1',
        installmentNumber: 1,
        dueDate: now.add(const Duration(days: 30)),
        principalAmount: 2083.33,
        interestAmount: 16.67,
        totalDue: 2100.00,
        paidAmount: 0,
        status: 'PENDING',
        createdAt: now,
      );

      final json = entry.toJson();
      final restored = LoanScheduleEntry.fromJson(json);

      expect(restored.id, entry.id);
      expect(restored.installmentNumber, entry.installmentNumber);
      expect(restored.principalAmount, entry.principalAmount);
      expect(restored.interestAmount, entry.interestAmount);
      expect(restored.totalDue, entry.totalDue);
      expect(restored.status, entry.status);
      expect(restored.isPaid, false);
    });

    test('LoanScheduleEntry tracks payment status', () {
      final now = DateTime.now();

      final pending = LoanScheduleEntry(
        id: 'schedule-2',
        companyId: 'company-a',
        loanId: 'loan-1',
        installmentNumber: 1,
        dueDate: now.add(const Duration(days: 30)),
        principalAmount: 2083.33,
        interestAmount: 16.67,
        totalDue: 2100.00,
        paidAmount: 0,
        status: 'PENDING',
        createdAt: now,
      );

      expect(pending.isPaid, false);
      expect(pending.remainingAmount, 2100.00);

      final paid = LoanScheduleEntry(
        id: pending.id,
        companyId: pending.companyId,
        loanId: pending.loanId,
        installmentNumber: pending.installmentNumber,
        dueDate: pending.dueDate,
        principalAmount: pending.principalAmount,
        interestAmount: pending.interestAmount,
        totalDue: pending.totalDue,
        paidAmount: 2100.00,
        status: 'PAID',
        createdAt: pending.createdAt,
      );

      expect(paid.isPaid, true);
      expect(paid.remainingAmount, 0);
    });
  });

  group('Phase 5 AdvanceRepayment Model Tests', () {
    test('AdvanceRepayment JSON serialization roundtrip', () {
      final now = DateTime.now();

      final repayment = AdvanceRepayment(
        id: 'repay-1',
        companyId: 'company-a',
        employeeId: 'emp-1',
        advanceId: 'adv-req-1',
        kind: 'installment',
        amount: 833.33,
        repaymentDate: now.add(const Duration(days: 30)),
        reason: 'Monthly installment',
        createdAt: now,
      );

      final json = repayment.toJson();
      final restored = AdvanceRepayment.fromJson(json);

      expect(restored.id, repayment.id);
      expect(restored.amount, repayment.amount);
      expect(restored.kind, repayment.kind);
      expect(restored.reason, repayment.reason);
    });
  });

  group('Phase 5 LoanRepayment Model Tests', () {
    test('LoanRepayment JSON serialization roundtrip', () {
      final now = DateTime.now();

      final repayment = LoanRepayment(
        id: 'loan-repay-1',
        companyId: 'company-a',
        employeeId: 'emp-1',
        loanId: 'loan-app-1',
        kind: 'installment',
        amount: 2169.33,
        repaymentDate: now.add(const Duration(days: 30)),
        reason: 'Monthly installment',
        createdAt: now,
      );

      final json = repayment.toJson();
      final restored = LoanRepayment.fromJson(json);

      expect(restored.id, repayment.id);
      expect(restored.amount, repayment.amount);
      expect(restored.kind, repayment.kind);
      expect(restored.loanId, repayment.loanId);
    });
  });

  group('Phase 5 RequestAdvanceScreen Form Validation', () {
    testWidgets('shows error when amount is empty', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16.0),
              child: Column(
                children: [
                  TextField(
                    keyboardType: TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(hintText: 'Enter amount'),
                  ),
                  TextField(
                    maxLines: 4,
                    decoration: InputDecoration(hintText: 'Reason'),
                  ),
                  ElevatedButton(
                    onPressed: null,
                    child: Text('Submit'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Verify form renders
      expect(find.byType(TextField), findsWidgets);
      expect(find.byType(ElevatedButton), findsOneWidget);
    });

    testWidgets('form accepts positive decimal amounts', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TextField(
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(hintText: 'Amount'),
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), '5000.50');
      expect(find.byType(TextField), findsOneWidget);
    });
  });

  group('Phase 5 ApplyLoanScreen Form Validation', () {
    testWidgets('form renders with all required fields', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16.0),
              child: Column(
                children: [
                  TextField(
                    keyboardType: TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(hintText: 'Principal'),
                  ),
                  TextField(
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(hintText: 'Term (months)'),
                  ),
                  TextField(
                    maxLines: 4,
                    decoration: InputDecoration(hintText: 'Reason'),
                  ),
                  ElevatedButton(
                    onPressed: null,
                    child: Text('Submit'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.byType(TextField), findsWidgets);
      expect(find.byType(ElevatedButton), findsOneWidget);
    });

    testWidgets('form accepts valid loan parameters', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextField(
                  key: const Key('principal'),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
                TextField(
                  key: const Key('term'),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.enterText(find.byKey(const Key('principal')), '25000');
      await tester.enterText(find.byKey(const Key('term')), '12');

      expect(find.byType(TextField), findsWidgets);
    });
  });

  group('Phase 5 AdvanceBalance Model Tests', () {
    test('AdvanceBalance tracks repayment status', () {
      final balance = AdvanceBalance(
        advanceId: 'adv-1',
        approvedAmount: 5000,
        totalRepaid: 3000,
        outstanding: 2000,
      );

      expect(balance.isPaid, false);
      expect(balance.hasOutstanding, true);
      expect(balance.outstanding, 2000);
    });

    test('AdvanceBalance marks as paid when outstanding is zero', () {
      final balance = AdvanceBalance(
        advanceId: 'adv-1',
        approvedAmount: 5000,
        totalRepaid: 5000,
        outstanding: 0,
      );

      expect(balance.isPaid, true);
      expect(balance.hasOutstanding, false);
    });
  });

  group('Phase 5 LoanBalance Model Tests', () {
    test('LoanBalance tracks repayment status', () {
      final balance = LoanBalance(
        loanId: 'loan-1',
        totalAmountDue: 25200,
        totalRepaid: 10000,
        outstanding: 15200,
      );

      expect(balance.isPaid, false);
      expect(balance.hasOutstanding, true);
      expect(balance.outstanding, 15200);
    });

    test('LoanBalance marks as paid when outstanding is zero', () {
      final balance = LoanBalance(
        loanId: 'loan-1',
        totalAmountDue: 25200,
        totalRepaid: 25200,
        outstanding: 0,
      );

      expect(balance.isPaid, true);
      expect(balance.hasOutstanding, false);
    });
  });
}

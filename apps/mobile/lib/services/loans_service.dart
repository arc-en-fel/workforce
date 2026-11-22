/// Service layer for Employee Loans (Phase 5)
library loans_service;

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/loan.dart';

class LoansService {
  LoansService({
    required this.supabase,
    required this.companyId,
  });

  final SupabaseClient supabase;
  final String companyId;

  /// Create a loan application (Employee)
  /// Validates against policy: tenure, balance limits, amount limits
  Future<({String loanId, String status, String? error})> createLoanApplication({
    required String employeeId,
    required num principalAmount,
    required int requestedMonths,
    num? requestedInterestRate,
    required String reason,
    String? attachmentId,
  }) async {
    try {
      final result = await supabase.rpc(
        'create_loan_application',
        params: {
          'p_company_id': companyId,
          'p_employee_id': employeeId,
          'p_principal_amount': principalAmount,
          'p_requested_months': requestedMonths,
          'p_requested_interest_rate': requestedInterestRate,
          'p_reason': reason,
          'p_attachment_id': attachmentId,
        },
      );

      if (result == null || result.isEmpty) {
        return (loanId: '', status: 'ERROR', error: 'Empty response');
      }

      final first = result.first as Map<String, dynamic>;
      return (
        loanId: first['loan_id'] as String? ?? '',
        status: first['status'] as String? ?? 'ERROR',
        error: first['error_message'] as String?,
      );
    } on PostgrestException catch (e) {
      return (loanId: '', status: 'ERROR', error: e.message);
    } catch (e) {
      return (loanId: '', status: 'ERROR', error: e.toString());
    }
  }

  /// Request manager review for a loan
  Future<({String reviewId, String status, String? error})> requestManagerReview({
    required String loanId,
    required String recommendation,
  }) async {
    try {
      final sourceKey = const Uuid().v4();
      
      final result = await supabase.rpc(
        'request_manager_review_loan',
        params: {
          'p_company_id': companyId,
          'p_loan_id': loanId,
          'p_recommendation': recommendation,
          'p_idempotency_key': sourceKey,
        },
      );

      if (result == null || result.isEmpty) {
        return (reviewId: '', status: 'ERROR', error: 'Empty response');
      }

      final first = result.first as Map<String, dynamic>;
      return (
        reviewId: first['review_id'] as String? ?? '',
        status: first['status'] as String? ?? 'ERROR',
        error: first['error_message'] as String?,
      );
    } on PostgrestException catch (e) {
      return (reviewId: '', status: 'ERROR', error: e.message);
    } catch (e) {
      return (reviewId: '', status: 'ERROR', error: e.toString());
    }
  }

  /// Approve loan by admin (calculates interest and schedule metadata)
  Future<({String status, num? totalAmountDue, num? monthlyInstallment, String? error})> approveLoan({
    required String loanId,
    required num approvedPrincipal,
    required int approvedMonths,
    required num approvedInterestRate,
    required String approvalReason,
  }) async {
    try {
      final result = await supabase.rpc(
        'approve_loan_by_admin',
        params: {
          'p_company_id': companyId,
          'p_loan_id': loanId,
          'p_approved_principal': approvedPrincipal,
          'p_approved_months': approvedMonths,
          'p_approved_interest_rate': approvedInterestRate,
          'p_approval_reason': approvalReason,
        },
      );

      if (result == null || result.isEmpty) {
        return (status: 'ERROR', totalAmountDue: null, monthlyInstallment: null, error: 'Empty response');
      }

      final first = result.first as Map<String, dynamic>;
      return (
        status: first['status'] as String? ?? 'ERROR',
        totalAmountDue: first['total_amount_due'] != null ? num.parse(first['total_amount_due'].toString()) : null,
        monthlyInstallment: first['monthly_installment'] != null ? num.parse(first['monthly_installment'].toString()) : null,
        error: first['error_message'] as String?,
      );
    } on PostgrestException catch (e) {
      return (status: 'ERROR', totalAmountDue: null, monthlyInstallment: null, error: e.message);
    } catch (e) {
      return (status: 'ERROR', totalAmountDue: null, monthlyInstallment: null, error: e.toString());
    }
  }

  /// Reject loan by admin
  Future<({String status, String? error})> rejectLoan({
    required String loanId,
    required String rejectionReason,
  }) async {
    try {
      final result = await supabase.rpc(
        'reject_loan_by_admin',
        params: {
          'p_company_id': companyId,
          'p_loan_id': loanId,
          'p_rejection_reason': rejectionReason,
        },
      );

      if (result == null || result.isEmpty) {
        return (status: 'ERROR', error: 'Empty response');
      }

      final first = result.first as Map<String, dynamic>;
      return (
        status: first['status'] as String? ?? 'ERROR',
        error: first['error_message'] as String?,
      );
    } on PostgrestException catch (e) {
      return (status: 'ERROR', error: e.message);
    } catch (e) {
      return (status: 'ERROR', error: e.toString());
    }
  }

  /// Disburse loan (creates repayment schedule with 10-60 installments)
  Future<({String status, DateTime? firstDueDate, num? monthlyAmount, num? totalAmountDue, String? error})> disburseLoan({
    required String loanId,
    required DateTime disbursementDate,
  }) async {
    try {
      final sourceKey = const Uuid().v4();
      
      final result = await supabase.rpc(
        'disburse_loan',
        params: {
          'p_company_id': companyId,
          'p_loan_id': loanId,
          'p_disbursement_date': disbursementDate.toIso8601String().split('T')[0],
          'p_source_key': sourceKey,
        },
      );

      if (result == null || result.isEmpty) {
        return (status: 'ERROR', firstDueDate: null, monthlyAmount: null, totalAmountDue: null, error: 'Empty response');
      }

      final first = result.first as Map<String, dynamic>;
      return (
        status: first['status'] as String? ?? 'ERROR',
        firstDueDate: first['first_due_date'] != null ? DateTime.parse(first['first_due_date'] as String) : null,
        monthlyAmount: first['monthly_amount'] != null ? num.parse(first['monthly_amount'].toString()) : null,
        totalAmountDue: first['total_amount_due'] != null ? num.parse(first['total_amount_due'].toString()) : null,
        error: first['error_message'] as String?,
      );
    } on PostgrestException catch (e) {
      return (status: 'ERROR', firstDueDate: null, monthlyAmount: null, totalAmountDue: null, error: e.message);
    } catch (e) {
      return (status: 'ERROR', firstDueDate: null, monthlyAmount: null, totalAmountDue: null, error: e.toString());
    }
  }

  /// Fetch loan application by ID
  Future<LoanApplication?> getLoanApplication(String loanId) async {
    try {
      final response = await supabase
          .from('loan_applications')
          .select()
          .eq('id', loanId)
          .eq('company_id', companyId)
          .maybeSingle();

      if (response == null) return null;
      return LoanApplication.fromJson(response);
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch all loans for an employee
  Future<List<LoanApplication>> getEmployeeLoans(String employeeId) async {
    try {
      final response = await supabase
          .from('loan_applications')
          .select()
          .eq('company_id', companyId)
          .eq('employee_id', employeeId)
          .order('submitted_at', ascending: false);

      return (response as List)
          .map((json) => LoanApplication.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch pending loans for admin approval
  Future<List<LoanApplication>> getPendingLoans() async {
    try {
      final response = await supabase
          .from('loan_applications')
          .select()
          .eq('company_id', companyId)
          .inFilter('status', ['PENDING_ADMIN_APPROVAL', 'MANAGER_REVIEWED'])
          .order('submitted_at', ascending: true);

      return (response as List)
          .map((json) => LoanApplication.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch active loans for an employee
  Future<List<LoanApplication>> getActiveLoans(String employeeId) async {
    try {
      final response = await supabase
          .from('loan_applications')
          .select()
          .eq('company_id', companyId)
          .eq('employee_id', employeeId)
          .inFilter('status', ['ACTIVE', 'DISBURSED'])
          .order('first_installment_due_date', ascending: true);

      return (response as List)
          .map((json) => LoanApplication.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch repayment schedule for a loan
  Future<List<LoanScheduleEntry>> getLoanSchedule(String loanId) async {
    try {
      final response = await supabase
          .from('loan_repayment_schedules')
          .select()
          .eq('company_id', companyId)
          .eq('loan_id', loanId)
          .order('installment_number', ascending: true);

      return (response as List)
          .map((json) => LoanScheduleEntry.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch repayment history for a loan
  Future<List<LoanRepayment>> getLoanRepayments(String loanId) async {
    try {
      final response = await supabase
          .from('loan_repayments')
          .select()
          .eq('company_id', companyId)
          .eq('loan_id', loanId)
          .order('repayment_date', ascending: false);

      return (response as List)
          .map((json) => LoanRepayment.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Calculate outstanding balance for a loan
  Future<num> getLoanOutstandingBalance(String loanId) async {
    try {
      final loan = await getLoanApplication(loanId);
      if (loan == null || loan.totalAmountDue == null) return 0;

      final repayments = await getLoanRepayments(loanId);
      final totalRepaid = repayments.fold<num>(0, (sum, r) => sum + r.amount);

      return (loan.totalAmountDue! - totalRepaid).abs().toDouble();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch loan policy for company
  Future<LoanPolicy?> getLoanPolicy() async {
    try {
      final response = await supabase
          .from('loan_policies')
          .select()
          .eq('company_id', companyId)
          .lte('effective_from', DateTime.now().toIso8601String())
          .gte('effective_to', DateTime.now().toIso8601String())
          .order('version', ascending: false)
          .maybeSingle();

      if (response == null) return null;
      return LoanPolicy.fromJson(response);
    } catch (e) {
      rethrow;
    }
  }

  /// Get next due installment for a loan
  Future<LoanScheduleEntry?> getNextDueInstallment(String loanId) async {
    try {
      final schedule = await getLoanSchedule(loanId);
      if (schedule.isEmpty) return null;

      // Find first pending or partially paid installment
      for (final entry in schedule) {
        if (entry.status != 'PAID') {
          return entry;
        }
      }

      return null;
    } catch (e) {
      rethrow;
    }
  }

  /// Get all company loans (for admin)
  Future<List<dynamic>> getCompanyLoans() async {
    try {
      final response = await supabase
          .from('loan_applications')
          .select()
          .eq('company_id', companyId)
          .order('submitted_at', ascending: false);

      return response as List;
    } catch (e) {
      rethrow;
    }
  }

  /// Wrapper for approve with proper method name
  Future<({String status, String? error})> approveLoanByAdmin({
    required String loanId,
    required String approvalReason,
  }) async {
    try {
      // Get loan to get approved amount and months
      final loan = await getLoanApplication(loanId);
      if (loan == null) {
        return (status: 'ERROR', error: 'Loan not found');
      }

      final result = await approveLoan(
        loanId: loanId,
        approvedPrincipal: loan.principalAmount,
        approvedMonths: loan.requestedMonths,
        approvedInterestRate: 0, // Default to 0% interest
        approvalReason: approvalReason,
      );
      return (status: result.status, error: result.error);
    } catch (e) {
      return (status: 'ERROR', error: e.toString());
    }
  }

  /// Wrapper for reject with proper method name
  Future<({String status, String? error})> rejectLoanByAdmin({
    required String loanId,
    required String rejectionReason,
  }) async {
    return await rejectLoan(
      loanId: loanId,
      rejectionReason: rejectionReason,
    );
  }

  /// Wrapper for disburse with today's date
  Future<({String status, String? error})> disburseLoanNow({
    required String loanId,
  }) async {
    final result = await disburseLoan(
      loanId: loanId,
      disbursementDate: DateTime.now(),
    );
    return (status: result.status, error: result.error);
  }

  /// Alias for getLoanSchedule for screen compatibility
  Future<List<dynamic>> getLoanRepaymentSchedule(String loanId) async {
    try {
      final schedule = await getLoanSchedule(loanId);
      return schedule.map((s) => s.toJson()).toList();
    } catch (e) {
      rethrow;
    }
  }
}

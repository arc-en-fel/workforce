/// Service layer for Salary Advances (Phase 5)
library advances_service;

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/advance.dart';

class AdvancesService {
  AdvancesService({
    required this.supabase,
    required this.companyId,
  });

  final SupabaseClient supabase;
  final String companyId;

  /// Create an advance request (Employee)
  /// Validates against policy: tenure, salary fraction, limits
  Future<({String advanceId, String status, String? error})> createAdvanceRequest({
    required String employeeId,
    required num requestedAmount,
    required String reason,
    String? attachmentId,
  }) async {
    try {
      final sourceKey = const Uuid().v4();
      
      final result = await supabase.rpc(
        'create_advance_request',
        params: {
          'p_company_id': companyId,
          'p_employee_id': employeeId,
          'p_requested_amount': requestedAmount,
          'p_reason': reason,
          'p_attachment_id': attachmentId,
          'p_source_key': sourceKey,
        },
      );

      if (result == null || result.isEmpty) {
        return (advanceId: '', status: 'ERROR', error: 'Empty response');
      }

      final first = result.first as Map<String, dynamic>;
      return (
        advanceId: first['advance_id'] as String? ?? '',
        status: first['status'] as String? ?? 'ERROR',
        error: first['error_message'] as String?,
      );
    } on PostgrestException catch (e) {
      return (advanceId: '', status: 'ERROR', error: e.message);
    } catch (e) {
      return (advanceId: '', status: 'ERROR', error: e.toString());
    }
  }

  /// Request manager review for an advance
  Future<({String reviewId, String status, String? error})> requestManagerReview({
    required String advanceId,
    required String recommendation,
  }) async {
    try {
      final sourceKey = const Uuid().v4();
      
      final result = await supabase.rpc(
        'request_manager_review_advance',
        params: {
          'p_company_id': companyId,
          'p_advance_id': advanceId,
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

  /// Approve advance by admin
  Future<({String status, String? error})> approveAdvance({
    required String advanceId,
    required num approvedAmount,
    required int repaymentMonths,
    required String approvalReason,
  }) async {
    try {
      final result = await supabase.rpc(
        'approve_advance_by_admin',
        params: {
          'p_company_id': companyId,
          'p_advance_id': advanceId,
          'p_approved_amount': approvedAmount,
          'p_repayment_months': repaymentMonths,
          'p_approval_reason': approvalReason,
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

  /// Reject advance by admin
  Future<({String status, String? error})> rejectAdvance({
    required String advanceId,
    required String rejectionReason,
  }) async {
    try {
      final result = await supabase.rpc(
        'reject_advance_by_admin',
        params: {
          'p_company_id': companyId,
          'p_advance_id': advanceId,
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

  /// Disburse advance (creates repayment schedule)
  Future<({String status, DateTime? firstDueDate, num? monthlyAmount, String? error})> disburseAdvance({
    required String advanceId,
    required DateTime disbursementDate,
  }) async {
    try {
      final sourceKey = const Uuid().v4();
      
      final result = await supabase.rpc(
        'disburse_advance',
        params: {
          'p_company_id': companyId,
          'p_advance_id': advanceId,
          'p_disbursement_date': disbursementDate.toIso8601String().split('T')[0],
          'p_source_key': sourceKey,
        },
      );

      if (result == null || result.isEmpty) {
        return (status: 'ERROR', firstDueDate: null, monthlyAmount: null, error: 'Empty response');
      }

      final first = result.first as Map<String, dynamic>;
      return (
        status: first['status'] as String? ?? 'ERROR',
        firstDueDate: first['first_due_date'] != null ? DateTime.parse(first['first_due_date'] as String) : null,
        monthlyAmount: first['monthly_amount'] != null ? num.parse(first['monthly_amount'].toString()) : null,
        error: first['error_message'] as String?,
      );
    } on PostgrestException catch (e) {
      return (status: 'ERROR', firstDueDate: null, monthlyAmount: null, error: e.message);
    } catch (e) {
      return (status: 'ERROR', firstDueDate: null, monthlyAmount: null, error: e.toString());
    }
  }

  /// Fetch advance request by ID
  Future<AdvanceRequest?> getAdvanceRequest(String advanceId) async {
    try {
      final response = await supabase
          .from('advance_requests')
          .select()
          .eq('id', advanceId)
          .eq('company_id', companyId)
          .maybeSingle();

      if (response == null) return null;
      return AdvanceRequest.fromJson(response);
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch all advances for an employee
  Future<List<AdvanceRequest>> getEmployeeAdvances(String employeeId) async {
    try {
      final response = await supabase
          .from('advance_requests')
          .select()
          .eq('company_id', companyId)
          .eq('employee_id', employeeId)
          .order('submitted_at', ascending: false);

      return (response as List)
          .map((json) => AdvanceRequest.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch pending advances for admin approval
  Future<List<AdvanceRequest>> getPendingAdvances() async {
    try {
      final response = await supabase
          .from('advance_requests')
          .select()
          .eq('company_id', companyId)
          .inFilter('status', ['PENDING_ADMIN_APPROVAL', 'MANAGER_REVIEWED'])
          .order('submitted_at', ascending: true);

      return (response as List)
          .map((json) => AdvanceRequest.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch repayment history for an advance
  Future<List<AdvanceRepayment>> getAdvanceRepayments(String advanceId) async {
    try {
      final response = await supabase
          .from('advance_repayments')
          .select()
          .eq('company_id', companyId)
          .eq('advance_id', advanceId)
          .order('repayment_date', ascending: false);

      return (response as List)
          .map((json) => AdvanceRepayment.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      rethrow;
    }
  }

  /// Calculate outstanding balance for an advance
  Future<num> getAdvanceOutstandingBalance(String advanceId) async {
    try {
      final advance = await getAdvanceRequest(advanceId);
      if (advance == null || advance.approvedAmount == null) return 0;

      final repayments = await getAdvanceRepayments(advanceId);
      final totalRepaid = repayments.fold<num>(0, (sum, r) => sum + r.amount);

      return (advance.approvedAmount! - totalRepaid).abs().toDouble();
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch advance policy for company
  Future<AdvancePolicy?> getAdvancePolicy() async {
    try {
      final response = await supabase
          .from('advance_policies')
          .select()
          .eq('company_id', companyId)
          .lte('effective_from', DateTime.now().toIso8601String())
          .gte('effective_to', DateTime.now().toIso8601String())
          .order('version', ascending: false)
          .maybeSingle();

      if (response == null) return null;
      return AdvancePolicy.fromJson(response);
    } catch (e) {
      rethrow;
    }
  }

  /// Get all company advances (for admin)
  Future<List<dynamic>> getCompanyAdvances() async {
    try {
      final response = await supabase
          .from('advance_requests')
          .select()
          .eq('company_id', companyId)
          .order('submitted_at', ascending: false);

      return response as List;
    } catch (e) {
      rethrow;
    }
  }

  /// Wrapper for approve with proper method name
  Future<({String status, String? error})> approveAdvanceByAdmin({
    required String advanceId,
    required String approvalReason,
  }) async {
    try {
      // Get advance to get approved amount and repayment months
      final advance = await getAdvanceRequest(advanceId);
      if (advance == null) {
        return (status: 'ERROR', error: 'Advance not found');
      }

      final result = await approveAdvance(
        advanceId: advanceId,
        approvedAmount: advance.requestedAmount,
        repaymentMonths: 3, // Default to 3 months
        approvalReason: approvalReason,
      );
      return (status: result.status, error: result.error);
    } catch (e) {
      return (status: 'ERROR', error: e.toString());
    }
  }

  /// Wrapper for reject with proper method name
  Future<({String status, String? error})> rejectAdvanceByAdmin({
    required String advanceId,
    required String rejectionReason,
  }) async {
    return await rejectAdvance(
      advanceId: advanceId,
      rejectionReason: rejectionReason,
    );
  }

  /// Wrapper for disburse with today's date
  Future<({String status, String? error})> disburseAdvanceNow({
    required String advanceId,
  }) async {
    final result = await disburseAdvance(
      advanceId: advanceId,
      disbursementDate: DateTime.now(),
    );
    return (status: result.status, error: result.error);
  }
}

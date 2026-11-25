import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/expense_model.dart';

class ExpenseService {
  final SupabaseClient? _supabaseOverride;

  ExpenseService(this._supabaseOverride);

  SupabaseClient get _supabase =>
      _supabaseOverride ?? Supabase.instance.client;

  /// Create a new expense claim for the authenticated user
  Future<ExpenseClaim> createExpenseClaim({
    required String companyId,
    required String employeeId,
  }) async {
    final response = await _supabase.rpc(
      'create_expense_claim_v1',
      params: {
        'p_company_id': companyId,
        'p_employee_id': employeeId,
      },
    );

    final claimId = response['claim_id'];
    if (claimId == null || response['error'] != null) {
      throw Exception('Failed to create expense claim: ${response['error']}');
    }

    // Fetch the created claim
    return getExpenseClaim(companyId: companyId, claimId: claimId);
  }

  /// Get a specific expense claim
  Future<ExpenseClaim> getExpenseClaim({
    required String companyId,
    required String claimId,
  }) async {
    final response = await _supabase
        .from('expense_claims')
        .select('*, expense_claim_items(*)')
        .eq('company_id', companyId)
        .eq('id', claimId)
        .single();

    return ExpenseClaim.fromJson(response);
  }

  /// Get all expense claims for the authenticated employee
  Future<List<ExpenseClaim>> getEmployeeExpenseClaims({
    required String companyId,
    required String employeeId,
  }) async {
    final response = await _supabase
        .from('expense_claims')
        .select('*, expense_claim_items(*)')
        .eq('company_id', companyId)
        .eq('employee_id', employeeId)
        .order('created_at', ascending: false);

    return (response as List).map((e) => ExpenseClaim.fromJson(e)).toList();
  }

  /// Get all pending expense claims for review (Manager/Admin)
  Future<List<ExpenseClaim>> getPendingExpenseClaims({
    required String companyId,
  }) async {
    final response = await _supabase
        .from('expense_claims')
        .select('*, expense_claim_items(*)')
        .eq('company_id', companyId)
        .inFilter('status', ['SUBMITTED', 'PENDING_REVIEW'])
        .order('submitted_at', ascending: true);

    return (response as List).map((e) => ExpenseClaim.fromJson(e)).toList();
  }

  /// Add an item to an expense claim
  Future<ExpenseClaimItem> addExpenseItem({
    required String claimId,
    required String categoryId,
    required String description,
    required DateTime expenseDate,
    required double amount,
  }) async {
    final response = await _supabase.from('expense_claim_items').insert({
      'claim_id': claimId,
      'category_id': categoryId,
      'description': description,
      'expense_date': expenseDate.toIso8601String(),
      'amount': amount,
    }).select().single();

    return ExpenseClaimItem.fromJson(response);
  }

  /// Remove an item from an expense claim
  Future<void> removeExpenseItem({
    required String itemId,
  }) async {
    await _supabase.from('expense_claim_items').delete().eq('id', itemId);
  }

  /// Submit an expense claim for review
  Future<ExpenseClaim> submitExpenseClaim({
    required String companyId,
    required String claimId,
  }) async {
    final response = await _supabase.rpc(
      'submit_expense_claim_v1',
      params: {
        'p_company_id': companyId,
        'p_claim_id': claimId,
      },
    );

    if (response['error'] != null) {
      throw Exception('Failed to submit claim: ${response['error']}');
    }

    return getExpenseClaim(companyId: companyId, claimId: claimId);
  }

  /// Approve an expense claim
  Future<ExpenseClaim> approveExpenseClaim({
    required String companyId,
    required String claimId,
    String? notes,
  }) async {
    final response = await _supabase.rpc(
      'approve_expense_claim_v1',
      params: {
        'p_company_id': companyId,
        'p_claim_id': claimId,
        'p_notes': notes,
      },
    );

    if (response['error'] != null) {
      throw Exception('Failed to approve claim: ${response['error']}');
    }

    return getExpenseClaim(companyId: companyId, claimId: claimId);
  }

  /// Reject an expense claim
  Future<ExpenseClaim> rejectExpenseClaim({
    required String companyId,
    required String claimId,
    required String reason,
  }) async {
    final response = await _supabase.rpc(
      'reject_expense_claim_v1',
      params: {
        'p_company_id': companyId,
        'p_claim_id': claimId,
        'p_reason': reason,
      },
    );

    if (response['error'] != null) {
      throw Exception('Failed to reject claim: ${response['error']}');
    }

    return getExpenseClaim(companyId: companyId, claimId: claimId);
  }

  /// Get expense categories
  Future<List<ExpenseCategory>> getExpenseCategories({
    required String companyId,
  }) async {
    final response = await _supabase
        .from('expense_categories')
        .select()
        .eq('company_id', companyId)
        .eq('is_active', true)
        .order('name', ascending: true);

    return (response as List).map((e) => ExpenseCategory.fromJson(e)).toList();
  }

  /// Create an expense category (Admin only)
  Future<ExpenseCategory> createCategory({
    required String companyId,
    required String code,
    required String name,
    String? description,
  }) async {
    final response = await _supabase.from('expense_categories').insert({
      'company_id': companyId,
      'code': code,
      'name': name,
      'description': description,
    }).select().single();

    return ExpenseCategory.fromJson(response);
  }
}

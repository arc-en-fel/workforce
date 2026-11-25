import 'package:json_annotation/json_annotation.dart';

class ExpenseCategory {
  final String id;
  final String companyId;
  final String code;
  final String name;
  final String? description;
  final bool isActive;
  final DateTime createdAt;

  ExpenseCategory({
    required this.id,
    required this.companyId,
    required this.code,
    required this.name,
    this.description,
    required this.isActive,
    required this.createdAt,
  });

  factory ExpenseCategory.fromJson(Map<String, dynamic> json) {
    return ExpenseCategory(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] is String
          ? DateTime.parse(json['created_at'] as String)
          : json['created_at'] as DateTime,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'company_id': companyId,
        'code': code,
        'name': name,
        'description': description,
        'is_active': isActive,
        'created_at': createdAt.toIso8601String(),
      };
}

class ExpenseClaimItem {
  final String id;
  final String claimId;
  final String categoryId;
  final String description;
  final DateTime expenseDate;
  final double amount;
  final String? receiptUrl;
  final DateTime createdAt;

  ExpenseClaimItem({
    required this.id,
    required this.claimId,
    required this.categoryId,
    required this.description,
    required this.expenseDate,
    required this.amount,
    this.receiptUrl,
    required this.createdAt,
  });

  factory ExpenseClaimItem.fromJson(Map<String, dynamic> json) {
    return ExpenseClaimItem(
      id: json['id'] as String,
      claimId: json['claim_id'] as String,
      categoryId: json['category_id'] as String,
      description: json['description'] as String,
      expenseDate: json['expense_date'] is String
          ? DateTime.parse(json['expense_date'] as String)
          : json['expense_date'] as DateTime,
      amount: _parseDouble(json['amount']),
      receiptUrl: json['receipt_url'] as String?,
      createdAt: json['created_at'] is String
          ? DateTime.parse(json['created_at'] as String)
          : json['created_at'] as DateTime,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'claim_id': claimId,
        'category_id': categoryId,
        'description': description,
        'expense_date': expenseDate.toIso8601String(),
        'amount': amount,
        'receipt_url': receiptUrl,
        'created_at': createdAt.toIso8601String(),
      };
}

class ExpenseClaim {
  final String id;
  final String employeeId;
  final String status;
  final DateTime? submissionDate;
  final double totalAmount;
  final String? reimbursementMethod;
  final String? submittedBy;
  final DateTime? submittedAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? reviewNotes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<ExpenseClaimItem>? items;

  ExpenseClaim({
    required this.id,
    required this.employeeId,
    required this.status,
    this.submissionDate,
    required this.totalAmount,
    this.reimbursementMethod,
    this.submittedBy,
    this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNotes,
    required this.createdAt,
    required this.updatedAt,
    this.items,
  });

  factory ExpenseClaim.fromJson(Map<String, dynamic> json) {
    return ExpenseClaim(
      id: json['id'] as String,
      employeeId: json['employee_id'] as String,
      status: json['status'] as String,
      submissionDate: json['submission_date'] == null
          ? null
          : json['submission_date'] is String
              ? DateTime.parse(json['submission_date'] as String)
              : json['submission_date'] as DateTime,
      totalAmount: _parseDouble(json['total_amount']),
      reimbursementMethod: json['reimbursement_method'] as String?,
      submittedBy: json['submitted_by'] as String?,
      submittedAt: json['submitted_at'] == null
          ? null
          : json['submitted_at'] is String
              ? DateTime.parse(json['submitted_at'] as String)
              : json['submitted_at'] as DateTime,
      reviewedBy: json['reviewed_by'] as String?,
      reviewedAt: json['reviewed_at'] == null
          ? null
          : json['reviewed_at'] is String
              ? DateTime.parse(json['reviewed_at'] as String)
              : json['reviewed_at'] as DateTime,
      reviewNotes: json['review_notes'] as String?,
      createdAt: json['created_at'] is String
          ? DateTime.parse(json['created_at'] as String)
          : json['created_at'] as DateTime,
      updatedAt: json['updated_at'] is String
          ? DateTime.parse(json['updated_at'] as String)
          : json['updated_at'] as DateTime,
      items: (json['expense_claim_items'] as List<dynamic>?)
          ?.map((e) => ExpenseClaimItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'employee_id': employeeId,
        'status': status,
        'submission_date': submissionDate?.toIso8601String(),
        'total_amount': totalAmount,
        'reimbursement_method': reimbursementMethod,
        'submitted_by': submittedBy,
        'submitted_at': submittedAt?.toIso8601String(),
        'reviewed_by': reviewedBy,
        'reviewed_at': reviewedAt?.toIso8601String(),
        'review_notes': reviewNotes,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'expense_claim_items': items?.map((e) => e.toJson()).toList(),
      };

  bool get isDraft => status == 'DRAFT';
  bool get isSubmitted => status == 'SUBMITTED';
  bool get isPending => status == 'PENDING_REVIEW';
  bool get isApproved => status == 'APPROVED';
  bool get isRejected => status == 'REJECTED';
  bool get isReimbursed => status == 'REIMBURSED';
}

double _parseDouble(dynamic value) {
  if (value == null) return 0.0;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) {
    return double.tryParse(value) ?? 0.0;
  }
  return 0.0;
}

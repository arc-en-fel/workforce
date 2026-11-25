import 'package:json_annotation/json_annotation.dart';

part 'expense_model.g.dart';

@JsonSerializable()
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

  factory ExpenseCategory.fromJson(Map<String, dynamic> json) =>
      _$ExpenseCategoryFromJson(json);

  Map<String, dynamic> toJson() => _$ExpenseCategoryToJson(this);
}

@JsonSerializable()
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

  factory ExpenseClaimItem.fromJson(Map<String, dynamic> json) =>
      _$ExpenseClaimItemFromJson(json);

  Map<String, dynamic> toJson() => _$ExpenseClaimItemToJson(this);
}

@JsonSerializable()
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

  factory ExpenseClaim.fromJson(Map<String, dynamic> json) =>
      _$ExpenseClaimFromJson(json);

  Map<String, dynamic> toJson() => _$ExpenseClaimToJson(this);

  bool get isDraft => status == 'DRAFT';
  bool get isSubmitted => status == 'SUBMITTED';
  bool get isPending => status == 'PENDING_REVIEW';
  bool get isApproved => status == 'APPROVED';
  bool get isRejected => status == 'REJECTED';
  bool get isReimbursed => status == 'REIMBURSED';
}

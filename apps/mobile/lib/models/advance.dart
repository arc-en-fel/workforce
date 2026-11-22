/// Salary Advance Models for Phase 5
library advance;

/// Status enum for advance requests
enum AdvanceStatus {
  submitted,
  pendingManagerReview,
  managerReviewed,
  pendingAdminApproval,
  approved,
  rejected,
  disbursed,
  cancelled;

  String displayName() {
    return toString().split('.').last;
  }

  static AdvanceStatus fromString(String value) {
    return AdvanceStatus.values.firstWhere(
      (e) => e.toString().split('.').last == value,
      orElse: () => AdvanceStatus.submitted,
    );
  }
}

/// Advance policy configuration
class AdvancePolicy {
  final String id;
  final String companyId;
  final int version;
  final DateTime effectiveFrom;
  final DateTime effectiveTo;
  
  // Eligibility and limits
  final int minServiceDays;
  final num maxOutstandingBalance;
  final num maxSingleAdvance;
  final num maxMonthlySalaryFraction;
  
  // Repayment
  final int defaultRepaymentMonths;
  final int maxRepaymentMonths;
  
  // Approval
  final bool requireManagerApproval;
  final bool requireSupportingDocument;
  
  final DateTime createdAt;

  AdvancePolicy({
    required this.id,
    required this.companyId,
    required this.version,
    required this.effectiveFrom,
    required this.effectiveTo,
    required this.minServiceDays,
    required this.maxOutstandingBalance,
    required this.maxSingleAdvance,
    required this.maxMonthlySalaryFraction,
    required this.defaultRepaymentMonths,
    required this.maxRepaymentMonths,
    required this.requireManagerApproval,
    required this.requireSupportingDocument,
    required this.createdAt,
  });

  factory AdvancePolicy.fromJson(Map<String, dynamic> json) {
    return AdvancePolicy(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      version: json['version'] as int,
      effectiveFrom: DateTime.parse(json['effective_from'] as String),
      effectiveTo: DateTime.parse(json['effective_to'] as String),
      minServiceDays: json['min_service_days'] as int,
      maxOutstandingBalance: num.parse(json['max_outstanding_balance'].toString()),
      maxSingleAdvance: num.parse(json['max_single_advance'].toString()),
      maxMonthlySalaryFraction: num.parse(json['max_monthly_salary_fraction'].toString()),
      defaultRepaymentMonths: json['default_repayment_months'] as int,
      maxRepaymentMonths: json['max_repayment_months'] as int,
      requireManagerApproval: json['require_manager_approval'] as bool,
      requireSupportingDocument: json['require_supporting_document'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'company_id': companyId,
      'version': version,
      'effective_from': effectiveFrom.toIso8601String(),
      'effective_to': effectiveTo.toIso8601String(),
      'min_service_days': minServiceDays,
      'max_outstanding_balance': maxOutstandingBalance,
      'max_single_advance': maxSingleAdvance,
      'max_monthly_salary_fraction': maxMonthlySalaryFraction,
      'default_repayment_months': defaultRepaymentMonths,
      'max_repayment_months': maxRepaymentMonths,
      'require_manager_approval': requireManagerApproval,
      'require_supporting_document': requireSupportingDocument,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

/// Salary advance request
class AdvanceRequest {
  final String id;
  final String companyId;
  final String employeeId;
  
  final num requestedAmount;
  final String reason;
  final String? attachmentId;
  
  final AdvanceStatus status;
  
  // Manager approval
  final DateTime? managerReviewedAt;
  final String? managerReviewedBy;
  final String? managerRecommendation;
  
  // Admin approval
  final DateTime? adminApprovedAt;
  final String? adminApprovedBy;
  final num? approvedAmount;
  final String? adminApprovalReason;
  
  // Disbursement
  final DateTime? disbursedAt;
  final String? disbursedBy;
  final num? disbursementAmount;
  final int? repaymentMonths;
  final DateTime? firstInstallmentDueDate;
  
  // Rejection
  final DateTime? rejectedAt;
  final String? rejectedBy;
  final String? rejectionReason;
  
  // Cancellation
  final DateTime? cancelledAt;
  final String? cancelledBy;
  final String? cancellationReason;
  
  final DateTime submittedAt;

  AdvanceRequest({
    required this.id,
    required this.companyId,
    required this.employeeId,
    required this.requestedAmount,
    required this.reason,
    this.attachmentId,
    required this.status,
    this.managerReviewedAt,
    this.managerReviewedBy,
    this.managerRecommendation,
    this.adminApprovedAt,
    this.adminApprovedBy,
    this.approvedAmount,
    this.adminApprovalReason,
    this.disbursedAt,
    this.disbursedBy,
    this.disbursementAmount,
    this.repaymentMonths,
    this.firstInstallmentDueDate,
    this.rejectedAt,
    this.rejectedBy,
    this.rejectionReason,
    this.cancelledAt,
    this.cancelledBy,
    this.cancellationReason,
    required this.submittedAt,
  });

  factory AdvanceRequest.fromJson(Map<String, dynamic> json) {
    return AdvanceRequest(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      employeeId: json['employee_id'] as String,
      requestedAmount: num.parse(json['requested_amount'].toString()),
      reason: json['reason'] as String,
      attachmentId: json['attachment_id'] as String?,
      status: AdvanceStatus.fromString(json['status'] as String),
      managerReviewedAt: json['manager_reviewed_at'] != null ? DateTime.parse(json['manager_reviewed_at'] as String) : null,
      managerReviewedBy: json['manager_reviewed_by'] as String?,
      managerRecommendation: json['manager_recommendation'] as String?,
      adminApprovedAt: json['admin_approved_at'] != null ? DateTime.parse(json['admin_approved_at'] as String) : null,
      adminApprovedBy: json['admin_approved_by'] as String?,
      approvedAmount: json['approved_amount'] != null ? num.parse(json['approved_amount'].toString()) : null,
      adminApprovalReason: json['admin_approval_reason'] as String?,
      disbursedAt: json['disbursed_at'] != null ? DateTime.parse(json['disbursed_at'] as String) : null,
      disbursedBy: json['disbursed_by'] as String?,
      disbursementAmount: json['disbursement_amount'] != null ? num.parse(json['disbursement_amount'].toString()) : null,
      repaymentMonths: json['repayment_months'] as int?,
      firstInstallmentDueDate: json['first_installment_due_date'] != null ? DateTime.parse(json['first_installment_due_date'] as String) : null,
      rejectedAt: json['rejected_at'] != null ? DateTime.parse(json['rejected_at'] as String) : null,
      rejectedBy: json['rejected_by'] as String?,
      rejectionReason: json['rejection_reason'] as String?,
      cancelledAt: json['cancelled_at'] != null ? DateTime.parse(json['cancelled_at'] as String) : null,
      cancelledBy: json['cancelled_by'] as String?,
      cancellationReason: json['cancellation_reason'] as String?,
      submittedAt: DateTime.parse(json['submitted_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'company_id': companyId,
      'employee_id': employeeId,
      'requested_amount': requestedAmount,
      'reason': reason,
      'attachment_id': attachmentId,
      'status': status.toString().split('.').last.toUpperCase(),
      'manager_reviewed_at': managerReviewedAt?.toIso8601String(),
      'manager_reviewed_by': managerReviewedBy,
      'manager_recommendation': managerRecommendation,
      'admin_approved_at': adminApprovedAt?.toIso8601String(),
      'admin_approved_by': adminApprovedBy,
      'approved_amount': approvedAmount,
      'admin_approval_reason': adminApprovalReason,
      'disbursed_at': disbursedAt?.toIso8601String(),
      'disbursed_by': disbursedBy,
      'disbursement_amount': disbursementAmount,
      'repayment_months': repaymentMonths,
      'first_installment_due_date': firstInstallmentDueDate?.toIso8601String(),
      'rejected_at': rejectedAt?.toIso8601String(),
      'rejected_by': rejectedBy,
      'rejection_reason': rejectionReason,
      'cancelled_at': cancelledAt?.toIso8601String(),
      'cancelled_by': cancelledBy,
      'cancellation_reason': cancellationReason,
      'submitted_at': submittedAt.toIso8601String(),
    };
  }

  bool get isDisbursed => status == AdvanceStatus.disbursed;
  bool get isApproved => status == AdvanceStatus.approved;
  bool get isPending => status == AdvanceStatus.submitted || 
                         status == AdvanceStatus.pendingManagerReview ||
                         status == AdvanceStatus.pendingAdminApproval;
  bool get isRejected => status == AdvanceStatus.rejected;
}

/// Advance repayment ledger entry
class AdvanceRepayment {
  final String id;
  final String companyId;
  final String employeeId;
  final String advanceId;
  
  final String kind; // 'installment' or 'reversal'
  final num amount;
  final DateTime repaymentDate;
  
  final String? payrollAdjustmentId;
  final String? payrollPeriodId;
  
  final String reason;
  final DateTime createdAt;

  AdvanceRepayment({
    required this.id,
    required this.companyId,
    required this.employeeId,
    required this.advanceId,
    required this.kind,
    required this.amount,
    required this.repaymentDate,
    this.payrollAdjustmentId,
    this.payrollPeriodId,
    required this.reason,
    required this.createdAt,
  });

  factory AdvanceRepayment.fromJson(Map<String, dynamic> json) {
    return AdvanceRepayment(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      employeeId: json['employee_id'] as String,
      advanceId: json['advance_id'] as String,
      kind: json['kind'] as String,
      amount: num.parse(json['amount'].toString()),
      repaymentDate: DateTime.parse(json['repayment_date'] as String),
      payrollAdjustmentId: json['payroll_adjustment_id'] as String?,
      payrollPeriodId: json['payroll_period_id'] as String?,
      reason: json['reason'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'company_id': companyId,
      'employee_id': employeeId,
      'advance_id': advanceId,
      'kind': kind,
      'amount': amount,
      'repayment_date': repaymentDate.toIso8601String(),
      'payroll_adjustment_id': payrollAdjustmentId,
      'payroll_period_id': payrollPeriodId,
      'reason': reason,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

/// Outstanding balance info
class AdvanceBalance {
  final String advanceId;
  final num approvedAmount;
  final num totalRepaid;
  final num outstanding;
  final DateTime? firstDueDate;
  final DateTime? nextDueDate;

  AdvanceBalance({
    required this.advanceId,
    required this.approvedAmount,
    required this.totalRepaid,
    required this.outstanding,
    this.firstDueDate,
    this.nextDueDate,
  });

  bool get isPaid => outstanding <= 0;
  bool get hasOutstanding => outstanding > 0;
}

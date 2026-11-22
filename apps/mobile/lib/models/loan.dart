/// Employee Loan Models for Phase 5
library loan;

/// Status enum for loan applications
enum LoanStatus {
  submitted,
  pendingManagerReview,
  managerReviewed,
  pendingAdminApproval,
  approved,
  rejected,
  disbursed,
  active,
  closed,
  cancelled;

  String displayName() {
    return toString().split('.').last;
  }

  static LoanStatus fromString(String value) {
    return LoanStatus.values.firstWhere(
      (e) => e.toString().split('.').last == value,
      orElse: () => LoanStatus.submitted,
    );
  }
}

/// Loan policy configuration
class LoanPolicy {
  final String id;
  final String companyId;
  final int version;
  final DateTime effectiveFrom;
  final DateTime effectiveTo;
  
  // Eligibility
  final int minServiceDays;
  final num maxOutstandingBalance;
  final num maxSingleLoanAmount;
  final int maxSingleLoanMonths;
  
  // Interest
  final num defaultInterestRate;
  final bool allowEmployeeInterestRateRequest;
  
  // Approval
  final bool requireManagerApproval;
  final bool requireSupportingDocument;
  final int adminApprovalThresholdMonths;
  
  final DateTime createdAt;

  LoanPolicy({
    required this.id,
    required this.companyId,
    required this.version,
    required this.effectiveFrom,
    required this.effectiveTo,
    required this.minServiceDays,
    required this.maxOutstandingBalance,
    required this.maxSingleLoanAmount,
    required this.maxSingleLoanMonths,
    required this.defaultInterestRate,
    required this.allowEmployeeInterestRateRequest,
    required this.requireManagerApproval,
    required this.requireSupportingDocument,
    required this.adminApprovalThresholdMonths,
    required this.createdAt,
  });

  factory LoanPolicy.fromJson(Map<String, dynamic> json) {
    return LoanPolicy(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      version: json['version'] as int,
      effectiveFrom: DateTime.parse(json['effective_from'] as String),
      effectiveTo: DateTime.parse(json['effective_to'] as String),
      minServiceDays: json['min_service_days'] as int,
      maxOutstandingBalance: num.parse(json['max_outstanding_balance'].toString()),
      maxSingleLoanAmount: num.parse(json['max_single_loan_amount'].toString()),
      maxSingleLoanMonths: json['max_single_loan_months'] as int,
      defaultInterestRate: num.parse(json['default_interest_rate'].toString()),
      allowEmployeeInterestRateRequest: json['allow_employee_interest_rate_request'] as bool,
      requireManagerApproval: json['require_manager_approval'] as bool,
      requireSupportingDocument: json['require_supporting_document'] as bool,
      adminApprovalThresholdMonths: json['admin_approval_threshold_months'] as int,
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
      'max_single_loan_amount': maxSingleLoanAmount,
      'max_single_loan_months': maxSingleLoanMonths,
      'default_interest_rate': defaultInterestRate,
      'allow_employee_interest_rate_request': allowEmployeeInterestRateRequest,
      'require_manager_approval': requireManagerApproval,
      'require_supporting_document': requireSupportingDocument,
      'admin_approval_threshold_months': adminApprovalThresholdMonths,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

/// Employee loan application
class LoanApplication {
  final String id;
  final String companyId;
  final String employeeId;
  
  final num principalAmount;
  final int requestedMonths;
  final num? requestedInterestRate;
  final String reason;
  final String? attachmentId;
  
  final LoanStatus status;
  
  // Manager approval
  final DateTime? managerReviewedAt;
  final String? managerReviewedBy;
  final String? managerRecommendation;
  
  // Admin approval
  final DateTime? adminApprovedAt;
  final String? adminApprovedBy;
  final num? approvedPrincipalAmount;
  final int? approvedMonths;
  final num? approvedInterestRate;
  final String? approvalReason;
  
  // Disbursement & Schedule
  final DateTime? disbursedAt;
  final String? disbursedBy;
  final num? disbursementAmount;
  final DateTime? firstInstallmentDueDate;
  final num? monthlyInstallmentAmount;
  final num? totalInterestAmount;
  final num? totalAmountDue;
  
  // Closure
  final DateTime? closedAt;
  final String? closedBy;
  final String? closureReason;
  
  // Rejection
  final DateTime? rejectedAt;
  final String? rejectedBy;
  final String? rejectionReason;
  
  // Cancellation
  final DateTime? cancelledAt;
  final String? cancelledBy;
  final String? cancellationReason;
  
  final DateTime submittedAt;

  LoanApplication({
    required this.id,
    required this.companyId,
    required this.employeeId,
    required this.principalAmount,
    required this.requestedMonths,
    this.requestedInterestRate,
    required this.reason,
    this.attachmentId,
    required this.status,
    this.managerReviewedAt,
    this.managerReviewedBy,
    this.managerRecommendation,
    this.adminApprovedAt,
    this.adminApprovedBy,
    this.approvedPrincipalAmount,
    this.approvedMonths,
    this.approvedInterestRate,
    this.approvalReason,
    this.disbursedAt,
    this.disbursedBy,
    this.disbursementAmount,
    this.firstInstallmentDueDate,
    this.monthlyInstallmentAmount,
    this.totalInterestAmount,
    this.totalAmountDue,
    this.closedAt,
    this.closedBy,
    this.closureReason,
    this.rejectedAt,
    this.rejectedBy,
    this.rejectionReason,
    this.cancelledAt,
    this.cancelledBy,
    this.cancellationReason,
    required this.submittedAt,
  });

  factory LoanApplication.fromJson(Map<String, dynamic> json) {
    return LoanApplication(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      employeeId: json['employee_id'] as String,
      principalAmount: num.parse(json['principal_amount'].toString()),
      requestedMonths: json['requested_months'] as int,
      requestedInterestRate: json['requested_interest_rate'] != null ? num.parse(json['requested_interest_rate'].toString()) : null,
      reason: json['reason'] as String,
      attachmentId: json['attachment_id'] as String?,
      status: LoanStatus.fromString(json['status'] as String),
      managerReviewedAt: json['manager_reviewed_at'] != null ? DateTime.parse(json['manager_reviewed_at'] as String) : null,
      managerReviewedBy: json['manager_reviewed_by'] as String?,
      managerRecommendation: json['manager_recommendation'] as String?,
      adminApprovedAt: json['admin_approved_at'] != null ? DateTime.parse(json['admin_approved_at'] as String) : null,
      adminApprovedBy: json['admin_approved_by'] as String?,
      approvedPrincipalAmount: json['approved_principal_amount'] != null ? num.parse(json['approved_principal_amount'].toString()) : null,
      approvedMonths: json['approved_months'] as int?,
      approvedInterestRate: json['approved_interest_rate'] != null ? num.parse(json['approved_interest_rate'].toString()) : null,
      approvalReason: json['approval_reason'] as String?,
      disbursedAt: json['disbursed_at'] != null ? DateTime.parse(json['disbursed_at'] as String) : null,
      disbursedBy: json['disbursed_by'] as String?,
      disbursementAmount: json['disbursement_amount'] != null ? num.parse(json['disbursement_amount'].toString()) : null,
      firstInstallmentDueDate: json['first_installment_due_date'] != null ? DateTime.parse(json['first_installment_due_date'] as String) : null,
      monthlyInstallmentAmount: json['monthly_installment_amount'] != null ? num.parse(json['monthly_installment_amount'].toString()) : null,
      totalInterestAmount: json['total_interest_amount'] != null ? num.parse(json['total_interest_amount'].toString()) : null,
      totalAmountDue: json['total_amount_due'] != null ? num.parse(json['total_amount_due'].toString()) : null,
      closedAt: json['closed_at'] != null ? DateTime.parse(json['closed_at'] as String) : null,
      closedBy: json['closed_by'] as String?,
      closureReason: json['closure_reason'] as String?,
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
      'principal_amount': principalAmount,
      'requested_months': requestedMonths,
      'requested_interest_rate': requestedInterestRate,
      'reason': reason,
      'attachment_id': attachmentId,
      'status': status.toString().split('.').last.toUpperCase(),
      'manager_reviewed_at': managerReviewedAt?.toIso8601String(),
      'manager_reviewed_by': managerReviewedBy,
      'manager_recommendation': managerRecommendation,
      'admin_approved_at': adminApprovedAt?.toIso8601String(),
      'admin_approved_by': adminApprovedBy,
      'approved_principal_amount': approvedPrincipalAmount,
      'approved_months': approvedMonths,
      'approved_interest_rate': approvedInterestRate,
      'approval_reason': approvalReason,
      'disbursed_at': disbursedAt?.toIso8601String(),
      'disbursed_by': disbursedBy,
      'disbursement_amount': disbursementAmount,
      'first_installment_due_date': firstInstallmentDueDate?.toIso8601String(),
      'monthly_installment_amount': monthlyInstallmentAmount,
      'total_interest_amount': totalInterestAmount,
      'total_amount_due': totalAmountDue,
      'closed_at': closedAt?.toIso8601String(),
      'closed_by': closedBy,
      'closure_reason': closureReason,
      'rejected_at': rejectedAt?.toIso8601String(),
      'rejected_by': rejectedBy,
      'rejection_reason': rejectionReason,
      'cancelled_at': cancelledAt?.toIso8601String(),
      'cancelled_by': cancelledBy,
      'cancellation_reason': cancellationReason,
      'submitted_at': submittedAt.toIso8601String(),
    };
  }

  bool get isDisbursed => status == LoanStatus.disbursed;
  bool get isActive => status == LoanStatus.active;
  bool get isApproved => status == LoanStatus.approved;
  bool get isPending => status == LoanStatus.submitted || 
                         status == LoanStatus.pendingManagerReview ||
                         status == LoanStatus.pendingAdminApproval;
  bool get isRejected => status == LoanStatus.rejected;
  bool get isClosed => status == LoanStatus.closed;
}

/// Loan repayment schedule entry
class LoanScheduleEntry {
  final String id;
  final String companyId;
  final String loanId;
  
  final int installmentNumber;
  final DateTime dueDate;
  final num principalAmount;
  final num interestAmount;
  final num totalDue;
  
  final num paidAmount;
  final String status; // 'PENDING', 'PARTIALLY_PAID', 'PAID'
  
  final DateTime createdAt;

  LoanScheduleEntry({
    required this.id,
    required this.companyId,
    required this.loanId,
    required this.installmentNumber,
    required this.dueDate,
    required this.principalAmount,
    required this.interestAmount,
    required this.totalDue,
    required this.paidAmount,
    required this.status,
    required this.createdAt,
  });

  factory LoanScheduleEntry.fromJson(Map<String, dynamic> json) {
    return LoanScheduleEntry(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      loanId: json['loan_id'] as String,
      installmentNumber: json['installment_number'] as int,
      dueDate: DateTime.parse(json['due_date'] as String),
      principalAmount: num.parse(json['principal_amount'].toString()),
      interestAmount: num.parse(json['interest_amount'].toString()),
      totalDue: num.parse(json['total_due'].toString()),
      paidAmount: num.parse(json['paid_amount'].toString()),
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'company_id': companyId,
      'loan_id': loanId,
      'installment_number': installmentNumber,
      'due_date': dueDate.toIso8601String(),
      'principal_amount': principalAmount,
      'interest_amount': interestAmount,
      'total_due': totalDue,
      'paid_amount': paidAmount,
      'status': status,
      'created_at': createdAt.toIso8601String(),
    };
  }

  bool get isPaid => paidAmount >= totalDue;
  bool get isOverdue => !isPaid && DateTime.now().isAfter(dueDate);
  num get remainingAmount => (totalDue - paidAmount).abs();
}

/// Loan repayment ledger entry
class LoanRepayment {
  final String id;
  final String companyId;
  final String employeeId;
  final String loanId;
  final String? scheduleInstallmentId;
  
  final String kind; // 'installment' or 'reversal'
  final num amount;
  final DateTime repaymentDate;
  
  final String? payrollAdjustmentId;
  final String? payrollPeriodId;
  
  final String reason;
  final DateTime createdAt;

  LoanRepayment({
    required this.id,
    required this.companyId,
    required this.employeeId,
    required this.loanId,
    this.scheduleInstallmentId,
    required this.kind,
    required this.amount,
    required this.repaymentDate,
    this.payrollAdjustmentId,
    this.payrollPeriodId,
    required this.reason,
    required this.createdAt,
  });

  factory LoanRepayment.fromJson(Map<String, dynamic> json) {
    return LoanRepayment(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      employeeId: json['employee_id'] as String,
      loanId: json['loan_id'] as String,
      scheduleInstallmentId: json['schedule_installment_id'] as String?,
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
      'loan_id': loanId,
      'schedule_installment_id': scheduleInstallmentId,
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

/// Outstanding loan balance info
class LoanBalance {
  final String loanId;
  final num totalAmountDue;
  final num totalRepaid;
  final num outstanding;
  final DateTime? firstDueDate;
  final DateTime? nextDueDate;
  final int? nextInstallmentNumber;

  LoanBalance({
    required this.loanId,
    required this.totalAmountDue,
    required this.totalRepaid,
    required this.outstanding,
    this.firstDueDate,
    this.nextDueDate,
    this.nextInstallmentNumber,
  });

  bool get isPaid => outstanding <= 0;
  bool get hasOutstanding => outstanding > 0;
}

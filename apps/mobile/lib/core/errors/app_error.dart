import 'dart:async';
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

class WorkflowFailure implements Exception {
  const WorkflowFailure(this.message);
  final String message;
}

String errorMessage(Object error) {
  if (error is WorkflowFailure) return error.message;
  if (error is SocketException || error is TimeoutException) {
    return 'We could not reach the server. Check your connection and try again.';
  }
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'The email or password is incorrect.',
      'email_not_confirmed' =>
        'Verify your email using the link in your inbox first.',
      'over_request_rate_limit' || 'over_email_send_rate_limit' =>
        'Too many attempts. Please wait a moment before trying again.',
      'weak_password' =>
        'Choose a stronger password with at least 12 characters.',
      'same_password' => 'Choose a different password from your current one.',
      'reauthentication_not_valid' =>
        'The verification code is invalid or expired. Request another code and try again.',
      _ =>
        'We could not complete authentication. Check your details and try again.',
    };
  }
  if (error is PostgrestException) {
    final known = <String, String>{
      'PAYROLL_ACCESS_DENIED':
          'Salary and payroll are not available with your current role.',
      'PAYROLL_POLICY_REQUIRED':
          'Complete every payroll policy setting before saving.',
      'PAYROLL_POLICY_OVERLAP':
          'A payroll policy already covers this effective date range.',
      'SALARY_AGREEMENT_OVERLAP':
          'A salary agreement already covers these dates. Use a non-overlapping range.',
      'FINANCIAL_PRECISION':
          'Use no more than four decimal places for rates and quantities.',
      'PAYROLL_SETUP_REQUIRED':
          'Configure the company calendar and policy, then choose a month start and at least one eligible employee.',
      'PAYROLL_UNRESOLVED_INPUTS':
          'Resolve the issues listed in the calculation, then recalculate before review.',
      'PAYROLL_INPUTS_CHANGED':
          'Payroll inputs changed after calculation. Recalculate and review again.',
      'PAYROLL_REVIEW_REQUIRED':
          'Calculate and review this payroll before finalization.',
      'PAYROLL_FINALIZATION_NOT_READY':
          'The month must be complete and the policy must explicitly approve finalization and statutory configuration.',
      'SEPARATE_PAYROLL_REVIEWER_REQUIRED':
          'A different Admin must finalize this payroll under the configured policy.',
      'IMMUTABLE_PAYROLL':
          'Finalized payroll is immutable. Record a linked adjustment in a later period.',
      'PAYROLL_NOT_FINALIZED':
          'Finalize payroll before recording payments or generating payslips.',
      'INVALID_PAYMENT_AMOUNT':
          'Enter a positive amount within the outstanding balance and the currency decimal limit.',
      'INVALID_PAYMENT_DATE':
          'Use a payment date within the payroll period or later, up to today.',
      'INVALID_PAYMENT_REVERSAL':
          'This payment is unavailable or has already been reversed.',
      'INVALID_ADJUSTMENT_SOURCE':
          'Select a finalized payroll item for this employee from an earlier period.',
      'INVALID_LEAVE_DATES_OR_HALF_DAY':
          'Check dates within the annual cycle and whether this policy allows half days.',
      'LEAVE_NOTICE_REQUIRED':
          'This request does not meet the minimum notice period.',
      'LEAVE_INELIGIBLE':
          'This employee is not eligible on the requested dates.',
      'NO_CHARGEABLE_LEAVE_DAYS':
          'The range contains no chargeable leave days under this policy.',
      'LEAVE_OVERLAP':
          'These dates overlap another pending or approved leave request.',
      'INSUFFICIENT_LEAVE_BALANCE':
          'There is not enough available leave. Pending requests reserve balance.',
      'LEAVE_ATTENDANCE_CONFLICT':
          'Recorded attendance conflicts with this leave. Review attendance before approval.',
      'LEAVE_DOCUMENT_REQUIRED':
          'Attach the supporting document required by this policy.',
      'LEAVE_DOCUMENT_NOT_READY':
          'The document upload is incomplete or unavailable. Upload it again.',
      'LEAVE_APPROVER_UNAVAILABLE':
          'An assigned reviewer is required. Contact your administrator.',
      'LEAVE_BALANCE_EXPIRED':
          'This balance has expired and cannot be carried forward.',
      'PAYROLL_PERIOD_LOCKED':
          'Finalized payroll locks this period. Use an authorized adjustment in a later period.',
      'LEAVE_APPROVAL_STEP':
          'This request is waiting for a different approval step. Refresh the list.',
      'INVALID_LEAVE_RANGE':
          'Check the dates, account cycle and half-day selection.',
      'INVALID_LEAVE_POLICY':
          'Check every policy value and the effective date range.',
      'LEAVE_REASON_REQUIRED': 'Enter a reason between 5 and 1000 characters.',
      'WORK_CALENDAR_REQUIRED':
          'An Admin must configure the company work calendar first.',
      'MANUAL_ATTENDANCE_DISABLED':
          'Company policy does not allow manual check-in. Contact your administrator.',
      'ADMIN_APPROVAL_REQUIRED':
          'An administrator must review manual attendance and its corrections.',
      'MANUAL_SESSION_OPEN':
          'Finish or cancel your manual check-in before using GPS attendance.',
      'GPS_SESSION_OPEN':
          'Check out of your open GPS session before starting manual attendance.',
      'SELF_APPROVAL_FORBIDDEN':
          'Another authorized reviewer must decide this request.',
      'NOT_FOUND_OR_FORBIDDEN':
          'This attendance record is unavailable or outside your access.',
      'ATTENDANCE_EMPLOYEE_INELIGIBLE':
          'An active linked employee profile is required to record a punch.',
      'ATTENDANCE_CONFLICT':
          'Attendance changed. Reload the day before submitting again.',
      'ATTENDANCE_LOCKED':
          'This attendance day is locked and cannot be changed.',
      'ATTENDANCE_REQUEST_PENDING':
          'Resolve or cancel the pending request before changing attendance.',
      'ATTENDANCE_ALREADY_DECIDED':
          'This request was already resolved. Refresh the list.',
      'USE_ATTENDANCE_CORRECTION':
          'This day already has attendance. Submit a correction request.',
      'ATTENDANCE_REASON_REQUIRED':
          'Enter a reason between 5 and 500 characters.',
      'INVALID_ATTENDANCE_DATE':
          'Choose an employment date up to today in the company timezone.',
      'INVALID_ATTENDANCE_TIMES':
          'Enter a valid pair of company-local times, within the maximum session duration and before now.',
      'AMBIGUOUS_LOCAL_TIME':
          'These local times occur twice during a daylight-saving change. Ask your administrator to review the original GPS evidence.',
      'GPS_NOT_CONFIGURED':
          'An administrator must enable GPS and configure your branch workplace.',
      'ALREADY_CHECKED_IN':
          'You already have an open check-in. Refresh to check out.',
      'NOT_CHECKED_IN': 'There is no open check-in. Refresh your attendance.',
      'SESSION_TOO_LONG':
          'This session exceeds the maximum duration. Submit a correction request.',
      'GPS_EXCEPTION_EXPIRED':
          'This check-in exception is too old to open a session. Reject it and use a correction request.',
      'INVALID_PUNCH_SEQUENCE':
          'This punch no longer matches the open session. Refresh and review attendance.',
      'INVALID_ATTENDANCE_POLICY':
          'Check duration limits. Maximum session length must be at least the expected daily minutes.',
      'INVALID_WORKPLACE':
          'Enter valid coordinates and a radius between 20 and 10000 metres.',
      'INVALID_GPS': 'A valid current location and accuracy are required.',
      'FORBIDDEN': 'You no longer have permission to perform this action.',
      'UNAUTHENTICATED': 'Please sign in again to continue.',
      'STALE_VERSION':
          'This record was changed by someone else. Reload it before saving.',
      'EMPLOYEE_NOT_FOUND':
          'This employee is unavailable or outside your access.',
      'NOT_FOUND': 'This record is unavailable or outside your access.',
      'LAST_ADMIN_REQUIRED': 'The company must retain an active administrator.',
      'CANNOT_CHANGE_OWN_ACCESS':
          'Another administrator must change your own access.',
      'SELF_ACCESS_CHANGE_FORBIDDEN':
          'Another administrator must change your own access.',
      'EMPLOYEE_PROFILE_REQUIRED':
          'Link an active employee profile before assigning Employee access.',
      'BRANCH_HAS_ACTIVE_EMPLOYEES':
          'Move active employees to another branch before closing this branch.',
      'INVALID_TIMEZONE':
          'Enter a valid IANA timezone, such as Asia/Kolkata or Europe/London.',
      'INVALID_MANAGER': 'Select an active manager from this company.',
      'INVALID_BRANCH': 'Select an active branch from this company.',
      'EMPLOYEE_INACTIVE':
          'Inactive employee records cannot receive new access.',
      'IDEMPOTENCY_CONFLICT':
          'The request changed during a retry. Reload the screen and try again.',
    };
    for (final entry in known.entries) {
      if (error.message.contains(entry.key)) return entry.value;
    }
    if (error.code == '23505') {
      return 'A record with this code or association already exists.';
    }
    if (error.code == '23514' ||
        error.code == '22023' ||
        error.code == '23502') {
      return 'Some details were not accepted. Check the fields and try again.';
    }
    if (error.code == '42501') {
      return 'You do not have permission to perform this action.';
    }
    return 'The request could not be completed. Please retry or contact your administrator.';
  }
  if (error is FunctionException) {
    if (error.status == 401 || error.status == 403) {
      return 'Your session or permissions changed. Sign in again before sending an invitation.';
    }
    if (error.status == 409) {
      return 'An invitation or account association already exists. Refresh and check the current access.';
    }
    if (error.status == 429) {
      return 'Please wait before sending another invitation.';
    }
    if (error.status == 502 || error.status == 503) {
      return 'Email delivery failed. Check that SMTP is configured in Auth settings and try again.';
    }
    if (error.status == 500) {
      return 'The invitation service is temporarily unavailable. Check your internet connection and try again.';
    }
    return 'The invitation could not be delivered. Check your internet connection and retry, or contact your administrator for help.';
  }
  return 'Something went wrong. Please try again.';
}

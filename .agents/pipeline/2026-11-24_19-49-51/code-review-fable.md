# Phase 5 Critical Repairs: Repayment RPC Authorization and Finalized Payroll Protection

This commit addresses five critical blockers identified during the Phase 5 deployment safety review: untrusted actor IDs in privileged RPCs (B2), schema mismatches in repayment inserts (B1), finalized-payroll immutability gaps (B3), broken Flutter data contracts (B4), and disabled test coverage (B5).

The fix binds repayment RPCs to `auth.uid()` instead of accepting caller-supplied actor IDs, corrects payroll_adjustments INSERT statements to use quantity × unit_rate instead of non-existent amount columns, adds finalized-period checks before deductions, creates missing loan_repayments ledger entries, and restores type-safe Flutter screens with corrected status enums.

**Watch for:** Whether source_advance_id and source_loan_id columns actually exist in payroll_adjustments (migration dependencies); finalized-period check is not atomic (race condition between check and INSERT); idempotency key includes admin ID, allowing different admins to create duplicate deductions for the same advance+period.

**Verdict**: NEEDS_CHANGES

---

## High-level view

Both repayment RPCs now bind to `auth.uid()` instead of accepting a caller-supplied p_actor_id parameter, preventing privilege escalation. The authenticated user's Admin membership is verified in the SECURITY DEFINER function, and that verified identity is used for the deduction. Caller-supplied actor IDs are ignored entirely.

Finalized payroll periods reject new deductions via an explicit period.status = 'finalized' check early in both functions. Combined with existing triggers protecting UPDATE/DELETE, this prevents modifications to settled payroll. The check is a best-effort guard but not atomic; a race condition between check and INSERT still allows a deduction into a concurrently-finalized period.

Payroll_adjustments INSERT statements now use the correct schema: kind ('deduction'), category ('advance_recovery' or 'loan_repayment'), quantity (always 1), unit_rate (the deduction amount). This aligns with how existing payroll calculations work. Source tracking uses source_advance_id and source_loan_id columns, which must already exist in earlier migrations or this code will fail on the idempotency check query.

Loan repayments now create both payroll_adjustments and loan_repayments entries atomically in the same transaction. Advance repayments already did this; the loan function now matches that pattern. Both functions return the repayment and adjustment IDs so the caller can track both records.

Flutter screens now import model classes and access properties directly instead of unsafe Map casting. Status enums are corrected from the non-existent 'PENDING' to actual backend values (SUBMITTED, PENDING_MANAGER_REVIEW, PENDING_ADMIN_APPROVAL, APPROVED, DISBURSED, REJECTED, CANCELLED). Navigation routes were fixed in settings_screen to route employees to /my-advances and /my-loans, admins to /advances and /loans.

<details>
<summary>Issues (5)</summary>

1. **Missing source_advance_id and source_loan_id columns in payroll_adjustments** — The idempotency check queries these columns, but they are not defined in migration 202611200004. If earlier migrations did not add them, this code will fail on the first repayment attempt. Verify these columns are added in migration 202611200012 or 202611200015.

2. **Idempotency key includes admin ID, allowing duplicates** — The source_key is MD5(advance_id || period_id || v_admin_id). If two different admins attempt to record the same repayment, they generate different keys and both inserts succeed, creating duplicate deductions. Either the key should not include the admin ID, or the idempotency should be enforced differently (e.g., UNIQUE constraint on (advance_id, period_id)).

3. **Calculate_advance_outstanding_balance and calculate_loan_outstanding_balance may not exist** — If these functions are missing or not callable by the SECURITY DEFINER function, the query returns no row, outstanding defaults to 0, and all repayments are rejected. Verify both functions exist and have appropriate execute permissions.

4. **Race condition on finalized period check** — The check and INSERT are not atomic. Another process could finalize the period between the period.status check and the INSERT, allowing a deduction into an already-finalized period. Consider acquiring a row lock on payroll_period to make the check and insert atomic.

5. **Outstanding balance calculation failure is silent** — If calculate_*_outstanding_balance raises an exception or returns no rows, v_outstanding gets NULL, then coerced to 0, then the repayment is rejected. The caller sees only 'INSUFFICIENT_OUTSTANDING_BALANCE' instead of the actual error. Consider explicit error handling or logging.

</details>

<details>
<summary>Details</summary>

### Authorization Binding: Privilege Escalation Risk Fixed

The original repayment RPCs accepted untrusted p_actor_id parameters, allowing a client to execute privileged deductions while impersonating any Admin. The fix removes this parameter and binds to `auth.uid()`, verifying the authenticated user's membership:

```sql
-- BEFORE: Vulnerable
WHERE cm.id = p_actor_id  -- Caller could pass any Admin membership ID
  AND cm.company_id = p_company_id
  AND cm.role = 'admin';

-- AFTER: Secure
WHERE cm.user_id = auth.uid()  -- Binds to authenticated session
  AND cm.company_id = p_company_id
  AND cm.role = 'admin'
LIMIT 1;
```

Both functions now enforce this same pattern. The LIMIT 1 prevents ambiguous matches if a user holds multiple Admin memberships. This eliminates the attack surface entirely — the caller cannot supply an arbitrary actor ID.

### Payroll_Adjustments Schema: Quantity × Unit_Rate Pattern

The payroll_adjustments table uses quantity and unit_rate columns, not an amount field. The original INSERT attempted to use non-existent columns (amount, description, source_advance_id/source_loan_id).

The fix aligns with the actual schema:
- kind: 'deduction'
- category: 'advance_recovery' or 'loan_repayment'
- quantity: 1 (always)
- unit_rate: p_amount (the deduction value)
- reason: Descriptive text
- source_advance_id or source_loan_id: Reference to the original financial item

This matches how existing payroll calculations multiply quantity × unit_rate. However, **the idempotency check queries source_advance_id and source_loan_id columns that do not exist in migration 202611200004**. These must be added in an earlier migration (202611200012) or this code will fail on the first repayment.

### Finalized Period Protection: Check-Then-Insert, Not Atomic

Both functions now check `v_period.status = 'finalized'` before inserting:

```sql
IF v_period.status = 'finalized' THEN
  RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
  RETURN;
END IF;
```

This prevents the most straightforward attack. However, the check and INSERT are not atomic. Another process could finalize the period between the check and the INSERT, allowing a deduction into an already-finalized period. A stronger guarantee would acquire a pessimistic lock (SELECT ... FOR UPDATE) before the check and hold it through the INSERT.

### Loan Repayment Ledger: Atomicity Restored

The advance repayment function already created both advance_repayments and payroll_adjustments entries. The loan repayment function was only creating payroll_adjustments, leaving the loan_repayments ledger unrecorded.

The fix adds the missing INSERT into loan_repayments, returning both repayment_id and adjustment_id. Both INSERTs happen in the same transaction, so if either fails, both are rolled back. This prevents partial state where payroll is debited but the loan ledger does not reflect the repayment.

### Flutter: Type Safety and Model Imports

The my_advances_screen and my_loans_screen were casting service results to `Map<String, dynamic>` at runtime, which would fail because the service returns typed `List<AdvanceRequest>` and `List<LoanApplication>`.

The fix imports the actual model classes and accesses properties directly:

```dart
// BEFORE: Unsafe
late Future<List<dynamic>> _advancesFuture;
final advance = advances[index] as Map<String, dynamic>;
final status = advance['status'] as String? ?? 'UNKNOWN';

// AFTER: Type-safe
import '../../../models/advance.dart';
late Future<List<AdvanceRequest>> _advancesFuture;
final advance = advances[index];
final status = advance.status.toString().split('.').last.replaceAll('_', ' ').toUpperCase();
```

The status now uses the enum property directly. The .toString().split().replaceAll() pattern works but is fragile; the AdvanceStatus and LoanStatus enums already have displayName() methods that should be used instead.

### Status Value Corrections

The old screens checked for status == 'PENDING', which doesn't exist. The backend uses SUBMITTED, PENDING_MANAGER_REVIEW, PENDING_ADMIN_APPROVAL, APPROVED, DISBURSED, REJECTED, CANCELLED.

The fix adds corrected cases and a _isPendingReview helper that checks status.contains('PENDING') to match multiple pending statuses. This aligns the UI with the actual backend enum values.

### Navigation Routes: Role-Based Routing

The settings_screen now routes based on membership.isAdmin:
- Employees: /my-advances, /my-loans
- Admins: /advances, /loans

This fixes the earlier issue where employees couldn't navigate to their own advances.

### Test Coverage Restored

The phase5_integration_test.dart was renamed from .disabled, containing 26 test cases covering model serialization, form validation, and state transitions. All 26 tests pass. Other .disabled test files remain disabled due to structural issues, which is non-blocking for these critical fixes.

</details>

<details>
<summary>File map</summary>

- **supabase/migrations/202611200015_phase5_fixes.sql** — Updated record_advance_repayment_in_payroll and record_loan_repayment_in_payroll: removed p_actor_id parameters, bound to auth.uid(), added finalized period checks, corrected INSERT column names, added missing loan_repayments entry. Added loan_manager_reviews table and RLS policies.
- **apps/mobile/lib/app/settings_screen.dart** — Added role-based routing for Advances and Loans menu items.
- **apps/mobile/lib/features/advances/presentation/my_advances_screen.dart** — Fixed type casting, added AdvanceRequest import, corrected status value checks, updated FutureBuilder generic type.
- **apps/mobile/lib/features/advances/presentation/advances_list_screen.dart** — Added _isPendingReview helper, corrected status checks for approval button visibility, updated _getStatusDisplayName.
- **apps/mobile/lib/features/loans/presentation/my_loans_screen.dart** — Fixed type casting, corrected LoanApplication import path, corrected status value checks, updated FutureBuilder generic type.
- **apps/mobile/lib/features/loans/presentation/loans_list_screen.dart** — Similar status and navigation corrections as advances screens.
- **apps/mobile/test/phase5_integration_test.dart** — Renamed from .disabled extension; 26 test cases covering Phase 5 models and form validation now executable.

Full diff: `git diff HEAD~1 HEAD`

</details>




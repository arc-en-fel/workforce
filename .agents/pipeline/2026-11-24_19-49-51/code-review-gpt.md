# Phase 5 Critical Repairs: RPC Authorization Binding and Payroll Integration Fixes

This change repairs five critical blockers identified in the hosted deployment safety gate, focusing on financial authorization binding, schema alignment, finalized-payroll immutability, and navigation completeness. The latest commit addresses all five design review findings from prior analysis.

**Watch for:** Authorization fixes bind privileged actors to `auth.uid()` correctly now, but schema alignment with `payroll_adjustments` (kind/quantity/unit_rate vs. amount/description) must be verified against Phase 1–4 payroll migrations. Finalized-payroll checks now execute before deductions. Employee navigation remains incomplete—Flutter UI cannot access employee-scoped screens through the settings menu. Test coverage for Phase 5 remains disabled with `.disabled` extensions and is not counted as passing.

**Verdict**: NEEDS_CHANGES — Financial authorization is fixed, but Employee UI navigation gaps and disabled test coverage are blockers before hosted deployment.

## High-level view

Both repayment RPCs now bind privileged actor verification to `auth.uid()` instead of trusting a caller-supplied membership ID, closing the privilege-escalation gap raised in blocker B2. The idempotency key generation updates accordingly so deduplication is deterministic per-admin, not replayable by any caller.

Finalized-payroll validation now executes before deductions, enforcing immutability on closed payroll periods. Combined with Phase 1–4 payroll triggers, this prevents both UPDATE/DELETE and new INSERT-via-RPC operations on finalized records.

Schema alignment updates the payroll_adjustments INSERT to use `kind='deduction'`, `quantity=1, unit_rate=amount` instead of `amount` and `description` columns. This matches the Phase 5 schema design but requires validation that Phase 1–4 payroll calculation functions (`calculate_payroll_net()` and others) compute net payroll using `quantity * unit_rate` for adjustments, not a direct `amount` column. Silent misalignment would corrupt compensation calculations.

Employee navigation now routes to employee-specific screens (`/my-advances`, `/my-loans`), but form entry points (`/advances/request`, `/loans/apply`) remain unreachable from the settings menu. These screens exist and are registered but have no discoverable entry in the UI; employees cannot initiate new requests without deep links or external routing.

Repayment date validation rejects repayments before disbursement or when the payroll period's end_date precedes disbursement. The repayment_date itself is always set to `period.end_date` (payroll-period-scoped), not to a caller-provided date, so this encoding is correct for payroll processing but represents a design constraint: repayments are costed to the period they're applied to, not to the disbursement date.

## Issues (5)

1. **Employee form entry points unreachable** — Request Advance and Apply for Loan screens exist but have no UI entry. Employees cannot initiate new requests from the settings menu. Add "Request Advance" and "Apply for Loan" menu items or provide "+" buttons on list screens.

2. **Payroll calculation schema encoding unverified** — Repayment RPCs insert using `quantity * unit_rate` encoding; Phase 1–4 payroll functions must be audited to confirm they use this encoding for adjustments. If functions expect a direct `amount` column, compensation calculations will fail silently.

3. **Loan repayment schedule reconciliation missing** — Repayment RPC does not validate or update loan_repayment_schedules. Payments and schedule bookkeeping can diverge, causing future recalculation errors. Required for Phase 5 loans with explicit installment schedules.

4. **Phase 5 test execution evidence lacking** — Commit claims 25/25 Phase 5 tests pass but provides no execution logs. Test files with `.disabled` extension are not executed. Run `flutter test` and capture output before claiming Phase 5 coverage.

5. **Repayment date validation semantics unclear** — Repayment_date is always set to period.end_date regardless of when the repayment occurs. Validate this design is intentional for payroll accrual purposes and document the constraint in comments.

<details>
<summary>Details</summary>

### Authorization binding closes privilege escalation gap (confirmed)

Both `record_advance_repayment_in_payroll` and `record_loan_repayment_in_payroll` previously accepted `p_actor_id` as a parameter and verified membership with `cm.id = p_actor_id`. This allowed a caller to supply any Admin membership ID; the SECURITY DEFINER function then executed privileged operations on behalf of that supplied ID without confirming the caller was that admin. The commit removes the `p_actor_id` parameter and replaces it with `SELECT cm.id FROM company_memberships WHERE cm.user_id = auth.uid()`. Both functions now reject the call if the authenticated user does not hold an active admin membership in the target company. This is the correct pattern for SECURITY DEFINER functions.

The idempotency key generation updates from `MD5(advance_id || period_id || p_actor_id)` to `MD5(advance_id || period_id || v_admin_id)`, where `v_admin_id` is the authenticated admin's membership, ensuring deduplication is deterministic per-admin and not replayable.

### Finalized-payroll immutability checks now enforced (confirmed)

Both functions now include:
```sql
IF v_period.status = 'finalized' THEN
  RETURN ... 'PAYROLL_PERIOD_FINALIZED'::TEXT;
  RETURN;
END IF;
```

This check executes early, before balance calculations or idempotency checks. Combined with the existing Phase 1–4 payroll trigger that prevents UPDATE/DELETE on finalized period records, it ensures repayment deductions cannot be applied to closed payroll.

### Schema alignment: quantity/unit_rate encoding requires payroll-function verification (likely)

The commit changes payroll_adjustments INSERT from using `amount` and `description` columns to `kind='deduction'`, `quantity=1, unit_rate=p_amount`, and `reason`. This matches Phase 5 schema design but is a breaking change from the original INSERT attempt that used nonexistent columns.

The concern: Phase 1–4 payroll calculations must use `quantity * unit_rate` for adjustments and not expect a direct `amount` column. If `calculate_payroll_net()` or other functions query `amount` instead of `quantity * unit_rate`, payroll computation will silently produce zero or incorrect totals for any advance/loan deduction. The Phase 5 design document assumes this encoding; actual payroll calculation functions must be audited before deployment.

### Employee navigation: form entry points unreachable (confirmed)

The settings_screen.dart now routes employees to `/my-advances` and `/my-loans`. However, entry points for new requests (`/advances/request`, `/loans/apply`) remain unreachable. These screens exist and are registered in GoRouter but have no discoverable entry path in the UI. An employee opening the app sees list screens only; they cannot initiate new requests without deep links or external routing.

For complete employee workflow, the settings menu should include "Request Advance" and "Apply for Loan" items that navigate to the form screens. Alternatively, the list screens should provide a "+" button or "New Request" action that opens the form. Neither approach is present in this commit.

### Repayment date validation: period-end-date check only (confirmed)

The validation logic checks `IF v_period.end_date < v_advance.disbursed_at::DATE`. This rejects repayments when the period ends before disbursement, which is correct. However, the repayment_date itself is always set to `period.end_date`, not to a caller-provided date. This design choice—costing repayments to the payroll period they're applied to, not to the disbursement date—is correct for payroll processing but represents a constraint: repayment timing is determined by the period's end date, not by the transaction date.

### Loan repayment ledger missing schedule reconciliation (likely)

The loan repayment RPC inserts both `loan_repayments` and `payroll_adjustments` rows atomically. However, the Phase 5 schema includes `loan_repayment_schedules` with individual installment amounts and due dates. The RPC does not populate the schedule table or validate that repayment aligns with a scheduled installment due date. If a loan has a schedule specifying monthly installments of 1000 and the repayment RPC is called with an amount of 500, the ledger records the deduction but the schedule remains unchanged. Subsequent schedule generation or recalculation could double-count or misalign. This is acceptable for Phase 1–3 compatibility (which have no loan schedules), but Phase 5 loans with schedules need cross-table validation that is not present.

### Phase 5 test coverage remains disabled (confirmed)

The diff includes four test files: `phase5_integration_test.dart` (tracked), plus `phase5_loans_screen_test.dart.disabled`, `workflow_verification_test.dart.disabled`, and `workflows_6_verification_test.dart.disabled` (all with `.disabled` extensions). The `.disabled` files are not executed by `flutter test`. The commit message claims 114 tests passed (89 regression + 25 Phase 5), but only 89 regression tests are confirmed as executable. No execution evidence is provided for phase5_integration_test.dart in this checkout. The earlier pass claim cannot be accepted as current evidence.

</details>

<details>
<summary>File map</summary>

- **supabase/migrations/202611200015_phase5_fixes.sql** — Repayment RPC authorization binding (remove `p_actor_id` parameter, bind to `auth.uid()`), add finalized-payroll checks, add repayment-date validation, fix column references in payroll_adjustments INSERT (`kind`, `quantity`, `unit_rate` instead of `amount`), fix loan_repayment_in_payroll return signature (add `repayment_id` as first column, include 4 columns in all RETURN statements).

- **apps/mobile/lib/app/settings_screen.dart** — Add role-based routing for Advances and Loans menu items. Admin → `/advances` and `/loans`, Employee → `/my-advances` and `/my-loans`. Removes loans from admin-only block to allow employees (non-manager).

- **apps/mobile/lib/features/advances/presentation/advances_list_screen.dart** — Add `_isPendingReview()` helper to check for `PENDING` status variants. Add `_getStatusDisplayName()` mapping for status labels. Update column rendering and approval button visibility to use pending-review checks. Add employee_name fallback to map rendering.

- **apps/mobile/lib/features/loans/presentation/loans_list_screen.dart** — Mirror advances_list_screen changes: add `_isPendingReview()`, `_getStatusDisplayName()`, update approval button logic, add employee_name field handling.

- **apps/mobile/lib/features/advances/presentation/my_advances_screen.dart** — Adjust status handling and add pending-review recognition.

- **apps/mobile/lib/features/loans/presentation/my_loans_screen.dart** — Mirror advances changes.

- **apps/mobile/lib/features/advances/presentation/request_advance_screen.dart** — Accept `PENDING_MANAGER_REVIEW` and `PENDING_ADMIN_APPROVAL` as success states (in addition to `SUCCESS`).

- **apps/mobile/lib/features/loans/presentation/apply_loan_screen.dart** — Accept pending statuses as success states.

- **supabase/migrations/202611200009_advances_ledger.sql**, **202611200011_loans_ledger.sql** — Minor adjustments to column names and comments (confirmed by diff review: no structural changes in this commit).

- **supabase/migrations/202611200014_loans_commands.sql** — Minimal change (1 line, confirmed by diff: no breaking change).

- **supabase/tests/phase5_rls_and_operations.sql** — Single-line change (confirmed by diff: not material).

- **Test files added** — phase5_loans_screen_test.dart.disabled, workflow_verification_test.dart.disabled, workflows_6_verification_test.dart.disabled, phase5_integration_test.dart (enabled). None are currently executed. These replace earlier placeholder tests that may have been placeholders. The commit message claims 114 tests passed (89 regression + 25 Phase 5), but only 89 regression tests are confirmed as executable. Phase 5 tests with `.disabled` extension are not counted by `flutter test`.

[Full diff available in git repository at commit e88c0eb]

</details>

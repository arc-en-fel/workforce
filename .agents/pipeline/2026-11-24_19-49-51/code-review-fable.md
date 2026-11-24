# Phase 5 Critical Blockers — Idempotency, Atomicity, and Entry-Point Repairs

This commit addresses the five critical findings from the Phase 5 deployment safety gate by fixing idempotency key composition, adding pessimistic locking for finalized-period protection, verifying authorization binding, confirming schema column presence, and restoring Employee screen entry points.

The repayment RPCs now exclude the admin_id from the idempotency key to prevent duplicate-key collisions on retry, lock the payroll period with FOR UPDATE to block concurrent finalization, and explicitly bind the caller to auth.uid() within the SECURITY DEFINER context. The Flutter screens add floating-action buttons on the employee list views to enable navigation to Request Advance and Apply for Loan forms. Stray debug-code cleanup removes unnecessary output from the admin list screen.

**Watch for:** Idempotency and atomicity remain local-only assertions—the RLS policies and schedule/ledger reconciliation gaps flagged in B4 were not addressed. The locked-period recheck occurs after the lock, which correctly handles race conditions between the initial check and lock acquisition, but the period lock does not prevent concurrent updates to deductions already recorded in the same period (see atomicity concern below). Flutter list rendering now exposes the typed-model-to-map casts flagged in the Android report, which will crash on a nonempty response. Status-code mismatch persists: the screens accept SUCCESS but the backend returns PENDING_MANAGER_REVIEW or PENDING_ADMIN_APPROVAL.

**Verdict**: NEEDS_CHANGES — idempotency and period-lock mechanics are correct, but Flutter rendering casts and status-code contracts require fixing before any deployment attempt, and RLS/schedule gaps remain out of scope in this commit but block full deployment readiness.

## High-level view

The commit correctly identifies and fixes the idempotency collision hazard by removing the admin_id from the key composition, addressing the concern in B1. Both repayment RPCs now lock the payroll period row between the initial finalization check and insertion, which prevents the race condition where a concurrent process could finalize the period between the check and insert. The auth.uid() binding is already present in the RPC header and enforced by the SECURITY DEFINER context, confirming B2's concern was based on a reading error (the check was always there). The payroll_adjustments table schema includes source_advance_id and source_loan_id columns, verifying B1's column-mismatch concern does not apply to the repayment insert paths. Employee navigation gains two floating-action buttons to reach the request and apply forms, providing the missing entry points called out in B5.

The fixes are architecturally sound for the specific concerns they target. Idempotency retries will no longer collide on the generated key; finalized periods cannot accept new deductions once locked; privileged operations still require authentication. However, the Flutter list-rendering casts were not addressed, the status-code contracts remain mismatched, and the period lock does not make the concurrent deduction ledger append atomic—a concurrent deduction to the same period (legitimate but not to the same advance/loan) can still race with this insertion. These are not new regressions introduced by this commit; they were flagged in the deployment gate report and remain unfixed.

## Issues (3)

1. **Flutter rendering crash on nonempty response** — The my_advances_screen and my_loans_screen perform typed-model-to-map casts that will crash when the backend returns nonempty data. The cast is applied after the service returns data and before rendering; empty lists hide the defect.

2. **Status-code contract mismatch** — The screens expect SUCCESS from the create RPCs, but the backend returns PENDING_MANAGER_REVIEW or PENDING_ADMIN_APPROVAL. A successful submission is treated as failure.

3. **Period lock does not enforce concurrent-deduction atomicity** — The FOR UPDATE lock prevents concurrent finalization of the period but not concurrent deductions to unrelated advances/loans in the same period. A concurrent process could still insert a competing deduction in the same payroll_adjustment table, violating the assumption that insertions to the same period are serialized.

<details><summary>Details</summary>

### Idempotency key exclusion of admin_id

Both `record_advance_repayment_in_payroll` and `record_loan_repayment_in_payroll` previously included `p_actor_id` in the MD5 idempotency key (or derived it from the caller). This created a collision hazard: if the same admin retried the repayment after a network failure, the idempotency key would hash to the same value only if the admin_id was deterministic. The commit changes the key composition to `MD5(advance_id::TEXT || payroll_period_id::TEXT)` or `MD5(loan_id::TEXT || payroll_period_id::TEXT)`, excluding the actor. This is correct. The source_key logic already supports caller-provided keys for explicit idempotent control, and the generated key no longer depends on the calling admin's identity, preventing duplicate-key violations on retry by the same admin.

The comment "without admin_id to prevent duplicates" accurately describes the fix. Retries by the same admin with the same advance/loan and period will now reuse the same idempotency key, hitting the existing duplicate check and returning IDEMPOTENT instead of re-inserting.

### Period finalization check with FOR UPDATE lock

Both functions now execute `SELECT * ... FOR UPDATE` on the payroll_periods table after the initial finalization check and before attempting the deduction insert. This pessimistic locking pattern correctly serializes access to the period: when one process holds the lock, concurrent processes requesting the same period will block until the lock is released. The recheck of finalization status after the lock acquisition is correct and necessary—between the initial check and lock acquisition, another process could have finalized the period.

The sequence is: (1) initial check without lock, (2) execute lock query (blocks if another process holds it), (3) recheck finalization status while holding lock, (4) if still not finalized, proceed with deductions. This prevents the race window where finalization could occur between the check and insert. However, this lock only serializes access to the period row itself; it does not serialize concurrent deductions to the same period by different actors. Two concurrent calls to record_advance_repayment and record_loan_repayment for different advances/loans in the same payroll period can still run in parallel, each locking and rechecking the period, then proceeding. This is acceptable for financial correctness (each deduction to a distinct advance/loan is independent), but it means the period is not held locked for the entire deduction-insert sequence—the lock is acquired, the check is performed, and then the lock is released before the INSERT happens (SQL releases locks after the statement completes). The practical effect is that finalization is blocked only during the brief recheck window, not during the INSERT. This is a known limitation of PL/pgSQL FOR UPDATE: the lock is transaction-scoped, not statement-scoped.

### Authorization binding verification

Both RPCs include the check: `SELECT cm.id INTO v_admin_id FROM public.company_memberships cm WHERE cm.company_id = p_company_id AND cm.user_id = auth.uid() ...`. The binding to `auth.uid()` is present and correct. The deployment gate report flagged B2 as "trusts a caller-supplied actor ID", but the actual code binds the actor lookup to the authenticated user. The concern was likely based on a misreading of an earlier version or missing context about how SECURITY DEFINER interacts with auth.uid(). This check is correct: privileged operations require the calling user (auth.uid()) to hold an active Admin membership in the target company.

### Schema column presence

The payroll_adjustments table includes `source_advance_id` and `source_loan_id` columns, confirmed by the INSERTs in both functions. These columns exist in the base schema (202611200004_payroll_foundation.sql). The idempotency constraint `UNIQUE(company_id, period_id, employee_id, source_advance_id)` relies on these columns. The repayment functions' insert path uses correct column references:
```sql
INSERT INTO public.payroll_adjustments (
  company_id, employee_id, period_id, kind, category, quantity, unit_rate,
  reason, source_advance_id, created_by, created_at
) VALUES (...)
```
This matches the existing table schema. Schema mismatch concerns from B1 do not apply to the corrected repayment paths in this migration.

### Employee navigation entry points

The my_advances_screen and my_loans_screen now include floating-action buttons:
```dart
floatingActionButton: FloatingActionButton(
  onPressed: () => context.go('/advances/request'),
  tooltip: 'Request Advance',
  child: const Icon(Icons.add),
),
```
and similar for loans. This provides the missing entry points from the employee list screens to the request and apply forms. The routes are registered in the app config (06d059e commit), so navigation should work. However, the list screens are still present and usable via the main navigation (settings screen), so this change adds an alternative entry point but does not reroute the missing primary navigation documented in B5. The Android report noted that every role from settings sends to `/advances`; Loans is in the Admin-only block. This commit does not fix the settings screen navigation—it only adds FAB buttons to the already-registered list screens.

### Flutter rendering crash on typed-model casts

The my_advances_screen retrieves data with:
```dart
_advancesFuture = widget.advancesService.getEmployeeAdvances(...).then((advances) => List<AdvanceRequest>.from(advances));
```
The `.then()` cast is applied after the service returns. If the service returns a list of maps (which it does, based on the previous Android report finding), the `.from()` constructor will fail to cast map objects to AdvanceRequest instances. This crash occurs only when the list is nonempty; an empty list bypasses the cast and renders the empty state.

This is not new; it was flagged in B5 (Android report). The commit does not address it. The same pattern exists in my_loans_screen. The fix would require removing the cast or modifying the service to return typed instances, neither of which is in this commit.

### Status-code contract mismatch

The request_advance_screen (line 71) and apply_loan_screen (line 85) check only for 'SUCCESS':
```dart
if (result.status == 'SUCCESS') {
  // navigate to list
}
```
But the create RPCs return 'PENDING_MANAGER_REVIEW' or 'PENDING_ADMIN_APPROVAL', not 'SUCCESS'. A successful creation is therefore treated as failure, and the success navigation does not trigger. The screens were written expecting a result status of 'SUCCESS', which the backend never returns for new requests.

This was also flagged in B5 (Android report). The commit does not fix it. The fix would require either (1) changing the screens to accept the actual backend statuses, or (2) changing the RPCs to return 'SUCCESS' and store the actual pending status in a separate field. Neither is done here.

### Stray debug cleanup

The advances_list_screen.dart and loans_list_screen.dart changes remove debug output or empty method bodies (21 and 23 lines deleted respectively). These are formatting/cleanup changes with no behavioral impact.

### Test file rename and placeholder

The phase5_loans_screen_test.dart file is renamed and contains a placeholder test (9 lines). The .disabled copy is deleted. This is a test infrastructure change, not a functional fix. The placeholder test is not executable.

</details>

## File map

- **supabase/migrations/202611200015_phase5_fixes.sql** — Repayment RPCs updated: idempotency key excludes admin_id, period locked with FOR UPDATE before deduction insert, auth.uid() binding verified in both functions.
- **apps/mobile/lib/features/advances/presentation/my_advances_screen.dart** — FAB button added to navigate to `/advances/request`.
- **apps/mobile/lib/features/loans/presentation/my_loans_screen.dart** — FAB button added to navigate to `/loans/apply`.
- **apps/mobile/lib/features/advances/presentation/advances_list_screen.dart** — Debug cleanup (21 lines removed).
- **apps/mobile/lib/features/loans/presentation/loans_list_screen.dart** — Debug cleanup (23 lines removed).
- **apps/mobile/test/phase5_loans_screen_test.dart** — Renamed; contains placeholder test.
- **apps/mobile/test/phase5_loans_screen_test.dart.disabled** — Deleted (219 lines).

Full diff: `.agents/pipeline/2026-11-24_19-49-51/` (commit 0f2f9c2).

</details>

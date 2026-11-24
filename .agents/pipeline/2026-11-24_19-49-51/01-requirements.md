# Phase 5 Critical Repairs — Requirements Document

**Date:** 24 November 2026  
**Project:** Workforce (PagarBook Clone) — Phase 5 Advances & Loans  
**Status:** Requirements Gathering (Pre-Repair)  
**Scope:** Fix five critical blockers before hosted Phase 5 deployment  

---

## Summary

Five critical defects were identified during Phase 5 deployment safety review (PHASE5_HOSTED_DEPLOYMENT_REPORT.md, blockers B1–B5). None have been fixed. This requirement document prescribes the exact repairs needed to unlock hosted Phase 5 deployment.

**Current state:**
- 15 prior migrations deployed to hosted Supabase (Phases 1–4)
- Eight Phase 5 migrations remain local-only (202611200008–202611200015)
- Six Phase 5 screens registered in Flutter app (not all reachable via UI)
- Phase 5 models, services, and SQL fixtures exist but contain schema/authorization/status mismatches
- All existing uncommitted changes in working tree must be preserved; no reset, stash, or cleanup

**Deployment blocker:** Phase 5 cannot be deployed remotely until all five critical defects are resolved and reverified locally.

---

## Functional Requirements

### FR1 — Repair Repayment RPC Database Mismatches (B1)

**Current defect:** Both `record_advance_repayment_in_payroll` and `record_loan_repayment_in_payroll` RPCs (migration 202611200015, lines 163 and 271) attempt to INSERT into `public.payroll_adjustments` using non-existent columns `amount` and `description`.

**Actual schema:** `payroll_adjustments` table (migration 202611200004, lines 39–44) requires `kind`, `quantity`, `unit_rate`, and `reason` columns. It has no `amount` or `description` columns.

**What must be fixed:**
1. Inspect the actual payroll schema (all 15 prior migrations, especially 202611200004, 202611200005, 202611200012).
2. Identify the correct columns/types for recording advance and loan repayments in `payroll_adjustments`.
3. Update both RPC insert statements to use the actual payroll schema columns.
4. Verify the RPC logic correctly maps repayment amount → quantity + unit_rate (or alternative correct decomposition).
5. Ensure repayment allocation integrates with the payroll period model (not just orphaned adjustment rows).
6. Test both RPCs with realistic payroll data in an isolated environment to confirm insert paths execute successfully.

**Files to modify:**
- `supabase/migrations/202611200015_phase5_fixes.sql` (lines 94–180 and 200–310)

**Acceptance:** Both RPC insert paths execute successfully against the actual payroll_adjustments schema; no column-not-found errors; deductions appear in payroll records.

---

### FR2 — Bind Privileged Actors to auth.uid() (B2)

**Current defect:** Both repayment RPCs select an active Admin membership using `cm.id = p_actor_id` (migration 202611200015, lines 94 and 210) without binding that membership to `auth.uid()`. Both execute as `SECURITY DEFINER`.

**Risk:** A caller can supply any Admin membership ID and execute privileged operations on behalf of that Admin, bypassing authentication.

**What must be fixed:**
1. Audit all Phase 5 RPCs (repayment, approval, disbursement, reversal functions) for privileged operations.
2. Identify every SECURITY DEFINER function and every RPC that checks membership/role.
3. Add explicit checks binding `p_actor_id` to `auth.uid()` or extract actor identity from `auth.uid()` directly instead of accepting it as a parameter.
4. Verify that client-supplied role or company identifiers cannot bypass authorization.
5. Confirm that cross-company financial access is rejected (e.g., Admin from Company A cannot access Company B's employees).
6. Test unauthorized access attempts (wrong actor ID, wrong company, anonymous caller) and confirm they are rejected.

**Files to modify:**
- `supabase/migrations/202611200013_advances_commands.sql` (all RPC definitions)
- `supabase/migrations/202611200014_loans_commands.sql` (all RPC definitions)
- `supabase/migrations/202611200015_phase5_fixes.sql` (all RPC definitions)

**Acceptance:** All privileged RPCs require `auth.uid()` to match the authenticated user; client-supplied identifiers cannot escalate privileges; cross-company access is impossible.

---

### FR3 — Enforce Finalized-Payroll Protection (B3)

**Current defect:** Both repayment RPCs (migration 202611200015) fetch the payroll period but do not:
- Reject `status = 'finalized'` 
- Lock or revalidate the period and balance before recording a deduction
- Validate that disbursement date is within the active payroll period

Additionally, the loan repayment function returns after inserting a payroll adjustment without:
- Inserting a `loan_repayments` row
- Applying repayment to the loan's repayment schedule

This breaks the claimed atomicity of adjustment + ledger record and fails to reconcile the loan schedule.

**What must be fixed:**
1. Add pre-insertion checks to reject finalized payroll periods (status = 'finalized').
2. Add balance validation to prevent overspending outstanding loan/advance balances.
3. Add disbursement-date validation to enforce repayment within the payroll period window.
4. Ensure advance and loan repayment functions both update their respective ledger tables (`advance_repayments` or `loan_repayments`).
5. Verify that reversals require authorization and audit records (not currently implemented).
6. Add idempotency support: rejected or cancelled requests must not trigger deductions; approved requests must not be treated as money disbursed.
7. Test concurrent operations and verify that balance checks prevent race-condition overspending.
8. Test finalized period rejection in isolation.

**Files to modify:**
- `supabase/migrations/202611200015_phase5_fixes.sql` (lines 163–310)
- Possibly: `supabase/migrations/202611200009_advances_ledger.sql`, `supabase/migrations/202611200011_loans_ledger.sql` (review existing ledger structure)

**Acceptance:** 
- Finalized periods reject new repayment insertions.
- Balance is checked before recording; overspend is impossible.
- Loan repayment function updates both payroll_adjustments and loan_repayments ledger.
- Advance repayment function updates both payroll_adjustments and advance_repayments ledger.
- Concurrent repayments cannot exceed outstanding balance.
- Idempotent retries work without double-deducting.

---

### FR4 — Correct Flutter Data Contracts and Status Handling (B5)

**Current defects (from PHASE5_ANDROID_SMOKE_TEST_REPORT.md):**

1. **Employee navigation incomplete:** Settings screen (line 36) sends every role to `/advances`; Loans navigation (line 75) is inside the Admin-only block. No UI navigation targets Employee screens (`/my-advances`, `/my-loans`, `/advances/request`, `/loans/apply`).

2. **Typed-model casts to maps fail:** 
   - `my_advances_screen.dart:35` casts `AdvanceRequest` results to map (should use typed model)
   - `my_loans_screen.dart:36` casts `LoanApplication` results to map (should use typed model)

3. **Success status mismatch:** 
   - `request_advance_screen.dart:71` accepts only `SUCCESS`
   - `apply_loan_screen.dart:85` accepts only `SUCCESS`
   - Backend RPCs return `PENDING_MANAGER_REVIEW` or `PENDING_ADMIN_APPROVAL` (not `SUCCESS`)
   - Successful backend submissions appear as failures to the user

4. **Approval button logic:**
   - `advances_list_screen.dart:202`/`:244` checks for status `PENDING` (incorrect; actual statuses are `PENDING_MANAGER_REVIEW`, `PENDING_ADMIN_APPROVAL`)
   - `loans_list_screen.dart:203`/`:245` checks for status `PENDING` (same issue)
   - Approval buttons don't appear for valid pending requests

**What must be fixed:**
1. Update Employee navigation in settings_screen.dart to route Loans to the loans screens (not inside Admin block).
2. Add Employee entry points for `/my-advances`, `/my-loans`, `/advances/request`, `/loans/apply`.
3. Remove unsafe map casts from my_advances_screen.dart and my_loans_screen.dart; use typed models directly.
4. Update request_advance_screen.dart success check to accept `PENDING_MANAGER_REVIEW` or `PENDING_ADMIN_APPROVAL` as success (request was created).
5. Update apply_loan_screen.dart success check to accept `PENDING_MANAGER_REVIEW` or `PENDING_ADMIN_APPROVAL` as success.
6. Update advances_list_screen.dart and loans_list_screen.dart to check for the correct pending statuses when enabling approval/rejection buttons.
7. Verify all six Phase 5 screens render without exceptions when data is present (empty lists should not hide defects).
8. Verify form validation and error messages are displayed correctly.
9. Verify loading indicators appear during async operations.
10. Verify duplicate submissions are prevented.

**Files to modify:**
- `apps/mobile/lib/app/settings_screen.dart` (line 36, line 75 navigation routing)
- `apps/mobile/lib/features/advances/presentation/my_advances_screen.dart` (line 35)
- `apps/mobile/lib/features/advances/presentation/request_advance_screen.dart` (line 71)
- `apps/mobile/lib/features/advances/presentation/advances_list_screen.dart` (lines 202, 244)
- `apps/mobile/lib/features/loans/presentation/my_loans_screen.dart` (line 36)
- `apps/mobile/lib/features/loans/presentation/apply_loan_screen.dart` (line 85)
- `apps/mobile/lib/features/loans/presentation/loans_list_screen.dart` (lines 203, 245)

**Acceptance:** 
- Employee navigation reaches all four Employee screens.
- No unsafe type casts; models are used correctly.
- Successful backend submissions (returning PENDING_* status) display as success to the user.
- Approval buttons appear for requests with correct pending statuses.
- All screens render with populated data; no crashes; loading/error states work.

---

### FR5 — Restore Phase 5 Test Coverage (B4)

**Current defect:** Phase 5 test coverage is incomplete:
- Phase 5 SQL tests (phase5_rls_and_operations.sql) are largely NOTICE/comment placeholders, not executable assertions.
- Phase 5 Flutter tests are disabled (`.disabled` and `.disabled2` extensions) or deleted (tracked `phase5_integration_test.dart` removed).
- Previous claims of "20/25 passing Phase 5 tests" cannot be verified against the current checkout.
- Financial/security workflows (RLS isolation, duplicate prevention, Manager scope, audit immutability) are unexecuted.

**What must be fixed:**
1. Replace placeholder NOTICE/COMMENT lines in `supabase/tests/phase5_rls_and_operations.sql` with executable SQL assertions (IF statements, RAISE statements, actual SELECT results).
2. Restore meaningful tests for:
   - Advance request creation and validation
   - Advance approval, rejection, reversal
   - Loan application and approval
   - Unauthorized disbursement rejection
   - Manager-scope restrictions (Manager can approve only within assigned company/branch)
   - Cross-company isolation (data from one company inaccessible to another)
   - Repayment calculations (correct deduction amounts, correct schedule reconciliation)
   - Duplicate deduction prevention (idempotent retry handling)
   - Payroll integration (deductions appear in payroll_adjustments, do not modify finalized periods)
   - Finalized payroll immutability (rejected attempts to add deductions after finalization)
   - Concurrent financial operations (race-condition prevention, balance correctness)
3. Re-enable or restore Phase 5 Flutter tests (remove `.disabled` extensions, restore deleted tests).
4. Implement new Flutter tests for:
   - Employee navigation to all six screens
   - Admin/Manager/Employee role-based visibility
   - Request/approval/rejection/disbursement workflows
   - Error handling and validation feedback
   - Loading and empty states
   - Data rendering without crashes
5. Verify all tests execute and pass locally (not skipped, not commented out).

**Files to modify/restore:**
- `supabase/tests/phase5_rls_and_operations.sql` (convert comments to assertions)
- `apps/mobile/test/phase5_*.dart` (re-enable `.disabled` files, restore deleted tests)
- `apps/mobile/integration_test/phase5_*.dart` (restore workflow tests)

**Acceptance:**
- All Phase 5 SQL tests execute without SKIP or TODO.
- SQL tests assert correct behavior (not just NOTICE output).
- All Phase 5 Flutter tests are enabled and passing (no `.disabled` extension).
- Test count increases from zero active tests to N (target ≥15 meaningful tests per FR5 scope).
- `flutter test` output shows all tests passing, not skipped.

---

## Non-Functional Requirements

### NFR1 — Backward Compatibility

All Phase 5 repairs must preserve compatibility with Phases 1–4:
- No existing migrations modified (only Phase 5 migrations can change).
- No existing tables/columns removed or renamed.
- No existing RLS policies modified.
- Existing tests (89 Flutter tests, 22 SQL concurrency scenarios) must still pass.

**Verification:** Run `flutter test` and `npm.cmd --prefix scripts/db run test:native` after all repairs; confirm no regressions.

---

### NFR2 — Local Verification Before Remote Deployment

No Phase 5 migration or code change is acceptable for remote deployment unless it has been tested locally:
- All SQL changes must execute and pass assertions in an isolated PostgreSQL environment.
- All Flutter changes must pass `flutter analyze` and `flutter test`.
- All Dart models must compile; no runtime errors.
- Phase 5 screens must render without crashes (emulator or test).

**Verification:** Provide evidence from isolated test environment and Flutter test runner.

---

### NFR3 — Hosted Environment Untouched

This repair work must not modify the hosted Supabase project (ejcfjqxjogcnuwygrmds):
- No `db push` or remote migration deployment.
- No hosted RLS policy changes.
- No hosted data modification.
- No Edge Function updates.
- Hosted environment read-only until all repairs verified and authorized.

---

### NFR4 — Uncommitted Changes Preserved

All existing uncommitted changes in the working tree must be retained:
- No `git reset --hard`, `git stash`, or `git checkout -- .`
- Three modified migrations (009, 011, 014) with existing SQL edits stay as-is.
- Modified Supabase configuration and test fixtures retained.
- Deleted tracked Phase 5 test replaced with new code (not restored from HEAD).
- Validation artifacts (migration SHA256, test logs) preserved.

---

## Acceptance Criteria

### AC1 — All Five Blockers Resolved

1. **B1 (Repayment RPC Schema):** Both `record_advance_repayment_in_payroll` and `record_loan_repayment_in_payroll` insert successfully into actual `payroll_adjustments` columns (no `amount`/`description` errors); test confirms deduction appears in payroll.

2. **B2 (Authorization):** All privileged RPCs bind actor to `auth.uid()`; test confirms unauthorized actor IDs are rejected; test confirms cross-company access is impossible.

3. **B3 (Finalized Payroll):** Test confirms finalized period rejects repayment insert; test confirms balance validation prevents overspend; test confirms loan repayment updates ledger.

4. **B4 (Flutter UI):** Employee navigation reaches all four employee screens; successful backend submissions display as success; approval buttons appear for correct statuses; no type-cast crashes.

5. **B5 (Test Coverage):** At least 15 meaningful Phase 5 tests are active and passing in `flutter test` and isolated SQL environment; no `.disabled` extensions.

---

### AC2 — Verification Evidence

Provide:
1. Modified migration files (SQL diffs highlighting B1–B3 fixes).
2. Repaired Flutter files (source diffs highlighting B4 fixes).
3. Restored/new test files (Phase 5 tests, all enabled).
4. Local test execution logs showing:
   - `flutter analyze` exit code 0
   - `flutter test` with Phase 5 tests passing
   - Isolated SQL test run with Phase 5 assertions passing
5. No compilation errors; no runtime exceptions in test output.

---

### AC3 — Backward Compatibility Verified

1. `flutter test` output shows all 89 existing tests still passing.
2. SQL regression suite shows all 22 existing concurrency scenarios still passing.
3. No new warnings or errors introduced to `flutter analyze`.

---

### AC4 — Exact File Paths and Changes Documented

Provide a repair completion report (PHASE5_REPAIR_COMPLETION_REPORT.md) containing:
- Exact file paths modified
- SQL changes (before/after for each RPC)
- Dart changes (before/after for each screen/service)
- Test changes (new tests added, old tests restored)
- Local verification evidence (logs, screenshots)
- Explanation of how each change addresses the corresponding blocker

---

## Out of Scope

The following are **NOT** part of this repair and will be handled separately:

1. **Hosted Phase 5 Deployment:** Applying eight Phase 5 migrations to the hosted Supabase project (ejcfjqxjogcnuwygrmds). This requires a fresh deployment safety review after all repairs pass locally.

2. **Backup/Recovery Gate:** Creating a fresh pre-deployment PostgreSQL backup, verifying checksums, and rehearsing restoration. This was deferred after the safety gate failed; it will be executed as part of the hosted deployment gate.

3. **Android Emulator UAT:** Running the Flutter app on a real Android emulator, logging in with test accounts, and manually exercising the financial workflows. This will be done after repairs verify locally.

4. **Financial End-to-End UAT with Synthetic Data:** Creating test employees, companies, and financial records; executing approval/disbursement workflows; and verifying bank transfer integration. This requires separate authorization and will use isolated staging fixtures.

5. **Phase 6 Development:** Any new features, additional migrations, or design changes beyond the five critical repairs.

6. **Production Data Migration or Cleanup:** No production financial records will be altered, restored, or deleted.

---

## Assumptions

1. **Local Test Environment Available:** PostgreSQL 17.11 (or similar) is available via Docker or native install for running isolated SQL tests (as demonstrated in prior runs).

2. **Flutter Environment Ready:** `flutter analyze` and `flutter test` commands work without additional setup.

3. **Existing Project Structure Intact:** All eight Phase 5 migrations, six screens, two services, and two models are present and can be edited.

4. **Git History Preserved:** Working tree has uncommitted changes that must be kept; no forced resets.

5. **Test Data Available:** Synthetic test companies, employees, and payroll records exist in the isolated PostgreSQL environment (or will be created as part of test setup).

6. **No External Dependencies Added:** Repairs use only existing Dart packages, SQL functions, and PostgreSQL 17 features; no new npm packages or Flutter dependencies.

---

## Success Definition

Phase 5 critical repairs are complete when:

1. All five blockers (B1–B5) are fixed in source code.
2. All fixes are verified locally (SQL assertions pass, Flutter tests pass, no regressions).
3. Changes are documented with exact file paths, SQL diffs, and Dart diffs.
4. A comprehensive repair completion report (PHASE5_REPAIR_COMPLETION_REPORT.md) is delivered.
5. Working tree uncommitted changes are preserved.
6. The implementation is ready for the next gate (hosted deployment safety review).

---

## References

- **PHASE5_HOSTED_DEPLOYMENT_REPORT.md** — Blocker definitions (B1–B5), validation results, and state recovery
- **PHASE5_ANDROID_SMOKE_TEST_REPORT.md** — Flutter defect findings (B5 details)
- **PHASE5_FINAL_QUALITY_REPORT.md** — Historical test claims (later superseded by deployment gate)
- **TASKS.md** — Project status and delivery history
- **Repo root:** d:\pagar_book_clone

---

**Document Status:** Ready for Design Phase  
**Next Step:** Author detailed design document addressing all five blockers with concrete implementation steps.

# Phase 5 Critical Repairs — Design Revision Handoff

**Revision Date:** 24 November 2026  
**Status:** ✅ COMPLETE & READY FOR IMPLEMENTATION  

---

## What This Handoff Contains

This directory now contains a complete, implementation-ready technical design that addresses all 5 findings from the initial design review:

### Artifacts

1. **02-design.md** (56.7 KB)
   - Revised technical design addressing all 5 design review findings
   - 14 major sections covering B1–B5 blockers
   - Concrete SQL code (full RPC functions before/after)
   - Concrete Dart code (screen changes, route fixes, type safety)
   - Test restoration plans with file locations and test scaffolds
   - Implementation order, edge cases, backward compatibility checks
   - **Status:** ✅ READY FOR IMPLEMENTATION

2. **DESIGN_REVISION_SUMMARY.md** (7 KB)
   - Executive summary of all 5 findings and their resolutions
   - Quick reference table showing what was fixed, where, and how
   - 3-phase implementation plan with verification steps
   - **Status:** ✅ READY FOR HANDOFF

3. **design-review.json** (existing, from prior review)
   - Original design review with all 5 findings documented
   - Each finding now has a resolution in the revised design

---

## Key Design Decisions (Locked)

### Authorization (B2)
- ✅ Remove p_actor_id parameters from repayment RPCs
- ✅ Extract actor from auth.uid() directly in SECURITY DEFINER functions
- ✅ Validate company_memberships.role='admin' in every privileged RPC

### Schema Alignment (B1)
- ✅ Use source_advance_id column for advance repayments (not generic source_item_id)
- ✅ Use source_loan_id column for loan repayments
- ✅ Use quantity=1, unit_rate=amount pattern for payroll_adjustments (preserves existing schema)

### Atomicity & Immutability (B3)
- ✅ Advance repayment: INSERT payroll_adjustments + INSERT advance_repayments in same transaction
- ✅ Loan repayment: INSERT payroll_adjustments + INSERT loan_repayments in same transaction
- ✅ Reject finalized periods; validate date range; check balance before deduction

### Flutter Contracts (B4)
- ✅ Remove unsafe List<dynamic> casts; use typed List<AdvanceRequest>, List<LoanApplication>
- ✅ Accept PENDING_MANAGER_REVIEW and PENDING_ADMIN_APPROVAL as success statuses
- ✅ Update navigation routing: Employee → /my-advances, /my-loans; Admin → /advances, /loans
- ✅ Fix approval button logic to check for correct pending statuses

### Test Coverage (B5)
- ✅ Replace SQL NOTICE placeholders with executable assertions
- ✅ Enable disabled Flutter tests (remove .disabled extensions)
- ✅ Create new tests for navigation, status handling, type safety

---

## Files to Modify (Phase 1–3)

### Phase 1: SQL (B1, B2, B3)
```
supabase/migrations/202611200015_phase5_fixes.sql
  - record_advance_repayment_in_payroll() — FULL FUNCTION REPLACEMENT
  - record_loan_repayment_in_payroll() — FULL FUNCTION REPLACEMENT
```

### Phase 2: Flutter (B4)
```
apps/mobile/lib/app/settings_screen.dart
  - Navigation routing fix

apps/mobile/lib/app/workforce_app.dart
  - Route registration verification

apps/mobile/lib/features/advances/presentation/my_advances_screen.dart
  - Type cast removal

apps/mobile/lib/features/advances/presentation/request_advance_screen.dart
  - Status check fix

apps/mobile/lib/features/advances/presentation/advances_list_screen.dart
  - Approval button logic fix

apps/mobile/lib/features/loans/presentation/my_loans_screen.dart
  - Type cast removal

apps/mobile/lib/features/loans/presentation/apply_loan_screen.dart
  - Status check fix

apps/mobile/lib/features/loans/presentation/loans_list_screen.dart
  - Approval button logic fix
```

### Phase 3: Tests (B5)
```
supabase/tests/phase5_rls_and_operations.sql
  - Replace placeholders with executable assertions

apps/mobile/test/phase5_integration_test.dart.disabled
  - Rename to phase5_integration_test.dart

apps/mobile/test/phase5_loans_screen_test.dart.disabled
  - Rename to phase5_loans_screen_test.dart

[CREATE NEW]
apps/mobile/test/phase5_navigation_test.dart
apps/mobile/test/phase5_status_handling_test.dart
apps/mobile/test/phase5_type_safety_test.dart
```

---

## Verification Checkpoints

### After Phase 1 (SQL)
```bash
npm.cmd --prefix scripts/db run test:native
# Expected: All tests pass, including B1–B3 specific assertions
```

### After Phase 2 (Flutter)
```bash
cd apps/mobile
flutter analyze
flutter test --no-test-assets
# Expected: 0 errors, 0 warnings, all tests pass
```

### After Phase 3 (Tests)
```bash
cd apps/mobile
flutter test --no-test-assets
# Expected: 89 existing tests + 15+ Phase 5 tests = 104+ tests passing

npm.cmd --prefix scripts/db run test:native
# Expected: All SQL assertions pass
```

---

## Implementation Guidance

1. **Read the design first:** Start with 02-design.md, sections "Executive Summary" and "Design Review Loop-Back: Findings Resolution" to understand the scope.

2. **Follow the implementation order:** Phase 1 (SQL) → Phase 2 (Flutter) → Phase 3 (Tests). Each phase is independently verifiable.

3. **Code is concrete:** The design includes full before/after function bodies, exact line numbers, and file paths. Copy/paste with minimal adaptation.

4. **Verification is built-in:** Each phase has an `npm.cmd` or `flutter` command that proves correctness. Run before proceeding to the next phase.

5. **No additional design decisions needed:** Every architectural choice is documented in 02-design.md. If you encounter ambiguity, it's answered there.

6. **Preserve working tree:** Do not reset, stash, or discard existing uncommitted changes. All changes should be additive to the existing work.

---

## What's NOT Included (Out of Scope)

- ❌ Hosted Supabase deployment (Phase 5 migrations remain local-only)
- ❌ Production backup/recovery gate (deferred until all repairs verified)
- ❌ Android emulator UAT (done after repairs verify locally)
- ❌ Financial E2E testing with synthetic data (separate authorization required)
- ❌ Phase 6 development

---

## Success Criteria

✅ All five blockers (B1–B5) fixed in source code  
✅ All fixes verified locally (SQL tests, Flutter tests, static analysis)  
✅ 89 existing tests still pass (no regressions)  
✅ 15+ new Phase 5 tests active and passing  
✅ All changes documented with file paths, SQL diffs, Dart diffs  
✅ Working tree uncommitted changes preserved  

---

**Next Step:** Begin Phase 1 implementation. All design decisions are locked. All code is concrete. Proceed with confidence.

**Design Status:** ✅ **COMPLETE & READY**  
**Implementation Status:** ⏳ **AWAITING HANDOFF**

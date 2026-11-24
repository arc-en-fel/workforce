# Phase 5 Critical Repairs — Design Package

**Status:** ✅ Design revision complete. All findings resolved. Ready for implementation.

---

## Quick Start

**You are here:** Design phase completed.  
**Next step:** Implementation phase.

### For Implementation Team

1. **Read this:** START HERE with this README
2. **Understand scope:** Read `02-design.md` sections:
   - "Executive Summary" (overview)
   - "Design Review Loop-Back: Findings Resolution" (what was fixed)
3. **Get implementation guidance:** Read `DESIGN_HANDOFF.md` for 3-phase plan
4. **Implement Phase 1 (SQL):** Copy code from `02-design.md` section "SQL Changes: `record_advance_repayment_in_payroll` — Full Function"
5. **Verify Phase 1:** Run `npm.cmd --prefix scripts/db run test:native`
6. **Implement Phase 2 (Flutter):** Copy Dart changes from `02-design.md` section "Flutter Data Contracts and Status Handling (B4)"
7. **Verify Phase 2:** Run `flutter analyze` and `flutter test`
8. **Implement Phase 3 (Tests):** Enable tests and add new tests per `02-design.md` section "Test Coverage Restoration (B5)"
9. **Verify Phase 3:** Run `flutter test` again (all Phase 5 tests now passing)

---

## Document Purpose

| Document | Purpose | Audience |
|----------|---------|----------|
| **02-design.md** | Complete technical design with concrete code | Implementation team |
| **DESIGN_HANDOFF.md** | 3-phase implementation plan + verification | Tech lead / Implementation team |
| **DESIGN_COMPLETENESS_INDEX.md** | Proof that all requirements/findings are addressed | QA / Design review |
| **DESIGN_REVISION_SUMMARY.md** | Executive summary of findings & resolutions | Stakeholders / Decision makers |
| **03-design-review.md** | Initial design review feedback (all items now resolved) | Context / Reference |
| **01-requirements.md** | Original requirements document | Context / Reference |

---

## Five Blockers Being Fixed

### B1: Repayment RPC Database Mismatch
**Problem:** RPCs use wrong payroll_adjustments columns (source_item_id instead of source_advance_id/source_loan_id)  
**Fix:** Update column references in both repayment RPCs  
**Location:** 02-design.md → "SQL Changes: Repayment RPCs"

### B2: Authorization Not Bound to auth.uid()
**Problem:** Privileged RPCs accept p_actor_id parameter without validation  
**Fix:** Remove p_actor_id; extract actor from auth.uid() directly  
**Location:** 02-design.md → "Authorization Binding (B2)"

### B3: Finalized Payroll Protection Incomplete
**Problem:** No date validation; loan ledger not inserted  
**Fix:** Add date check; add missing loan_repayments INSERT  
**Location:** 02-design.md → "Finalized Payroll Protection (B3)"

### B4: Flutter UI Type Mismatches & Missing Navigation
**Problem:** Unsafe type casts; wrong status checks; incomplete navigation  
**Fix:** Remove casts; fix status checks; complete navigation routing  
**Location:** 02-design.md → "Flutter Data Contracts (B4)"

### B5: Test Coverage Placeholder/Disabled
**Problem:** SQL tests are NOTICEs; Flutter tests disabled  
**Fix:** Replace with executable assertions; enable .disabled tests  
**Location:** 02-design.md → "Test Coverage Restoration (B5)"

---

## Implementation Phases

### Phase 1: SQL Fixes (B1, B2, B3)
**File:** `supabase/migrations/202611200015_phase5_fixes.sql`  
**Changes:** Replace two RPC functions with updated versions  
**Verification:** `npm.cmd --prefix scripts/db run test:native` (all tests pass)

### Phase 2: Flutter UI Fixes (B4)
**Files:** 8 Dart files (settings_screen, my_advances_screen, request_advance_screen, etc.)  
**Changes:** Navigation routing, type casts, status checks, button logic  
**Verification:** `flutter analyze` clean; `flutter test` all pass

### Phase 3: Test Restoration (B5)
**Files:** SQL test file + Flutter test files  
**Changes:** Replace NOTICE placeholders with assertions; enable .disabled files; create new tests  
**Verification:** `flutter test` shows 15+ new Phase 5 tests passing

---

## Key Design Decisions (Locked)

✅ **Quantity=1, Unit_Rate=Amount:** Payroll deductions represented as (qty 1, rate=amount) to fit existing schema  
✅ **Source columns:** Use source_advance_id or source_loan_id (not generic source_item_id)  
✅ **Auth binding:** Extract admin from auth.uid() directly; no p_actor_id parameter  
✅ **Atomic ledger:** Payroll_adjustments + ledger INSERT in same transaction  
✅ **Type safety:** Remove List<dynamic> casts; use typed List<AdvanceRequest>, List<LoanApplication>  
✅ **Status checks:** Accept PENDING_MANAGER_REVIEW and PENDING_ADMIN_APPROVAL as success  

---

## Verification Checklist

- [ ] Phase 1 SQL: `npm.cmd --prefix scripts/db run test:native` passes
- [ ] Phase 1 SQL: No compilation errors
- [ ] Phase 2 Flutter: `flutter analyze` exit code 0
- [ ] Phase 2 Flutter: Manual testing of navigation works
- [ ] Phase 3 Tests: `flutter test` shows 89 existing + 15+ new tests passing
- [ ] All phases: No git reset, stash, or discard of uncommitted changes
- [ ] Final: All 7 artifacts (this README + 6 design docs) reviewed

---

## Common Questions

**Q: Can I skip Phase 1 and do Phase 2 first?**  
A: No. Phase 2 (Flutter) depends on Phase 1 (SQL) RPC changes. Do phases in order: 1 → 2 → 3.

**Q: What if a test fails in Phase 1?**  
A: Check the error message against the SQL code in 02-design.md. All code is provided; debugging is typically a syntax or column name typo.

**Q: Do I need to understand the entire design before starting?**  
A: No. Read the DESIGN_HANDOFF.md for guidance on what to do in each phase. All code is in 02-design.md. Use as reference as you implement.

**Q: What about the hosted Supabase project?**  
A: Leave it untouched. All work is local-only. No `db push` or remote changes during repairs.

**Q: Do I need to understand why each change was made?**  
A: The "Design Review Loop-Back: Findings Resolution" section in 02-design.md explains why each finding required a fix. Read it for context.

---

## File Locations

**Project root:** `d:\pagar_book_clone`  
**Design package:** `d:\pagar_book_clone\.agents\pipeline\2026-11-24_19-49-51\`

### Key files to modify (from design)

**SQL:**
- `d:\pagar_book_clone\supabase\migrations\202611200015_phase5_fixes.sql`

**Flutter:**
- `d:\pagar_book_clone\apps\mobile\lib\app\settings_screen.dart`
- `d:\pagar_book_clone\apps\mobile\lib\app\workforce_app.dart`
- `d:\pagar_book_clone\apps\mobile\lib\features\advances\presentation\*.dart` (3 files)
- `d:\pagar_book_clone\apps\mobile\lib\features\loans\presentation\*.dart` (3 files)

**Tests:**
- `d:\pagar_book_clone\supabase\tests\phase5_rls_and_operations.sql`
- `d:\pagar_book_clone\apps\mobile\test\phase5_*.dart*` (5 files)

---

## Success Criteria

You are done when:
- ✅ All 5 blockers fixed in source code
- ✅ All 3 phases verified locally (SQL tests, Flutter tests, static analysis)
- ✅ No regressions (89 existing Flutter + 22 SQL concurrency tests still pass)
- ✅ 15+ new Phase 5 tests active and passing
- ✅ PHASE5_REPAIR_COMPLETION_REPORT.md documenting all changes

---

## Questions or Blockers?

Refer to the relevant section of 02-design.md:
- **SQL questions:** → "SQL Changes" sections
- **Flutter questions:** → "Dart Changes" sections
- **Test questions:** → "Test Coverage Restoration (B5)"
- **Authorization questions:** → "Authorization Binding (B2)"
- **Edge cases:** → "Edge Cases and Considerations"

---

**Status:** ✅ Design complete. Implementation ready. Good luck! 🚀

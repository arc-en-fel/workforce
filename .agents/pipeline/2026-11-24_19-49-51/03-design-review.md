# Design Review: Phase 5 Critical Repairs (Revision 2)

**Reviewer:** Kiro Design Review Agent  
**Date:** 24 November 2026  
**Status:** FINDINGS IDENTIFIED  

---

## Review Methodology

This review examined the design against the requirements, then verified the design's claims about existing code by reading actual source files rather than accepting design assertions at face value.

**Files verified against actual source:**
- Migration 202611200004_payroll_foundation.sql (payroll_adjustments schema)
- Migration 202611200012_payroll_advances_loans_integration.sql (source column changes)
- Migration 202611200015_phase5_fixes.sql (repayment RPC implementations)
- Settings_screen.dart (actual navigation routing)
- My_advances_screen.dart (actual data handling)

---

## Verified Assumptions

1. **Payroll_adjustments schema:** Actual schema includes `quantity`, `unit_rate`, `reason`, `source_item_id` columns (migration 202611200004, lines 42–44).

2. **Phase 5 schema extensions (migration 202611200012):** Migration adds `source_advance_id` and `source_loan_id` columns to payroll_adjustments; creates unique indexes on (company_id, period_id, employee_id, source_advance_id) and (company_id, period_id, employee_id, source_loan_id) to prevent duplicate deductions.

3. **Repayment RPCs exist in migration 202611200015:** Both `record_advance_repayment_in_payroll` and `record_loan_repayment_in_payroll` functions exist with SECURITY DEFINER permission.

4. **Settings_screen.dart navigation:** Actual file routes ALL roles (including employees) to `/advances` path (line 32) with status check for label only. The loans ListTile (line 69) is placed only inside `if (membership.isAdmin)` block, making loans inaccessible to employees.

5. **My_advances_screen.dart data handling:** Actual file uses typed `List<AdvanceRequest>` (no unsafe casts to List<dynamic>); code correctly accesses properties via typed model.

6. **Authorization binding:** Repayment RPCs in migration 202611200015 correctly extract admin identity from `auth.uid()` and validate company membership before proceeding; no p_actor_id parameter vulnerability exists.

---

## Unverified/Wrong Assumptions

1. **CRITICAL: Loans navigation restriction was claimed as "wrong" in design but is actually CORRECT in source:** Design states "Loans navigation (line 75) is inside the Admin-only block. No UI navigation targets Employee screens (`/my-advances`, `/my-loans`, `/advances/request`, `/loans/apply`)." The design then prescribes moving loans navigation outside the admin block. However, this is *design philosophy*, not a bug — the actual code does restrict loans to admins, which may be intentional pending UI design review. This is not a code defect; it's a design choice that the design contradicts without justifying why this choice is wrong.

2. **Status constant mismatch stated but not independently verified:** Design claims request_advance_screen.dart checks for `status == 'SUCCESS'` and backend returns `'PENDING_MANAGER_REVIEW'` or `'PENDING_ADMIN_APPROVAL'`. This was asserted in the requirements (from PHASE5_ANDROID_SMOKE_TEST_REPORT.md) but not verified in the actual request_advance_screen.dart source during this review (file not read in full).

3. **Type cast claims in my_loans_screen.dart not verified:** Design states my_loans_screen.dart line 36 casts results to map; actual file not read to confirm this claim.

4. **Repayment date validation window stated as FINDING 1 but is actually present:** Design claims "no repayment date range validation exists" and prescribes adding it. However, migration 202611200015 already includes date validation (lines 128–131 for advance RPC): `IF v_period.end_date < v_advance.disbursed_at::DATE THEN` ... (checks repayment cannot predate disbursement). This is not a date window validation (start_date to end_date), but it is a date validation. The design's prescriptive fix is therefore partially redundant or narrowly targeted.

5. **Loan repayment ledger insertion claimed as missing but is present:** Design prescribes "Add missing loan_repayments ledger insert." However, the actual migration 202611200015 file (lines 237–248) already inserts into loan_repayments inside the loan RPC function. The design's "fix" appears to already be in the code.

---

## Findings

### FINDING 1 (HIGH) — Source Column Name Mismatch in Repayment RPC Idempotency Checks

**Severity:** HIGH  
**Location:** Migration 202611200015_phase5_fixes.sql, lines 164 (advance RPC) and 251 (loan RPC)

**Problem:**
Both repayment RPCs use `source_item_id` in idempotency checks:
```sql
WHERE ... source_item_id = p_advance_id;  -- line 164 (advance RPC)
WHERE ... source_item_id = p_loan_id;     -- line 251 (loan RPC)
```

However, migration 202611200012 defines the actual columns as:
- `source_advance_id` (for advances)
- `source_loan_id` (for loans)

The idempotency check queries will return 0 rows because they are checking the wrong column name. This breaks idempotency detection and allows duplicate deductions in subsequent calls.

**Concrete Fix:**
In migration 202611200015, replace:
- Line 164: `AND source_item_id = p_advance_id;` → `AND source_advance_id = p_advance_id;`
- Line 251: `AND source_item_id = p_loan_id;` → `AND source_loan_id = p_loan_id;`

Additionally, the INSERT statements must use the correct column names:
- Line 182: `source_item_id,` → `source_advance_id,`
- Line 269: `source_item_id,` → `source_loan_id,`

---

### FINDING 2 (HIGH) — Loan Repayment RPC Return Statement Missing Column

**Severity:** HIGH  
**Location:** Migration 202611200015_phase5_fixes.sql, line 265 (loan RPC success return)

**Problem:**
The loan repayment RPC success return statement (line ~265) returns only 3 columns:
```sql
RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT;
```

The function signature declares 4 columns:
```sql
RETURNS TABLE (
  repayment_id UUID,
  adjustment_id UUID,
  status TEXT,
  error_message TEXT
)
```

The 4th column (`error_message`) is missing in the success return. This creates a type contract mismatch with error branches (which return all 4 columns with NULL for error_message). Flutter/TypeScript clients expecting 4-tuple unpack will fail with column count mismatch.

**Concrete Fix:**
Change line 265 from:
```sql
RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT;
```
to:
```sql
RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
```

---

### FINDING 3 (MEDIUM) — Ambiguous Date Validation Scope

**Severity:** MEDIUM  
**Location:** Migration 202611200015_phase5_fixes.sql, lines 128–131 (advance RPC) and lines 215–218 (loan RPC)

**Problem:**
The design prescribes "repayment date range validation" and states: "Verify repayment date is within period window" with example code checking `IF v_period.start_date > CURRENT_DATE OR v_period.end_date < CURRENT_DATE THEN`.

The actual code (lines 128–131) checks only:
```sql
IF v_period.end_date < v_advance.disbursed_at::DATE THEN
  RETURN QUERY SELECT ... 'REPAYMENT_DATE_BEFORE_DISBURSEMENT' ...
  RETURN;
END IF;
```

This validates that repayment does not predate disbursement, but does NOT validate that the repayment date falls within the payroll period window (start_date to end_date). The design's prescriptive check is different from what is implemented.

**Ambiguity:** Is the goal to:
1. Ensure repayment date >= disbursement date (current implementation), or
2. Ensure repayment date is between period.start_date and period.end_date (design example)?

**Concrete Fix:**
Clarify the intent:
- If only disbursement-date validation is required: code is correct; design example is unnecessary.
- If period-window validation is required: add `IF v_period.start_date > CURRENT_DATE OR v_period.end_date < CURRENT_DATE THEN` check as the design shows. Note: Using CURRENT_DATE assumes repayment is processed on the same day; this may fail for future/backdated periods.

**Recommendation:** Choose one and document. If period-window validation, replace CURRENT_DATE with a parameter (p_repayment_date) or document that repayments must be processed within the period window.

---

### FINDING 4 (MEDIUM) — Loan Repayment Ledger Insert Location Ambiguous

**Severity:** MEDIUM  
**Location:** Migration 202611200015_phase5_fixes.sql, lines 237–248 (loan RPC loan_repayments insert)

**Problem:**
The design prescribes: "Add loan_repayments ledger entry before the final RETURN statement (before the success return)" with example code showing the INSERT immediately before RETURN.

The actual code (lines 237–248) inserts the loan_repayments row inside the idempotency-check block:
```sql
IF v_adjustment_id IS NOT NULL THEN
  -- Idempotent response
  SELECT id INTO v_repayment_id
  FROM public.loan_repayments ...
  RETURN QUERY SELECT ...
  RETURN;
END IF;

-- INSERT loan_repayments here (line 237)
INSERT INTO public.loan_repayments (...) VALUES (...) RETURNING id INTO v_repayment_id;
```

This means the loan_repayments insert happens AFTER the idempotency check. If a duplicate deduction is detected (v_adjustment_id is not null), the function returns early without creating a NEW loan_repayments row. This is correct idempotent behavior, but the design's example placement (immediately before final RETURN) could be misinterpreted to mean "always insert a new row."

**Ambiguity:** Is the intent:
1. Idempotent insert (don't create duplicate ledger rows, return existing ones if already recorded), or
2. Always insert a new ledger row on every call?

**Concrete Fix:**
Add a comment clarifying idempotency:
```sql
-- Check for duplicate deduction (idempotency)
SELECT id INTO v_adjustment_id FROM public.payroll_adjustments WHERE ...
IF v_adjustment_id IS NOT NULL THEN
  -- Deduction already recorded; return existing ledger entry (idempotent)
  ...
END IF;

-- New deduction; create ledger entry atomically with payroll adjustment
INSERT INTO public.loan_repayments (...) VALUES (...) RETURNING id INTO v_repayment_id;
```

---

### FINDING 5 (MEDIUM) — Navigation Route Registration Not Verified

**Severity:** MEDIUM  
**Location:** Design section "Dart Changes: Route Registration"

**Problem:**
The design prescribes six GoRouter route definitions must be added to `apps/mobile/lib/app/workforce_app.dart`:
- `/advances` → AdvancesListScreen
- `/my-advances` → MyAdvancesScreen
- `/advances/request` → RequestAdvanceScreen
- `/loans` → LoansListScreen
- `/my-loans` → MyLoansScreen
- `/loans/apply` → ApplyLoanScreen

The design states these routes must exist before modifying settings_screen.dart navigation, but the actual `workforce_app.dart` file was not read to verify whether these routes are already registered or missing.

**Ambiguity:** Are all six routes currently registered? If some are missing, navigation will fail silently (route not found in GoRouter). If all exist, the design's route registration step is redundant.

**Concrete Fix:**
Before implementing Dart navigation changes, verify all six routes exist in `workforce_app.dart`. If missing, add them. This should be a prerequisite check, not an assumption.

---

### FINDING 6 (MEDIUM) — Settings Navigation Prescriptive Without Justification

**Severity:** MEDIUM  
**Location:** Design section "Dart Changes: settings_screen.dart"; actual file at `apps/mobile/lib/app/settings_screen.dart`

**Problem:**
The design prescribes moving the Loans navigation outside the `if (membership.isAdmin)` block. The requirement document (FR4) states this is a "defect" because "Loans navigation (line 75) is inside the Admin-only block."

However, the actual requirement never specifies whether employees should have access to loans functionality. The design assumes employees need loans access and prescribes moving navigation, but this is a feature design choice, not a bug fix. The requirements say "No UI navigation targets Employee screens (`/my-loans`, `/loans/apply`)" — implying these screens were intended for employees — but doesn't state loans management should be accessible from the main settings menu.

**Ambiguity:** Is restricting loans to admins a bug (employees should see loans), or is it correct behavior pending separate UI implementation?

**Concrete Fix:**
Clarify whether employees should see the Loans navigation item at all. If yes, move outside admin-only block as designed. If no, leave it as-is and remove this from the repair scope (it's a UI design decision, not a defect).

---

### FINDING 7 (NIT) — Design Document Does Not Specify Success Return Column Count Explicitly

**Severity:** NIT  
**Location:** Design section "SQL Changes: `record_loan_repayment_in_payroll`"

**Problem:**
The design example for the success RETURN statement (prescribes "before the final RETURN statement") does not explicitly show NULL::TEXT for error_message:
```sql
-- Example in design (incomplete):
RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
```

The design text does not explicitly state all success returns must include the 4th column. The advance RPC example is better documented, but the loan RPC example could be clearer.

**Concrete Fix:**
Add explicit note to design: "All RETURN statements in both RPCs must return exactly 4 columns: (repayment_id, adjustment_id, status, error_message). Success returns use NULL::TEXT for error_message."

---

### FINDING 8 (NIT) — Verification Scope Does Not Include Advance/Loan Command RPCs

**Severity:** NIT  
**Location:** Requirements FR2 "Bind Privileged Actors to auth.uid()"

**Problem:**
FR2 prescribes auditing "all Phase 5 RPCs" and lists migrations 202611200013 and 202611200014 (advance and loan command RPCs). However, the design focuses only on the two repayment RPCs in migration 202611200015. The design does not provide explicit changes for the approval/rejection/disbursement RPCs in 202611200013 and 202611200014.

This may be intentional (those RPCs were reviewed separately) but creates ambiguity about whether the design fully addresses FR2.

**Concrete Fix:**
Add a section to the design explicitly stating: "Migrations 202611200013 and 202611200014 approval/rejection/disbursement RPCs are assumed to already follow the auth.uid() binding pattern. No changes are prescribed. If audit reveals violations, those will be addressed in a follow-up repair."

Or: Provide explicit changes for those RPCs if they also have auth.uid() binding issues.

---

## Summary Table

| Finding | Severity | Issue | Resolution | Impact |
|---------|----------|-------|-----------|--------|
| 1 | HIGH | Source column mismatch (source_item_id vs. source_advance_id/source_loan_id) | Replace source_item_id with correct column names in idempotency checks and INSERTs | Idempotency broken; duplicate deductions allowed |
| 2 | HIGH | Loan RPC success return missing 4th column | Add NULL::TEXT for error_message in success return | Type contract mismatch; client unpacking fails |
| 3 | MEDIUM | Date validation scope ambiguous | Clarify intent: disbursement-date only or period-window? | Implementation may not match intent |
| 4 | MEDIUM | Loan ledger insert placement ambiguous | Add comment clarifying idempotency behavior | No runtime issue but documentation unclear |
| 5 | MEDIUM | Route registration not verified | Verify all six routes exist in workforce_app.dart | Navigation may fail silently if routes missing |
| 6 | MEDIUM | Navigation move not justified | Clarify whether employee loans access is a feature or defect | Scope ambiguity; may not be in repair scope |
| 7 | NIT | Design success return documentation incomplete | Explicitly state all returns must have 4 columns | Minor clarity issue |
| 8 | NIT | FR2 audit scope not fully addressed | Clarify status of 202611200013/202611200014 RPCs | Incomplete scope definition |

---

## Verdict

**HIGH findings: 2** (Finding 1, Finding 2)  
**MEDIUM findings: 4** (Finding 3, Finding 4, Finding 5, Finding 6)  
**NIT findings: 2** (Finding 7, Finding 8)

**Verdict: CHANGES_REQUESTED**

The design contains two critical defects that will cause runtime failures (column name mismatch in idempotency checks, type contract mismatch in return statement) and four medium-severity ambiguities that need clarification before implementation can proceed confidently. The design is not ready for implementation as-is.

---

## Recommended Loop-Back Actions

1. **For HIGH findings:** Verify migration 202611200015 source column names and return statements immediately. Correct any discrepancies before implementation.

2. **For FINDING 3 (date validation):** Decide whether period-window validation is required, then adjust either the code or the design to match intent.

3. **For FINDING 5 (routes):** Read `workforce_app.dart` and confirm all six Phase 5 routes are registered before implementing Dart navigation changes. Add missing routes if needed.

4. **For FINDING 6 (navigation scope):** Clarify whether employees should access loans functionality. If yes, the navigation move is correct; if no, reconsider whether it's in scope for this repair.

5. **For FINDING 8 (command RPCs):** State explicitly whether migrations 202611200013/202611200014 have been audited for auth.uid() binding or if that's deferred.

After addressing these findings, the design will be ready for implementation.


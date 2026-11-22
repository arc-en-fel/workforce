# Phase 5 Design Review: Salary Advances & Employee Loans

**Review Date:** November 21, 2026  
**Reviewer:** Kiro Design Review Agent  
**Document:** PHASE5_DESIGN.md  
**Verdict:** **CHANGES_REQUESTED** (5 HIGH, 6 MEDIUM findings)

---

## Verified Assumptions

1. ✅ **Payroll Architecture Pattern**: Existing Phase 4 uses `payroll_adjustments` table with category constraints and `source_item_id` for linking. The design correctly proposes adding `source_advance_id` and `source_loan_id` as additive columns.

2. ✅ **Ledger-Based Immutability Pattern**: Phase 3 leave management uses immutable `leave_ledger` with `kind` enum (opening, accrual, reversal, etc.) and idempotent `source_key` on leaf entries. Design mirrors this pattern appropriately.

3. ✅ **RLS Helper Functions Exist**: Verified `app_private.salary_reader(company_id, employee_id)` exists in payroll foundation (202611200004_payroll_foundation.sql). Design can extend this.

4. ✅ **Idempotent RPC Pattern**: Leave commands use `app_private.begin_command()` / `app_private.finish_command()` with idempotent key caching. Design correctly adopts this for advance/loan operations.

5. ✅ **Decimal Arithmetic in Payroll**: Existing `payroll_adjustments` uses `numeric(20,4)` for all amounts. Design specifies same precision for advances/loans.

6. ✅ **Company-Scoped RLS Model**: All payroll tables use composite FK `(company_id, id)` with company-scoped RLS policies. Design follows this pattern.

7. ✅ **Attachment Reuse Path**: `leave_attachments` table exists with company/employee scoping and bucket reference. Reuse is feasible.

8. ✅ **Flutter Feature Structure**: Verified `features/` folder contains separate `attendance/`, `leave/`, `payroll/` with `domain/`, `data/`, `presentation/` layers. Design proposes same structure for `advances/` and `loans/`.

---

## Unverified/Wrong Assumptions

### **WRONG ASSUMPTION 1: `is_manager()` Helper Exists**
- **Location:** Section 2.4 RLS Policies, "New RLS Helper Functions"
- **Finding:** Design references `app_private.is_manager(p_company uuid, p_employee uuid)` function, but this function does **not exist** in migrations.
- **Impact:** RLS policies cannot be created as written. The function definition in section 2.4 is incomplete and untested.
- **Severity:** **HIGH**

### **WRONG ASSUMPTION 2: Manager Linkage Model Unclear**
- **Location:** Section 2.4 RLS Policies, `is_manager()` function body
- **Finding:** The proposed function checks `e.manager_id = (app_private.membership(p_company)).id`, assuming each employee has a scalar `manager_id` field. This was not verified in existing `employees` table schema.
- **Question:** Does the `employees` table actually have a `manager_id` field? Is it a FK to `company_memberships`? 
- **Impact:** RLS policies may not work as intended if employee-manager relationship is stored differently (e.g., via a separate reporting relationship table).
- **Severity:** **HIGH**

### **UNVERIFIED ASSUMPTION 3: Attachment Bucket Scoping**
- **Location:** Section 2.1, Table `advance_requests`, field `attachment_id`
- **Finding:** Design assumes `leave_attachments.object_name` is globally unique (enforced by unique constraint), and file separation by company/employee is metadata-only, not bucket-level.
- **Question:** Is the `workforce-leave-documents` Supabase Storage bucket actually company-scoped? Can employees from different companies see each other's attachments if they guess the `object_name`?
- **Impact:** If not properly scoped, advances/loans attachments may leak across companies.
- **Severity:** **MEDIUM**

### **UNVERIFIED ASSUMPTION 4: Payroll Deduction Calculation Timing**
- **Location:** Section 4.1, "Query due advances" SQL
- **Finding:** Design assumes `calculate_payroll_period()` RPC (Phase 4) can be modified to insert repayment deductions. This assumes:
  - Phase 4 `calculate_payroll_period()` is already implemented and can be extended.
  - Deductions are calculated fresh each time the RPC runs (not stored as pre-approved).
- **Question:** Does Phase 4's `calculate_payroll_period()` already handle `payroll_adjustments` insertion? Can it be safely extended?
- **Severity:** **MEDIUM**

---

## Design Findings

### Finding 1: Missing Manager Approval Flow Definition
**Severity:** **HIGH**  
**Location:** Section 2.1 (`advance_requests`, `loan_applications`); Section 5.1, RPCs; Section 3.1 UI  

**Problem:** 
The design includes optional manager approval (controlled by policy flags), but the state machine and RPC contract are incomplete:

1. When `require_manager_approval=true`, what is `current_step` after employee submission?
   - Design says "step 1: employee, 2: manager review, 3: admin approval"
   - Is step 2 mandatory or can admin skip it?

2. RPCs `approve_advance_request()` and `reject_advance_request()` don't distinguish between manager and admin actions.
   - Both take `p_reason` but no `p_actor_role` parameter.
   - How does the RPC know if the caller is a manager or admin?
   - The validation "current_step < 3" is insufficient; step 2 approval must be recorded before admin approval is allowed.

3. `reject_advance_request()` says "Caller: Admin only (or Manager if current_step=2)" but the RPC signature doesn't enforce this.

**Fix:**
```sql
-- Separate RPCs or unified with role check:
CREATE FUNCTION approve_advance_as_manager(
  p_company_id UUID, 
  p_advance_id UUID, 
  p_recommendation TEXT,  -- 'approve' | 'reject' | 'defer'
  p_reason TEXT,
  p_key UUID
) RETURNS JSONB AS $$ 
  -- Caller must be manager for the employee
  -- Update advance_requests: manager_reviewed_by, manager_recommendation, current_step=3 if approve
  -- If defer, leave current_step=2 for admin
$$ LANGUAGE plpgsql;

-- Admin approval only proceeds if current_step=3 (or 1 if manager approval disabled)
```

---

### Finding 2: Advance Policy Eligibility Not Enforced in RPC
**Severity:** **HIGH**  
**Location:** Section 5.1, `create_advance_request()` RPC  

**Problem:**
RPC validates:
- Employee's outstanding advances + requested amount <= `max_outstanding_balance`
- Requested amount <= `max_single_advance`

But design **omits**:
- Load which `advance_policies` version is effective on the request date (needed to apply policy constraints).
- Check employee's tenure against `min_service_days`.
- Check `max_monthly_salary_fraction` constraint (max advance = X% of monthly salary).

Without loading the policy, RPC cannot validate. The RPC needs to query `advance_policies` with `effective_from <= now() and effective_to >= now()`, then validate against its rules.

**Fix:**
```sql
CREATE FUNCTION create_advance_request(...) RETURNS JSONB AS $$
DECLARE
  p public.advance_policies;
  monthly_salary NUMERIC;
  max_allowed NUMERIC;
BEGIN
  -- Load effective policy
  SELECT * INTO p FROM public.advance_policies
  WHERE company_id = p_company_id
    AND effective_from <= app_private.company_today(p_company_id)
    AND effective_to >= app_private.company_today(p_company_id)
  LIMIT 1;
  
  IF p.id IS NULL THEN
    RAISE EXCEPTION USING errcode='20001', message='NO_ACTIVE_ADVANCE_POLICY';
  END IF;
  
  -- Check tenure
  SELECT (app_private.company_today(p_company_id) - e.joined_on) 
    INTO days_employed
  FROM public.employees e WHERE e.company_id = p_company_id AND e.id = p_employee_id;
  
  IF days_employed < p.min_service_days THEN
    RAISE EXCEPTION USING errcode='22023', message='INSUFFICIENT_SERVICE';
  END IF;
  
  -- Check monthly salary fraction
  SELECT base_rate INTO monthly_salary
  FROM public.salary_agreements
  WHERE company_id = p_company_id AND employee_id = p_employee_id
    AND effective_from <= app_private.company_today(p_company_id)
    AND effective_to >= app_private.company_today(p_company_id)
  LIMIT 1;
  
  max_allowed := monthly_salary * p.max_monthly_salary_fraction;
  IF p_values->>'requested_amount'::NUMERIC > max_allowed THEN
    RAISE EXCEPTION USING errcode='22023', message='EXCEEDS_SALARY_FRACTION';
  END IF;
  
  ...
END $$;
```

---

### Finding 3: Loan Interest Calculation Ambiguity
**Severity:** **HIGH**  
**Location:** Section 6.2, "Outstanding Balance Calculation"; Section 5.2, `approve_loan_application()` RPC  

**Problem:**
Design says "Interest is applied once (at disbursal or on first repayment calculation) and included in the principal for installment scheduling. No ongoing interest accrual."

But the RPC snippet shows:
```sql
total_interest = principal * (interest_rate / 100) * (months / 12)
```

This is **annual compound** formula. Ambiguities:
1. Is interest simple or compound?
2. If simple: is it `principal * rate * years` (assumes annual rate)?
3. If approved rate is 12% p.a. for 24 months, is interest = `principal * 0.12 * 2`?
4. How are fractional interest amounts rounded? (Design says `numeric(20,4)` but doesn't specify rounding rule.)
5. When calculating monthly installments, if `(principal + total_interest) / months` results in non-even split, how are remainder cents distributed?

**Example Scenario (Missing Details):**
- Principal: 100,000.00 INR
- Term: 24 months
- Rate: 12% p.a.
- Total interest: 100,000 * 0.12 * 2 = 24,000.00
- Monthly installment: 124,000 / 24 = 5,166.67 (repeating)
- How are the 0.67 * 24 = 16 paise allocated?

**Fix:**
```sql
-- Section 6 should specify:
-- 1. Interest Calculation
   -- Simple annual: total_interest = principal * (rate / 100) * (months / 12.0)
   -- Rounded: numeric(20,4) HALF_UP (consistent with payroll)

-- 2. Installment Calculation
   -- monthly_base = (principal + interest) / months, rounded numeric(20,4) HALF_UP
   -- last_installment = principal + interest - (monthly_base * (months - 1))
   -- Ensures sum = principal + interest exactly

-- 3. Principal/Interest Split per Installment
   -- Option A: Equal principal per month, interest on declining balance (standard EMI)
   -- Option B: Equal total per month, split varies (used in design)
   -- Design currently assumes Option B; explicit confirmation needed.
```

---

### Finding 4: Partial & Early Repayment Allocation Unclear
**Severity:** **MEDIUM**  
**Location:** Section 5.2, `record_loan_repayment()` RPC; Section 6.2, "Loan Repayments"  

**Problem:**
Design says:
- "Auto-allocate to schedules (FIFO: oldest due first) via `loan_repayment_allocations`"
- "Update `loan_repayment_schedules` status and paid_amount"

But many scenarios are unspecified:
1. If employee makes partial payment (e.g., 3,000 INR) and next installment is 5,166.67 INR:
   - Does `paid_amount` on the schedule become 3,000 (partial)?
   - Does status change to 'partial'?
   - Can a partial payment be overpaid (e.g., pays 6,000 for a 5,166.67 installment)?

2. What if employee pays out-of-order (pays installment #5 before #1)?
   - Do schedules 1-4 stay 'pending'?
   - Or does the RPC allocate greedily?

3. Reversal allocation: If admin reverses a payment that covered schedules #1, #2, and partial #3, how are allocations deleted?

**Fix:**
```sql
-- Specify in section 6.2:
-- Allocation Strategy:
--   - FIFO: Always allocate to oldest unpaid/partial schedule first
--   - Overpayment: Allowed; spills to next schedules
--   - Out-of-order: Not blocked; allocate greedily from oldest
--   - Status transitions: pending -> partial (if 0 < paid < due) -> paid (if paid >= due)
--   - Reversal: Auto-deallocate; adjust paid_amount on affected schedules

-- Example RPC implementation:
CREATE FUNCTION record_loan_repayment(...) RETURNS JSONB AS $$
DECLARE
  remaining_amount NUMERIC := p_amount;
  schedule_rec RECORD;
  allocation_rec RECORD;
BEGIN
  -- FIFO allocation
  FOR schedule_rec IN
    SELECT * FROM public.loan_repayment_schedules
    WHERE loan_id = p_loan_id AND status IN ('pending', 'partial')
    ORDER BY installment_number ASC
  LOOP
    IF remaining_amount <= 0 THEN EXIT; END IF;
    
    -- Calculate allocation
    allocation_rec.amount := LEAST(remaining_amount, schedule_rec.total_due - schedule_rec.paid_amount);
    
    -- Insert allocation
    INSERT INTO loan_repayment_allocations(...) VALUES(...);
    
    -- Update schedule
    UPDATE loan_repayment_schedules
    SET paid_amount = paid_amount + allocation_rec.amount,
        status = CASE 
          WHEN paid_amount + allocation_rec.amount >= total_due THEN 'paid'
          ELSE 'partial'
        END
    WHERE id = schedule_rec.id;
    
    remaining_amount := remaining_amount - allocation_rec.amount;
  END LOOP;
  
  -- If loan fully paid, set status = 'closed'
END $$;
```

---

### Finding 5: Payroll Integration Does Not Prevent Duplicate Deductions
**Severity:** **MEDIUM**  
**Location:** Section 4.2, "Idempotency & Retries"  

**Problem:**
Design says:
- "Repayment ledger entries are linked via unique constraint on `(advance_id, source_key)` and `(loan_id, source_key)`"
- "Repeated calls with the same key return the existing entry without duplicating"

But there's a gap: **What prevents duplicate `payroll_adjustments` entries?**

Scenario:
1. Admin calls `process_payroll_deductions_for_period(period_123, key_abc)` → inserts 5 adjustments for employee's advance repayments with `source_advance_id`
2. Network hiccup; client retries
3. RPC is idempotent via `source_key` on ledger (as designed) but...
4. Does it also check `payroll_adjustments` to avoid duplicate rows?

The design says `payroll_adjustments` has `source_advance_id` and `source_loan_id`, but no mention of idempotency check on the adjustment table itself.

**Fix:**
```sql
-- Section 4.3 should clarify:
-- "Before inserting payroll_adjustment:
--   CHECK: No existing payroll_adjustments with same (period_id, employee_id, source_advance_id) 
--     -> If exists, update its amount/quantity or skip
--   CHECK: No existing advance_repayment with same (advance_id, source_key)
--     -> If exists, link to its payroll_adjustment_id"

-- Proposed migration:
ALTER TABLE public.payroll_adjustments
  ADD CONSTRAINT unique_advance_deduction_per_period 
    UNIQUE (period_id, employee_id, source_advance_id) 
    WHERE source_advance_id IS NOT NULL;

ALTER TABLE public.payroll_adjustments
  ADD CONSTRAINT unique_loan_deduction_per_period 
    UNIQUE (period_id, employee_id, source_loan_id) 
    WHERE source_loan_id IS NOT NULL;
```

---

### Finding 6: Concurrent Loan Approval Race Condition
**Severity:** **MEDIUM**  
**Location:** Section 6.3, "Concurrency Safety"  

**Problem:**
Design mentions "database row-level locking" but does not specify which table rows are locked during `approve_loan_application()`.

Scenario:
1. Employee applies for 500,000 INR loan (max allowed: 500,000).
2. Admin A and Admin B both call `approve_loan_application()` with the same loan_id simultaneously.
3. Both read `max_outstanding_balance = 500,000` and employee's current outstanding = 0.
4. Both approve 500,000 INR.
5. Loan table now has two approved loans for 500,000 each (1,000,000 total outstanding, exceeding policy).

**Root Cause:** RPC reads policy and loan record, validates, then updates—but the outstanding balance recalculation between read and write is not atomic.

**Fix:**
```sql
-- Section 5.2 should specify:
CREATE FUNCTION approve_loan_application(...) RETURNS JSONB AS $$
BEGIN
  -- Lock the loan row for update
  SELECT * INTO l FROM public.loan_applications 
    WHERE id = p_loan_id AND company_id = p_company_id 
    FOR UPDATE;
  
  -- Lock all active loans for this employee to recalculate outstanding
  PERFORM 1 FROM public.loan_applications
    WHERE company_id = p_company_id 
      AND employee_id = l.employee_id 
      AND status IN ('approved', 'active')
    FOR UPDATE;
  
  -- Recalculate outstanding balance
  SELECT COALESCE(SUM(approved_principal_amount), 0) INTO outstanding
  FROM public.loan_applications
  WHERE company_id = p_company_id 
    AND employee_id = l.employee_id 
    AND status IN ('approved', 'active')
    AND id <> p_loan_id;
  
  -- Now validate against policy with locked data
  IF outstanding + p_approved_principal > policy.max_outstanding_balance THEN
    RAISE EXCEPTION USING errcode='22023', message='WOULD_EXCEED_OUTSTANDING_LIMIT';
  END IF;
  
  -- Safe to approve
  UPDATE loan_applications SET status='approved', ... WHERE id = p_loan_id;
END $$;
```

---

### Finding 7: Missing Constraint on Repayment Before Disbursement
**Severity:** **MEDIUM**  
**Location:** Section 2.1, `advance_repayments` table; Section 5.1 RPCs  

**Problem:**
The `advance_repayments` table and `loan_repayments` table allow repayments to be inserted with any `repayment_date` and any `kind`, but there's no validation that:
1. A repayment cannot exist for an advance/loan that hasn't been disbursed yet.
2. A repayment date cannot be before the disbursement date.

This could allow manual data insertion errors or RPC bugs to create nonsensical records (e.g., repaying an advance 1 year before it was disbursed).

**Fix:**
```sql
-- Add check constraints to repayment tables:
ALTER TABLE public.advance_repayments
  ADD CONSTRAINT repayment_after_disbursement 
    CHECK (
      repayment_date >= (
        SELECT disbursed_at::date FROM public.advance_requests 
        WHERE id = advance_id
      )
    );

-- Or enforce in RPC:
CREATE FUNCTION record_advance_repayment(...) RETURNS JSONB AS $$
DECLARE
  advance_rec public.advance_requests;
BEGIN
  SELECT * INTO advance_rec FROM public.advance_requests
    WHERE company_id = p_company_id AND id = p_advance_id;
  
  IF advance_rec.status <> 'disbursed' THEN
    RAISE EXCEPTION USING errcode='22023', message='ADVANCE_NOT_DISBURSED';
  END IF;
  
  IF p_repayment_date < advance_rec.disbursed_at::date THEN
    RAISE EXCEPTION USING errcode='22023', message='REPAYMENT_BEFORE_DISBURSEMENT';
  END IF;
  ...
END $$;
```

---

### Finding 8: No Validation of Repayment Amount Against Outstanding
**Severity:** **MEDIUM**  
**Location:** Section 5.2, `record_loan_repayment()` RPC description  

**Problem:**
Design says "Validates: status='active', amount <= outstanding_balance" but doesn't define what happens if validation fails.

Also: **How is outstanding balance calculated?** 
- For advances: `approved_amount - SUM(repayments WHERE kind != 'reversal')`
- For loans: `SUM(unpaid schedule items)` 

But the RPC should prevent a single repayment from exceeding the remaining balance. If a repayment of 10,000 is recorded but only 5,000 remains outstanding, what happens?
- Is the repayment silently capped at 5,000?
- Is it rejected?
- Is it recorded as-is and allowed to go negative (overpaid)?

**Fix:**
```sql
-- Section 5.2 should clarify and enforce:
CREATE FUNCTION record_loan_repayment(..., p_amount NUMERIC, ...) RETURNS JSONB AS $$
DECLARE
  outstanding NUMERIC;
BEGIN
  SELECT COALESCE(SUM(total_due - paid_amount), 0) INTO outstanding
  FROM public.loan_repayment_schedules
  WHERE loan_id = p_loan_id;
  
  -- Decide on overpayment policy:
  IF p_kind IN ('scheduled', 'partial') AND p_amount > outstanding THEN
    -- Option 1: Reject
    RAISE EXCEPTION USING errcode='22023', message='REPAYMENT_EXCEEDS_OUTSTANDING';
    
    -- Option 2: Cap and warn
    -- p_amount := outstanding;
  END IF;
  
  -- Continue with capped/validated amount...
END $$;
```

---

### Finding 9: Advance Repayment Schedule Not Explicitly Specified
**Severity:** **NIT**  
**Location:** Section 2.1, `advance_repayments` table (no schedule table for advances)  

**Problem:**
Loans have `loan_repayment_schedules` (explicit installments with due dates), but advances only have a `repayment_months` field and an immutable ledger.

Design says "typically repaid over 1–3 months via payroll deduction" but doesn't specify:
- When is the first installment due? (N days after disbursement?)
- If `repayment_months = 3` and dispersed on 2026-11-15, what are the 3 due dates?
- Can payroll be run mid-month before an advance's due date? (Should deduction be applied?)

This is currently working as "deduct on next payroll period" but the exact timing is implicit, not explicit.

**Fix:**
```
-- Section 4.1 should clarify:
-- "Advance Repayment Timing:
--   1. When advance is disbursed on date D with repayment_months = N
--   2. First installment due at end of calendar month following disbursement (or next payroll period)
--   3. Equal installments over N months thereafter
--   4. Payroll deduction occurs only when:
--      - Payroll period end date >= installment due date
--      - Outstanding balance > 0
--   5. Example: Disbursed 2026-11-15, N=3
--      - Period ending 2026-11-30: deduct installment #1
--      - Period ending 2026-12-31: deduct installment #2
--      - Period ending 2027-01-31: deduct installment #3"
```

---

### Finding 10: Disbursement Recording is Not Validated as Actual Payment
**Severity:** **NIT**  
**Location:** Section 5.1, `disburse_advance()` RPC; Section 5.2, `disburse_loan()` RPC  

**Problem:**
Design says "Disbursement recording (recordkeeping only)" but the RPC allows any amount and any reference.

Scenario:
- Advance approved for 50,000 INR
- Admin calls `disburse_advance(..., p_amount=60,000, ...)`
- System allows it; records 60,000 as disbursed

Is this intentional? Should disbursement amount be capped at approved amount?

**Fix:**
```sql
-- Validate in RPC:
IF p_amount IS NULL OR p_amount <= 0 OR p_amount > approved_amount THEN
  RAISE EXCEPTION USING errcode='22023', message='INVALID_DISBURSEMENT_AMOUNT';
END IF;
```

---

## Missing Details (Implementation-Blocking)

### MD1: Flutter State Management & Repository Pattern
- Design specifies folder structure but not provider/state management choice.
- Is this project using Riverpod, GetX, Provider, or BLoC?
- Existing `payroll/` feature uses which pattern?

**Action:** Read existing `features/payroll/domain/` and `presentation/` to determine pattern, then update design with specific provider/repository class signatures.

---

### MD2: Error Handling & User Feedback
- Design does not specify how RPC errors (e.g., "EXCEEDS_OUTSTANDING_LIMIT", "ADVANCE_NOT_DISBURSED") are displayed to user.
- Should errors be localized? Are error codes mapped to user-friendly messages?

**Action:** Specify error code → message mapping table in design or in implementation.

---

### MD3: Testing Strategy Too High-Level
- Section 7 lists test categories but not specific assertions or test data.
- Example: "Outstanding Balance Calculation: Math verification with sample data" — but no sample data provided.

**Action:** Add concrete test cases (e.g., "100,000 advance disbursed, 33,333.33 repaid in month 1, verify outstanding = 66,666.67").

---

## Scope Clarifications Needed

### SC1: Partial Early Repayment in Phase 5?
- Section 11 lists "Early/Partial Repayment" as "Out of scope (Phase 5)".
- But Section 5.2, `record_loan_repayment()` says `kind in ('scheduled', 'early', 'partial', 'full', 'reversal')`.
- **Clarification:** Should `kind='early'` and `kind='partial'` be removed from Phase 5? If so, what kinds are actually supported?

**Recommendation:** Simplify Phase 5 to `kind in ('scheduled', 'reversal')` only; defer flexible repayment to Phase 6.

---

### SC2: Loan Closure & Early Settlement
- Section 5.2, `record_loan_repayment()` says "If all schedules paid, update loan status='closed'".
- But can an employee pay off the entire loan early (in one lump sum), or only scheduled installments?
- If early full repayment is allowed, is remaining interest refunded or forfeited?

**Recommendation:** Clarify in Phase 5 scope: "Loans can only be repaid via scheduled installments; early full repayment deferred to Phase 6."

---

### SC3: Manager Approval Mandatory or Optional?
- Section 8, Assumption 1, says "Phase 5 design includes optional manager review (controlled by policy flags)".
- But is manager review **required by any company** in Phase 5?
- Or is it a feature enabled only if configured?

**Recommendation:** If optional, the design must ensure RPCs work with `require_manager_approval=false` (skip step 2). Provide a clear test case: "Company A has manager approval disabled; flow goes 1 → 3 directly."

---

## Architectural Decisions Confirmed

| Decision | Confirmed | Notes |
|----------|-----------|-------|
| Ledger-based repayment tracking | ✅ | Matches leave/payroll patterns |
| Read-time outstanding balance | ✅ | Prevents mismatch; computed on query |
| Reuse leave_attachments bucket | ⚠️ | Feasible but security scope needs verification (Finding UNVERIFIED_3) |
| Optional manager approval | ✅ | But RPC contract incomplete (Finding 1) |
| Idempotent RPC commands | ✅ | Consistent with existing patterns |
| Company-scoped RLS | ✅ | Matches existing model |
| Zero interest by default | ✅ | Simple; configurable per company |
| Automate payroll deduction | ⚠️ | Assumes Phase 4 can be extended (Finding UNVERIFIED_4) |

---

## Summary Table

| Finding | Severity | Category | Blocker |
|---------|----------|----------|---------|
| Missing manager approval flow RPC contract | HIGH | Completeness | YES |
| Manager linkage model unverified | HIGH | Assumption | YES |
| Loan interest calculation ambiguous | HIGH | Specification | YES |
| Advance eligibility validation incomplete | HIGH | Implementation | YES |
| Payroll deduction idempotency gap | MEDIUM | Safety | YES |
| Concurrent loan approval race condition | MEDIUM | Safety | YES |
| No repayment before disbursement check | MEDIUM | Data integrity | NO |
| Repayment amount validation missing | MEDIUM | Specification | NO |
| Partial/early repayment scope unclear | MEDIUM | Scope | YES |
| Advance repayment schedule timing implicit | NIT | Clarity | NO |

**Verdict:** 5 HIGH findings + 4 MEDIUM findings + 1 MEDIUM finding (scope) = **CHANGES_REQUESTED**

---

## Next Steps

1. **Author's Response Required (Before Implementation):**
   - Clarify manager linkage model (is `manager_id` a field on employees?)
   - Confirm manager approval RPC flow and state transitions
   - Provide concrete loan interest calculation formula with rounding rules
   - Specify advance repayment due date logic (end-of-month? next payroll period?)
   - Confirm Phase 5 scope: which repayment kinds are actually supported?

2. **Designer to Update Document:**
   - Revise RPC signatures with explicit role/actor validation
   - Add advance eligibility validation logic to `create_advance_request()` 
   - Add concrete interest calculation examples (numeric precision, rounding)
   - Add allocation logic pseudo-code for partial repayments
   - Add test cases with sample data (Section 7)

3. **Verification Steps Before Coding:**
   - Confirm `manager_id` exists on employees table and migration is complete
   - Test `is_manager()` helper function if created
   - Verify `leave_attachments` bucket has appropriate RLS policy for company scoping
   - Confirm `calculate_payroll_period()` RPC can be extended without breaking existing payroll

4. **Implementation Approach (Post-Approval):**
   - Create migrations incrementally (policies → applications → repayments → RPCs)
   - Test RLS policies in isolation before Flutter integration
   - Implement and test concurrent approval scenarios
   - Real emulator testing required (Phase 5 authorization in original request)

---

**Document Generated:** November 21, 2026 (Kiro Design Review)

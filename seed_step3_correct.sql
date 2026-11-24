-- Step 3: Create advance and loan policies (correct schema)
BEGIN;

-- Create advance policy
WITH admin_mem AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.role = 'admin' LIMIT 1
)
INSERT INTO public.advance_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_outstanding_balance, max_single_advance, max_monthly_salary_fraction, default_repayment_months, max_repayment_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 90, 100000, 50000, 0.5, 10, 12, FALSE, FALSE, a.id, NOW()
FROM admin_mem a;

-- Create loan policy
WITH admin_mem AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.role = 'admin' LIMIT 1
)
INSERT INTO public.loan_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_outstanding_balance, max_single_loan_amount, max_single_loan_months, default_interest_rate, admin_approval_threshold_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 180, 200000, 100000, 36, 5.0, 24, FALSE, FALSE, a.id, NOW()
FROM admin_mem a;

COMMIT;

-- Verification
SELECT 'Advance and Loan policies created' as status;
SELECT COUNT(*) as "Advance policies" FROM public.advance_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Loan policies" FROM public.loan_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;

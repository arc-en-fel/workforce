-- Set session variables for UUID generation (if needed)
SET search_path = public;

-- 1. Create test company (or use existing)
INSERT INTO companies (name, country_code, currency_code, status)
VALUES ('Test Company', 'IN', 'INR', 'ACTIVE')
ON CONFLICT DO NOTHING
RETURNING id;

-- Get company ID
WITH company_data AS (
  SELECT id FROM companies WHERE name = 'Test Company' LIMIT 1
)
INSERT INTO advance_policies (company_id, min_tenure_days, max_advance_fraction, max_monthly_limit, require_manager_approval, effective_from, effective_to)
SELECT id, 90, 0.5, 100000, false, NOW(), '2099-12-31'::date FROM company_data
ON CONFLICT DO NOTHING;

-- Insert loan policy
INSERT INTO loan_policies (company_id, min_tenure_days, max_principal, default_interest_rate, default_term_months, require_manager_approval, effective_from, effective_to)
SELECT id, 180, 200000, 5.0, 12, false, NOW(), '2099-12-31'::date FROM company_data
ON CONFLICT DO NOTHING;

SELECT 'Test data seeded successfully' as message;

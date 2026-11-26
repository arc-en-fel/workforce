-- Phase 6: Allowances, Bonuses, and Deductions Schema
-- Date: 26 November 2026
-- Adds: Allowance policies, employee allowances, bonuses, authorized deductions

BEGIN;

-- Table: Allowance Policies (Travel, Food, etc.)
CREATE TABLE public.allowance_policies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  
  code TEXT NOT NULL CHECK (LENGTH(BTRIM(code)) BETWEEN 1 AND 30),
  name TEXT NOT NULL CHECK (LENGTH(BTRIM(name)) BETWEEN 2 AND 100),
  description TEXT,
  
  allowance_type TEXT NOT NULL CHECK (allowance_type IN ('TRAVEL', 'FOOD', 'ACCOMMODATION', 'MEDICAL', 'EDUCATION', 'CUSTOM')),
  
  -- Policy rules
  amount NUMERIC(20,2),  -- Fixed amount per period if applicable
  percentage_of_salary NUMERIC(5,2),  -- As percentage if applicable
  frequency TEXT CHECK (frequency IN ('MONTHLY', 'QUARTERLY', 'ANNUAL', 'CUSTOM')),
  max_amount_per_period NUMERIC(20,2),
  
  is_active BOOLEAN NOT NULL DEFAULT true,
  is_automatic BOOLEAN NOT NULL DEFAULT false,  -- Automatically applied each period
  
  applicable_to_roles TEXT[] DEFAULT ARRAY['EMPLOYEE'],  -- Roles this applies to
  
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  UNIQUE (company_id, code),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, created_by) REFERENCES public.company_memberships(company_id, id)
);

CREATE INDEX allowance_policies_company_active ON public.allowance_policies(company_id, is_active);

ALTER TABLE public.allowance_policies ENABLE ROW LEVEL SECURITY;

CREATE POLICY allowance_policies_read ON public.allowance_policies
  FOR SELECT
  USING (company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1));

-- Table: Employee Allowances (assigned to specific employees)
CREATE TABLE public.employee_allowances (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  policy_id UUID NOT NULL,
  
  status TEXT NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'SUSPENDED', 'DISCONTINUED')),
  
  -- Actual values for this employee (may differ from policy defaults)
  monthly_amount NUMERIC(20,2),
  
  effective_from DATE NOT NULL,
  effective_to DATE,
  
  approved_by UUID NOT NULL,
  approved_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, policy_id) REFERENCES public.allowance_policies(company_id, id),
  FOREIGN KEY (company_id, approved_by) REFERENCES public.company_memberships(company_id, id)
);

CREATE INDEX employee_allowances_employee ON public.employee_allowances(employee_id);
CREATE INDEX employee_allowances_policy ON public.employee_allowances(policy_id);
CREATE INDEX employee_allowances_active ON public.employee_allowances(company_id, status) WHERE status = 'ACTIVE';

ALTER TABLE public.employee_allowances ENABLE ROW LEVEL SECURITY;

CREATE POLICY employee_allowances_read ON public.employee_allowances
  FOR SELECT
  USING (company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1));

-- Table: Bonuses
CREATE TABLE public.bonuses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  status TEXT NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'APPROVED', 'REJECTED', 'PAID', 'CANCELLED')),
  
  bonus_type TEXT NOT NULL CHECK (bonus_type IN ('PERFORMANCE', 'ANNUAL', 'REFERRAL', 'SPECIAL', 'OTHER')),
  amount NUMERIC(20,2) NOT NULL CHECK (amount > 0),
  description TEXT,
  
  applicable_period_start DATE,
  applicable_period_end DATE,
  
  approved_by UUID,
  approved_at TIMESTAMPTZ,
  approval_notes TEXT,
  
  created_by UUID NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, approved_by) REFERENCES public.company_memberships(company_id, id),
  FOREIGN KEY (company_id, created_by) REFERENCES public.company_memberships(company_id, id)
);

CREATE INDEX bonuses_company_employee ON public.bonuses(company_id, employee_id);
CREATE INDEX bonuses_status ON public.bonuses(status);

ALTER TABLE public.bonuses ENABLE ROW LEVEL SECURITY;

CREATE POLICY bonuses_employee_own ON public.bonuses
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND employee_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
  );

CREATE POLICY bonuses_admin_all ON public.bonuses
  FOR ALL
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'ADMIN'
  );

-- Table: Authorized Deductions
CREATE TABLE public.authorized_deductions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  deduction_type TEXT NOT NULL CHECK (deduction_type IN ('LOAN_REPAYMENT', 'ADVANCE_REPAYMENT', 'INSURANCE', 'TAX', 'WELFARE_FUND', 'OTHER')),
  amount NUMERIC(20,2) NOT NULL CHECK (amount > 0),
  
  status TEXT NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'PAUSED', 'CANCELLED')),
  
  -- Reference to source (advance, loan, etc.)
  source_advance_id UUID,
  source_loan_id UUID,
  source_reference TEXT,
  
  effective_from DATE NOT NULL,
  effective_to DATE,
  
  authorized_by UUID NOT NULL,
  authorized_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, authorized_by) REFERENCES public.company_memberships(company_id, id),
  FOREIGN KEY (company_id, source_advance_id) REFERENCES public.advance_requests(company_id, id),
  FOREIGN KEY (company_id, source_loan_id) REFERENCES public.loan_applications(company_id, id)
);

CREATE INDEX authorized_deductions_employee ON public.authorized_deductions(employee_id);
CREATE INDEX authorized_deductions_active ON public.authorized_deductions(company_id, status) WHERE status = 'ACTIVE';

ALTER TABLE public.authorized_deductions ENABLE ROW LEVEL SECURITY;

CREATE POLICY authorized_deductions_read ON public.authorized_deductions
  FOR SELECT
  USING (company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1));

COMMIT;

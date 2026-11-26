-- Phase 6: Expenses Foundation Schema
-- Date: 26 November 2026
-- Adds: Expense claims, claim items, receipt uploads, expense categories

BEGIN;

-- Table: Expense Categories (configurable per company)
CREATE TABLE public.expense_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  
  code TEXT NOT NULL CHECK (LENGTH(BTRIM(code)) BETWEEN 1 AND 20),
  name TEXT NOT NULL CHECK (LENGTH(BTRIM(name)) BETWEEN 2 AND 100),
  description TEXT,
  
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  UNIQUE (company_id, code),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, created_by) REFERENCES public.company_memberships(company_id, id)
);

CREATE INDEX expense_categories_company_active ON public.expense_categories(company_id, is_active);

ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;

CREATE POLICY expense_categories_read ON public.expense_categories
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
  );

CREATE POLICY expense_categories_admin_all ON public.expense_categories
  FOR ALL
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'ADMIN'
  );

-- Table: Expense Claims
CREATE TABLE public.expense_claims (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  status TEXT NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT', 'SUBMITTED', 'PENDING_REVIEW', 'APPROVED', 'REJECTED', 'REIMBURSED')),
  submission_date TIMESTAMPTZ,
  
  total_amount NUMERIC(20,2) NOT NULL CHECK (total_amount >= 0),
  reimbursement_method TEXT CHECK (reimbursement_method IN ('BANK_TRANSFER', 'PAYROLL', 'CASH', 'COMPANY_CARD')),
  
  submitted_by UUID,
  submitted_at TIMESTAMPTZ,
  reviewed_by UUID,
  reviewed_at TIMESTAMPTZ,
  review_notes TEXT,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, submitted_by) REFERENCES public.company_memberships(company_id, id),
  FOREIGN KEY (company_id, reviewed_by) REFERENCES public.company_memberships(company_id, id)
);

CREATE INDEX expense_claims_company_employee ON public.expense_claims(company_id, employee_id);
CREATE INDEX expense_claims_company_status ON public.expense_claims(company_id, status);
CREATE INDEX expense_claims_submitted_at ON public.expense_claims(submitted_at DESC) WHERE status IN ('SUBMITTED', 'PENDING_REVIEW');

ALTER TABLE public.expense_claims ENABLE ROW LEVEL SECURITY;

CREATE POLICY expense_claims_employee_own ON public.expense_claims
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND employee_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
    AND (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'EMPLOYEE'
  );

CREATE POLICY expense_claims_manager_assigned ON public.expense_claims
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'MANAGER'
    AND employee_id IN (
      SELECT employee_id FROM public.manager_assignments
      WHERE company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
      AND manager_membership_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
      AND ended_at IS NULL
    )
  );

CREATE POLICY expense_claims_admin_all ON public.expense_claims
  FOR ALL
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'ADMIN'
  );

-- Table: Expense Claim Items
CREATE TABLE public.expense_claim_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  claim_id UUID NOT NULL,
  
  category_id UUID NOT NULL,
  description TEXT NOT NULL CHECK (LENGTH(BTRIM(description)) BETWEEN 2 AND 200),
  expense_date DATE NOT NULL,
  amount NUMERIC(20,2) NOT NULL CHECK (amount > 0),
  
  receipt_key TEXT,  -- S3/Storage key if receipt uploaded
  receipt_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, claim_id) REFERENCES public.expense_claims(company_id, id) ON DELETE CASCADE,
  FOREIGN KEY (company_id, category_id) REFERENCES public.expense_categories(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX expense_claim_items_claim ON public.expense_claim_items(claim_id);
CREATE INDEX expense_claim_items_category ON public.expense_claim_items(category_id);

ALTER TABLE public.expense_claim_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY expense_claim_items_read ON public.expense_claim_items
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND claim_id IN (SELECT id FROM public.expense_claims WHERE company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1))
  );

-- Table: Expense Audit Log
CREATE TABLE public.expense_audit (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  claim_id UUID NOT NULL,
  
  action TEXT NOT NULL CHECK (action IN ('CREATED', 'SUBMITTED', 'APPROVED', 'REJECTED', 'ITEM_ADDED', 'ITEM_REMOVED', 'REIMBURSED', 'UPDATED')),
  actor_id UUID NOT NULL,
  actor_role TEXT NOT NULL,
  
  old_status TEXT,
  new_status TEXT,
  change_details JSONB,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, claim_id) REFERENCES public.expense_claims(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, actor_id) REFERENCES public.company_memberships(company_id, id)
);

CREATE INDEX expense_audit_claim ON public.expense_audit(claim_id);
CREATE INDEX expense_audit_created_at ON public.expense_audit(created_at DESC);

COMMIT;

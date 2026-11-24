-- Phase 5: Employee Loans Ledger & Audit
-- Tables: loan_repayments, loans_audit
-- Date: 21 November 2026

BEGIN;

-- Table: loan_repayments (immutable ledger, Phase 5: kind IN ('installment', 'reversal'))
CREATE TABLE public.loan_repayments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  loan_id UUID NOT NULL,
  schedule_installment_id UUID,
  
  -- Repayment info
  kind TEXT NOT NULL CHECK (kind IN ('installment', 'reversal')),
  amount NUMERIC(20, 4) NOT NULL CHECK (amount <> 0),
  repayment_date DATE NOT NULL,
  
  -- Payroll integration
  payroll_adjustment_id UUID,
  payroll_period_id UUID,
  
  -- Audit
  source_key TEXT NOT NULL CHECK (LENGTH(source_key) BETWEEN 1 AND 160),
  reason TEXT NOT NULL CHECK (LENGTH(BTRIM(reason)) BETWEEN 5 AND 500),
  actor_id UUID NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (loan_id, source_key),
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, loan_id) REFERENCES public.loan_applications(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, schedule_installment_id) REFERENCES public.loan_repayment_schedules(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, actor_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, payroll_adjustment_id) REFERENCES public.payroll_adjustments(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, payroll_period_id) REFERENCES public.payroll_periods(company_id, id) ON DELETE RESTRICT
  
  -- NOTE: Validation that repayment_date >= disbursed_at is enforced by RPC functions
  -- (record_loan_repayment_in_payroll) during application flow, not via database CHECK constraint.
  -- PostgreSQL does not support subqueries in CHECK constraints, so this validation is application-layer only.
);

CREATE INDEX loan_repayments_scope ON public.loan_repayments(company_id, employee_id, loan_id, repayment_date DESC);
CREATE INDEX loan_repayments_payroll ON public.loan_repayments(company_id, payroll_period_id) WHERE payroll_period_id IS NOT NULL;
CREATE INDEX loan_repayments_company ON public.loan_repayments(company_id);

-- RLS: Employee sees own; admin sees all
ALTER TABLE public.loan_repayments ENABLE ROW LEVEL SECURITY;

-- Employee sees own repayments
CREATE POLICY loan_repayments_employee_select ON public.loan_repayments
  FOR SELECT
  USING (
    employee_id IN (
      SELECT e.id 
      FROM public.employees e
      WHERE e.company_id = loan_repayments.company_id
        AND e.membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
        )
    )
  );

-- Admin sees all
CREATE POLICY loan_repayments_admin_select ON public.loan_repayments
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_repayments.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Only admin inserts (via RPC)
CREATE POLICY loan_repayments_admin_insert ON public.loan_repayments
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_repayments.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Audit table for loans
CREATE TABLE public.loans_audit (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  loan_id UUID NOT NULL,
  action TEXT NOT NULL CHECK (action IN ('CREATE', 'SUBMIT', 'APPROVE', 'REJECT', 'DISBURSE', 'REVERSE', 'CLOSE', 'CANCEL')),
  actor_membership_id UUID NOT NULL,
  previous_values JSONB,
  new_values JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, loan_id) REFERENCES public.loan_applications(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, actor_membership_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX loans_audit_company ON public.loans_audit(company_id, created_at DESC);
CREATE INDEX loans_audit_loan ON public.loans_audit(company_id, loan_id, created_at DESC);

-- RLS: Admin only
ALTER TABLE public.loans_audit ENABLE ROW LEVEL SECURITY;

CREATE POLICY loans_audit_admin_select ON public.loans_audit
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loans_audit.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Helper function: Calculate outstanding advance balance
CREATE OR REPLACE FUNCTION public.calculate_advance_outstanding_balance(
  p_company_id UUID,
  p_advance_id UUID
) RETURNS NUMERIC AS $$
DECLARE
  approved_amt NUMERIC(20, 4);
  repaid_amt NUMERIC(20, 4);
BEGIN
  SELECT approved_amount INTO approved_amt
  FROM public.advance_requests
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  IF approved_amt IS NULL THEN
    RETURN 0;
  END IF;
  
  SELECT COALESCE(SUM(amount), 0) INTO repaid_amt
  FROM public.advance_repayments
  WHERE company_id = p_company_id AND advance_id = p_advance_id;
  
  RETURN GREATEST(approved_amt - repaid_amt, 0);
END;
$$ LANGUAGE plpgsql STABLE;

-- Helper function: Calculate outstanding loan balance
CREATE OR REPLACE FUNCTION public.calculate_loan_outstanding_balance(
  p_company_id UUID,
  p_loan_id UUID
) RETURNS NUMERIC AS $$
DECLARE
  total_due NUMERIC(20, 4);
  repaid_amt NUMERIC(20, 4);
BEGIN
  SELECT total_amount_due INTO total_due
  FROM public.loan_applications
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  IF total_due IS NULL THEN
    RETURN 0;
  END IF;
  
  SELECT COALESCE(SUM(amount), 0) INTO repaid_amt
  FROM public.loan_repayments
  WHERE company_id = p_company_id AND loan_id = p_loan_id;
  
  RETURN GREATEST(total_due - repaid_amt, 0);
END;
$$ LANGUAGE plpgsql STABLE;

-- Unique constraints on payroll_adjustments to prevent duplicate deductions
-- (These assume payroll_adjustments table exists with source_advance_id and source_loan_id columns)
-- If those columns don't exist, this will be added in payroll integration migration

COMMIT;

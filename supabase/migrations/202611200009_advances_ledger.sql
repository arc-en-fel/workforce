-- Phase 5: Salary Advances Ledger & Repayments
-- Tables: advance_repayments
-- Date: 21 November 2026

BEGIN;

-- Table: advance_repayments (immutable ledger, Phase 5: kind IN ('installment', 'reversal'))
CREATE TABLE public.advance_repayments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  advance_id UUID NOT NULL,
  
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
  
  UNIQUE (advance_id, source_key),
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, advance_id) REFERENCES public.advance_requests(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, actor_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, payroll_adjustment_id) REFERENCES public.payroll_adjustments(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, payroll_period_id) REFERENCES public.payroll_periods(company_id, id) ON DELETE RESTRICT
  
  -- NOTE: Validation that repayment_date >= disbursed_at is enforced by RPC functions
  -- (record_advance_repayment_in_payroll) during application flow, not via database CHECK constraint.
  -- PostgreSQL does not support subqueries in CHECK constraints, so this validation is application-layer only.
);

CREATE INDEX advance_repayments_scope ON public.advance_repayments(company_id, employee_id, advance_id, repayment_date DESC);
CREATE INDEX advance_repayments_payroll ON public.advance_repayments(company_id, payroll_period_id) WHERE payroll_period_id IS NOT NULL;
CREATE INDEX advance_repayments_company ON public.advance_repayments(company_id);

-- RLS: Employee sees own; admin sees all
ALTER TABLE public.advance_repayments ENABLE ROW LEVEL SECURITY;

-- Employee sees own repayments
CREATE POLICY advance_repayments_employee_select ON public.advance_repayments
  FOR SELECT
  USING (
    employee_id IN (
      SELECT e.id 
      FROM public.employees e
      WHERE e.company_id = advance_repayments.company_id
        AND e.membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
        )
    )
  );

-- Admin sees all
CREATE POLICY advance_repayments_admin_select ON public.advance_repayments
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_repayments.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Only admin inserts (via RPC)
CREATE POLICY advance_repayments_admin_insert ON public.advance_repayments
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_repayments.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Audit table for advances
CREATE TABLE public.advances_audit (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  advance_id UUID NOT NULL,
  action TEXT NOT NULL CHECK (action IN ('CREATE', 'SUBMIT', 'APPROVE', 'REJECT', 'DISBURSE', 'REVERSE', 'CANCEL')),
  actor_membership_id UUID NOT NULL,
  previous_values JSONB,
  new_values JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, advance_id) REFERENCES public.advance_requests(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, actor_membership_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX advances_audit_company ON public.advances_audit(company_id, created_at DESC);
CREATE INDEX advances_audit_advance ON public.advances_audit(company_id, advance_id, created_at DESC);

-- RLS: Admin only
ALTER TABLE public.advances_audit ENABLE ROW LEVEL SECURITY;

CREATE POLICY advances_audit_admin_select ON public.advances_audit
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advances_audit.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

COMMIT;

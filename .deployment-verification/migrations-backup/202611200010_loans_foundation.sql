-- Phase 5: Employee Loans Foundation
-- Tables: loan_policies, loan_applications, loan_repayment_schedules
-- Date: 21 November 2026

BEGIN;

-- Table: loan_policies (company configuration)
CREATE TABLE public.loan_policies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  version INTEGER NOT NULL,
  effective_from DATE NOT NULL,
  effective_to DATE NOT NULL CHECK (effective_to >= effective_from),
  
  -- Eligibility
  min_service_days INTEGER NOT NULL CHECK (min_service_days >= 0),
  max_outstanding_balance NUMERIC(20, 4) NOT NULL CHECK (max_outstanding_balance > 0),
  max_single_loan_amount NUMERIC(20, 4) NOT NULL CHECK (max_single_loan_amount > 0),
  max_single_loan_months INTEGER NOT NULL CHECK (max_single_loan_months BETWEEN 12 AND 60),
  
  -- Interest (default zero)
  default_interest_rate NUMERIC(6, 4) NOT NULL CHECK (default_interest_rate >= 0 AND default_interest_rate <= 100),
  allow_employee_interest_rate_request BOOLEAN NOT NULL DEFAULT FALSE,
  
  -- Approval
  require_manager_approval BOOLEAN NOT NULL DEFAULT FALSE,
  require_supporting_document BOOLEAN NOT NULL DEFAULT FALSE,
  admin_approval_threshold_months INTEGER NOT NULL CHECK (admin_approval_threshold_months BETWEEN 12 AND 60),
  
  created_by UUID NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  UNIQUE (company_id, version),
  FOREIGN KEY (company_id, created_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX loan_policies_company_version ON public.loan_policies(company_id, version DESC);

-- RLS: Admin only
ALTER TABLE public.loan_policies ENABLE ROW LEVEL SECURITY;

CREATE POLICY loan_policies_admin_read ON public.loan_policies
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_policies.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

CREATE POLICY loan_policies_admin_write ON public.loan_policies
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_policies.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Table: loan_applications (employee applications)
CREATE TABLE public.loan_applications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  -- Application details
  principal_amount NUMERIC(20, 4) NOT NULL CHECK (principal_amount > 0 AND principal_amount < 1000000000),
  requested_months INTEGER NOT NULL CHECK (requested_months BETWEEN 12 AND 60),
  requested_interest_rate NUMERIC(6, 4) CHECK (requested_interest_rate IS NULL OR (requested_interest_rate >= 0 AND requested_interest_rate <= 100)),
  reason TEXT NOT NULL CHECK (LENGTH(BTRIM(reason)) BETWEEN 10 AND 1000),
  attachment_id UUID,
  
  -- Status lifecycle
  status TEXT NOT NULL DEFAULT 'SUBMITTED' CHECK (status IN ('SUBMITTED', 'PENDING_MANAGER_REVIEW', 'MANAGER_REVIEWED', 'PENDING_ADMIN_APPROVAL', 'APPROVED', 'REJECTED', 'DISBURSED', 'ACTIVE', 'CLOSED', 'CANCELLED')),
  
  -- Manager approval (optional)
  manager_reviewed_at TIMESTAMPTZ,
  manager_reviewed_by UUID,
  manager_recommendation TEXT CHECK (manager_recommendation IS NULL OR (LENGTH(BTRIM(manager_recommendation)) BETWEEN 5 AND 500)),
  
  -- Admin approval
  admin_approved_at TIMESTAMPTZ,
  admin_approved_by UUID,
  approved_principal_amount NUMERIC(20, 4),
  approved_months INTEGER,
  approved_interest_rate NUMERIC(6, 4),
  approval_reason TEXT CHECK (approval_reason IS NULL OR (LENGTH(BTRIM(approval_reason)) BETWEEN 5 AND 500)),
  
  -- Disbursement & Schedule
  disbursed_at TIMESTAMPTZ,
  disbursed_by UUID,
  disbursement_amount NUMERIC(20, 4),
  first_installment_due_date DATE,
  monthly_installment_amount NUMERIC(20, 4),
  total_interest_amount NUMERIC(20, 4),
  total_amount_due NUMERIC(20, 4),
  
  -- Closure
  closed_at TIMESTAMPTZ,
  closed_by UUID,
  closure_reason TEXT CHECK (closure_reason IS NULL OR (LENGTH(BTRIM(closure_reason)) BETWEEN 5 AND 500)),
  
  -- Rejection/Cancellation
  rejected_at TIMESTAMPTZ,
  rejected_by UUID,
  rejection_reason TEXT CHECK (rejection_reason IS NULL OR (LENGTH(BTRIM(rejection_reason)) BETWEEN 5 AND 500)),
  cancelled_at TIMESTAMPTZ,
  cancelled_by UUID,
  cancellation_reason TEXT CHECK (cancellation_reason IS NULL OR (LENGTH(BTRIM(cancellation_reason)) BETWEEN 5 AND 500)),
  
  submitted_by UUID NOT NULL,
  submitted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  row_version BIGINT NOT NULL DEFAULT 1,
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, attachment_id) REFERENCES public.leave_attachments(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, manager_reviewed_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, admin_approved_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, disbursed_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, closed_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, rejected_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, cancelled_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, submitted_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX loan_applications_employee_scope ON public.loan_applications(company_id, employee_id, status, submitted_at DESC);
CREATE INDEX loan_applications_admin_scope ON public.loan_applications(company_id, status, submitted_at DESC);
CREATE INDEX loan_applications_company ON public.loan_applications(company_id);

-- RLS: Employees see own; managers see assigned employees (if configured); admin sees all
ALTER TABLE public.loan_applications ENABLE ROW LEVEL SECURITY;

-- Employee sees own
CREATE POLICY loan_applications_employee_select ON public.loan_applications
  FOR SELECT
  USING (
    company_id IN (
      SELECT cm.company_id 
      FROM public.company_memberships cm
      WHERE cm.user_id = auth.uid()
        AND cm.status = 'active'
    )
    AND employee_id IN (
      SELECT e.id 
      FROM public.employees e
      WHERE e.company_id = loan_applications.company_id
        AND e.membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
        )
    )
    OR EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_applications.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Employee inserts own
CREATE POLICY loan_applications_employee_insert ON public.loan_applications
  FOR INSERT
  WITH CHECK (
    company_id IN (
      SELECT cm.company_id 
      FROM public.company_memberships cm
      WHERE cm.user_id = auth.uid()
        AND cm.status = 'active'
        AND cm.role = 'employee'
    )
    AND employee_id IN (
      SELECT e.id 
      FROM public.employees e
      WHERE e.company_id = loan_applications.company_id
        AND e.membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
        )
    )
  );

-- Admin sees all
CREATE POLICY loan_applications_admin_select ON public.loan_applications
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_applications.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Admin updates for approvals
CREATE POLICY loan_applications_admin_update ON public.loan_applications
  FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_applications.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Manager can see assigned employees' loans (read-only for recommendations)
CREATE POLICY loan_applications_manager_select ON public.loan_applications
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.manager_assignments ma
      WHERE ma.company_id = loan_applications.company_id
        AND ma.manager_membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
            AND cm.status = 'active'
        )
        AND ma.employee_id = loan_applications.employee_id
        AND ma.ended_at IS NULL
    )
  );

-- Table: loan_repayment_schedules (immutable schedule)
CREATE TABLE public.loan_repayment_schedules (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  loan_id UUID NOT NULL,
  
  -- Schedule entry
  installment_number INTEGER NOT NULL CHECK (installment_number >= 1),
  due_date DATE NOT NULL,
  principal_amount NUMERIC(20, 4) NOT NULL CHECK (principal_amount >= 0),
  interest_amount NUMERIC(20, 4) NOT NULL CHECK (interest_amount >= 0),
  total_due NUMERIC(20, 4) NOT NULL CHECK (total_due > 0),
  
  -- Payment status
  paid_amount NUMERIC(20, 4) DEFAULT 0 CHECK (paid_amount >= 0 AND paid_amount <= total_due),
  status TEXT NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'PARTIALLY_PAID', 'PAID')),
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  UNIQUE (loan_id, installment_number),
  FOREIGN KEY (company_id, loan_id) REFERENCES public.loan_applications(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX loan_schedules_scope ON public.loan_repayment_schedules(company_id, loan_id, due_date);
CREATE INDEX loan_schedules_company ON public.loan_repayment_schedules(company_id);

-- RLS: Employee sees own; admin sees all
ALTER TABLE public.loan_repayment_schedules ENABLE ROW LEVEL SECURITY;

-- Employee sees own schedule
CREATE POLICY loan_schedules_employee_select ON public.loan_repayment_schedules
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.loan_applications la
      WHERE la.company_id = loan_repayment_schedules.company_id
        AND la.id = loan_repayment_schedules.loan_id
        AND la.employee_id IN (
          SELECT e.id 
          FROM public.employees e
          WHERE e.company_id = la.company_id
            AND e.membership_id IN (
              SELECT cm.id 
              FROM public.company_memberships cm
              WHERE cm.user_id = auth.uid()
            )
        )
    )
  );

-- Admin sees all
CREATE POLICY loan_schedules_admin_select ON public.loan_repayment_schedules
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_repayment_schedules.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

COMMIT;

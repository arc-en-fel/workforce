-- Phase 5: Salary Advances Foundation
-- Tables: advance_policies, advance_requests
-- Date: 21 November 2026

BEGIN;

-- Table: advance_policies (company configuration)
CREATE TABLE public.advance_policies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  version INTEGER NOT NULL,
  effective_from DATE NOT NULL,
  effective_to DATE NOT NULL CHECK (effective_to >= effective_from),
  
  -- Eligibility and limits
  min_service_days INTEGER NOT NULL CHECK (min_service_days >= 0),
  max_outstanding_balance NUMERIC(20, 4) NOT NULL CHECK (max_outstanding_balance > 0),
  max_single_advance NUMERIC(20, 4) NOT NULL CHECK (max_single_advance > 0),
  max_monthly_salary_fraction NUMERIC(5, 2) NOT NULL CHECK (max_monthly_salary_fraction > 0 AND max_monthly_salary_fraction <= 1),
  
  -- Repayment
  default_repayment_months INTEGER NOT NULL CHECK (default_repayment_months BETWEEN 1 AND 12),
  max_repayment_months INTEGER NOT NULL CHECK (max_repayment_months BETWEEN 1 AND 24),
  
  -- Approval
  require_manager_approval BOOLEAN NOT NULL DEFAULT FALSE,
  require_supporting_document BOOLEAN NOT NULL DEFAULT FALSE,
  
  created_by UUID NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  UNIQUE (company_id, version),
  FOREIGN KEY (company_id, created_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX advance_policies_company_version ON public.advance_policies(company_id, version DESC);

-- RLS: Admin only
ALTER TABLE public.advance_policies ENABLE ROW LEVEL SECURITY;

CREATE POLICY advance_policies_admin_read ON public.advance_policies
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_policies.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

CREATE POLICY advance_policies_admin_write ON public.advance_policies
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_policies.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Table: advance_requests (employee requests)
CREATE TABLE public.advance_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  -- Request details
  requested_amount NUMERIC(20, 4) NOT NULL CHECK (requested_amount > 0 AND requested_amount < 1000000000),
  reason TEXT NOT NULL CHECK (LENGTH(BTRIM(reason)) BETWEEN 10 AND 1000),
  attachment_id UUID,
  
  -- Status lifecycle
  status TEXT NOT NULL DEFAULT 'SUBMITTED' CHECK (status IN ('SUBMITTED', 'PENDING_MANAGER_REVIEW', 'MANAGER_REVIEWED', 'PENDING_ADMIN_APPROVAL', 'APPROVED', 'REJECTED', 'DISBURSED', 'CANCELLED')),
  
  -- Manager approval (optional)
  manager_reviewed_at TIMESTAMPTZ,
  manager_reviewed_by UUID,
  manager_recommendation TEXT CHECK (manager_recommendation IS NULL OR (LENGTH(BTRIM(manager_recommendation)) BETWEEN 5 AND 500)),
  
  -- Admin approval
  admin_approved_at TIMESTAMPTZ,
  admin_approved_by UUID,
  approved_amount NUMERIC(20, 4),
  admin_approval_reason TEXT CHECK (admin_approval_reason IS NULL OR (LENGTH(BTRIM(admin_approval_reason)) BETWEEN 5 AND 500)),
  
  -- Disbursement
  disbursed_at TIMESTAMPTZ,
  disbursed_by UUID,
  disbursement_amount NUMERIC(20, 4),
  repayment_months INTEGER,
  first_installment_due_date DATE,
  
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
  FOREIGN KEY (company_id, rejected_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, cancelled_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, submitted_by) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX advance_requests_employee_scope ON public.advance_requests(company_id, employee_id, status, submitted_at DESC);
CREATE INDEX advance_requests_admin_scope ON public.advance_requests(company_id, status, submitted_at DESC);
CREATE INDEX advance_requests_company ON public.advance_requests(company_id);

-- RLS: Employees see own; managers see assigned employees (if configured); admin sees all
ALTER TABLE public.advance_requests ENABLE ROW LEVEL SECURITY;

-- Employee sees own
CREATE POLICY advance_requests_employee_select ON public.advance_requests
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
      WHERE e.company_id = advance_requests.company_id
        AND e.membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
        )
    )
    OR EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_requests.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Employee inserts own
CREATE POLICY advance_requests_employee_insert ON public.advance_requests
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
      WHERE e.company_id = advance_requests.company_id
        AND e.membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
        )
    )
  );

-- Admin sees all
CREATE POLICY advance_requests_admin_select ON public.advance_requests
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_requests.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Admin updates for approvals
CREATE POLICY advance_requests_admin_update ON public.advance_requests
  FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_requests.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- Manager can see assigned employees' advances (read-only for recommendations)
CREATE POLICY advance_requests_manager_select ON public.advance_requests
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.manager_assignments ma
      WHERE ma.company_id = advance_requests.company_id
        AND ma.manager_membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
            AND cm.status = 'active'
        )
        AND ma.employee_id = advance_requests.employee_id
        AND ma.ended_at IS NULL
    )
  );

-- Manager can update advance requests for manager review submission
CREATE POLICY advance_requests_manager_update ON public.advance_requests
  FOR UPDATE
  USING (
    status = 'PENDING_MANAGER_REVIEW'
    AND EXISTS (
      SELECT 1 FROM public.manager_assignments ma
      WHERE ma.company_id = advance_requests.company_id
        AND ma.manager_membership_id IN (
          SELECT cm.id 
          FROM public.company_memberships cm
          WHERE cm.user_id = auth.uid()
            AND cm.status = 'active'
        )
        AND ma.employee_id = advance_requests.employee_id
        AND ma.ended_at IS NULL
    )
  );

-- Table: Manager review records (audit trail for recommendations)
CREATE TABLE public.advance_manager_reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  advance_id UUID NOT NULL,
  manager_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  recommendation TEXT NOT NULL CHECK (LENGTH(BTRIM(recommendation)) BETWEEN 5 AND 500),
  status TEXT NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'APPROVED', 'REJECTED')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  UNIQUE (advance_id, manager_id),
  FOREIGN KEY (company_id, advance_id) REFERENCES public.advance_requests(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, manager_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX advance_manager_reviews_scope ON public.advance_manager_reviews(company_id, advance_id, manager_id);

ALTER TABLE public.advance_manager_reviews ENABLE ROW LEVEL SECURITY;

CREATE POLICY advance_mgr_reviews_manager_select ON public.advance_manager_reviews
  FOR SELECT
  USING (
    manager_id IN (
      SELECT cm.id 
      FROM public.company_memberships cm
      WHERE cm.user_id = auth.uid()
        AND cm.status = 'active'
    )
  );

CREATE POLICY advance_mgr_reviews_manager_insert ON public.advance_manager_reviews
  FOR INSERT
  WITH CHECK (
    manager_id IN (
      SELECT cm.id 
      FROM public.company_memberships cm
      WHERE cm.user_id = auth.uid()
        AND cm.status = 'active'
        AND cm.role = 'manager'
    )
  );

CREATE POLICY advance_mgr_reviews_admin_select ON public.advance_manager_reviews
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = advance_manager_reviews.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

COMMIT;

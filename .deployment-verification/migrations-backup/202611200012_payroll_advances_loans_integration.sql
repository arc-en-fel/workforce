-- Phase 5: Payroll Integration for Advances & Loans
-- Extends payroll_adjustments table with source linkage for deduction tracking
-- Date: 21 November 2026

BEGIN;

-- Extend payroll_adjustments category enum to include 'loan_repayment'
ALTER TABLE public.payroll_adjustments
DROP CONSTRAINT payroll_adjustments_category_check;

ALTER TABLE public.payroll_adjustments
ADD CONSTRAINT payroll_adjustments_category_check 
CHECK (category IN ('bonus', 'overtime', 'advance_recovery', 'loan_repayment', 'expense', 'fine', 'adjustment'));

-- Add source linkage columns to payroll_adjustments
ALTER TABLE public.payroll_adjustments
ADD COLUMN source_advance_id UUID,
ADD COLUMN source_loan_id UUID,
ADD CONSTRAINT fk_payroll_adj_advance FOREIGN KEY (company_id, source_advance_id) 
  REFERENCES public.advance_requests(company_id, id) ON DELETE RESTRICT,
ADD CONSTRAINT fk_payroll_adj_loan FOREIGN KEY (company_id, source_loan_id) 
  REFERENCES public.loan_applications(company_id, id) ON DELETE RESTRICT,
ADD CONSTRAINT chk_payroll_adj_source_exclusive 
  CHECK (
    (source_advance_id IS NULL AND source_loan_id IS NULL) OR
    (source_advance_id IS NOT NULL AND source_loan_id IS NULL) OR
    (source_advance_id IS NULL AND source_loan_id IS NOT NULL)
  );

-- Create unique constraints to prevent duplicate deductions
-- One deduction per advance per payroll period
CREATE UNIQUE INDEX payroll_adj_unique_advance_deduction 
ON public.payroll_adjustments(company_id, period_id, employee_id, source_advance_id)
WHERE source_advance_id IS NOT NULL;

-- One deduction per loan per payroll period
CREATE UNIQUE INDEX payroll_adj_unique_loan_deduction 
ON public.payroll_adjustments(company_id, period_id, employee_id, source_loan_id)
WHERE source_loan_id IS NOT NULL;

-- Create indexes for faster lookups
CREATE INDEX payroll_adj_advance_lookup ON public.payroll_adjustments(company_id, source_advance_id) WHERE source_advance_id IS NOT NULL;
CREATE INDEX payroll_adj_loan_lookup ON public.payroll_adjustments(company_id, source_loan_id) WHERE source_loan_id IS NOT NULL;

COMMIT;

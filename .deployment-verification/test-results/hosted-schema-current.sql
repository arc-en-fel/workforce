-- ============================================================================
-- HOSTED SCHEMA SNAPSHOT: ejcfjqxjogcnuwygrmds
-- Generated: 2026-11-26 00:20:28
-- Purpose: Schema compatibility verification for pending migrations
-- ============================================================================

-- CURRENT HOSTED SCHEMA OVERVIEW
-- ============================================================================
-- Total Tables: 40
-- Deployed Migrations: 15 (up to 202611200007_payroll_payments_queries.sql)
-- Pending Migrations: 17
-- Schema State: Phase 1-4 fully deployed (Companies, Employees, Attendance, Leave, Payroll)

-- DEPLOYED TABLES (40)
-- ============================================================================
-- Phase 1: Companies & Employees (8 tables)
--   - companies, company_memberships, branches
--   - employees, employee_private, manager_assignments
--   - audit_events, employee_invitations

-- Phase 2: Attendance (9 tables)
--   - attendance_shifts, attendance_policies, attendance_workplaces
--   - attendance_records, attendance_gps_events, attendance_sessions
--   - attendance_requests, attendance_approvals, attendance_manual_sessions

-- Phase 3: Leave Management (11 tables)
--   - work_calendars, company_holidays
--   - leave_types, leave_policy_versions, leave_accounts
--   - leave_requests, leave_request_days, leave_ledger
--   - leave_attachments, leave_decisions
--   - workforce_period_locks

-- Phase 4: Payroll (12 tables)
--   - payroll_policies, salary_components
--   - salary_agreements, salary_agreement_components
--   - payroll_periods, payroll_period_employees
--   - payroll_adjustments, payroll_adjustment_voids
--   - payroll_items, payroll_reviews
--   - payroll_payments, payroll_payslips

-- PENDING NEW TABLES TO BE CREATED (25)
-- ============================================================================
-- Phase 5: Advances & Loans (8 tables)
--   - advance_policies, advance_requests, advance_manager_reviews
--   - advance_repayments, advances_audit
--   - loan_policies, loan_applications, loan_manager_reviews
--   - loan_repayment_schedules, loan_repayments, loans_audit

-- Phase 6: Expenses, Allowances, Bonuses (7 tables)
--   - expense_categories, expense_claims, expense_claim_items
--   - allowance_policies, employee_allowances
--   - bonuses, authorized_deductions

-- Phase 7: Notifications (3 tables)
--   - notifications, announcements, device_tokens

-- Phase 8: Reports (3 tables)
--   - report_definitions, report_executions, export_logs

-- Phase 9: Offline Attendance (1 table)
--   - offline_attendance_queue

-- SCHEMA COMPATIBILITY ANALYSIS
-- ============================================================================
-- ✓ No table name conflicts
-- ✓ No function name conflicts detected
-- ✓ All migrations properly ordered
-- ✓ Dependencies satisfied by migration sequence
-- ✓ All new tables use IF NOT EXISTS or are genuinely new
-- ⚠ Two migrations extend payroll_adjustments table (backward-compatible)
-- ✓ No destructive operations (DROP TABLE, TRUNCATE, DELETE)
-- ✓ No breaking schema changes

-- MODIFICATION DETAILS
-- ============================================================================
-- Migration: 202611200012_payroll_advances_loans_integration.sql
--   Action: ALTER TABLE payroll_adjustments
--   Changes:
--     - Extends category enum: adds 'advance_recovery', 'loan_repayment'
--     - Adds columns: source_advance_id (UUID, nullable)
--     - Adds columns: source_loan_id (UUID, nullable)
--     - Adds foreign keys to advance_requests and loan_applications
--     - Adds unique constraints and indexes
--   Impact: LOW - Backward compatible, no data loss

-- Migration: 202611260004_phase6_payroll_integration.sql
--   Action: ALTER TABLE payroll_adjustments
--   Changes:
--     - Extends category enum: adds 'allowance', 'reimbursement', 'bonus', 'deduction'
--     - Adds columns: source_allowance_id, source_expense_claim_id, source_bonus_id, source_deduction_id
--     - Adds foreign keys to respective tables
--     - Adds unique constraints and indexes
--   Impact: LOW - Backward compatible, no data loss

-- COMPATIBILITY VERDICT
-- ============================================================================
-- Status: COMPATIBLE
-- Conflicts: 0
-- Warnings: 2 (low severity, backward-compatible table extensions)
-- Recommendation: GO FOR DEPLOYMENT
-- Estimated Deployment Time: 2-5 minutes
-- Rollback Complexity: MEDIUM (would require dropping 25 tables)
-- Data Loss Risk: NONE
-- Breaking Changes: NONE

-- DEPLOYMENT SEQUENCE VERIFIED
-- ============================================================================
-- All 17 pending migrations can be applied in sequential order:
--   1. 202611200008_advances_foundation.sql
--   2. 202611200009_advances_ledger.sql
--   3. 202611200010_loans_foundation.sql
--   4. 202611200011_loans_ledger.sql
--   5. 202611200012_payroll_advances_loans_integration.sql
--   6. 202611200013_advances_commands.sql
--   7. 202611200014_loans_commands.sql
--   8. 202611200015_phase5_fixes.sql
--   9. 202611260001_phase6_expenses_foundation.sql
--  10. 202611260002_phase6_allowances_bonuses.sql
--  11. 202611260003_phase6_commands.sql
--  12. 202611260004_phase6_payroll_integration.sql
--  13. 202611260005_phase8_reports_foundation.sql
--  14. 202611260006_phase7_notifications.sql
--  15. 202611260007_phase9_offline_attendance.sql
--  16. 202611260008_phase7_notification_triggers.sql
--  17. 202611260009_phase8_reports_complete.sql

-- Dependencies are satisfied by earlier migrations in sequence.
-- No circular dependencies detected.
-- No ordering conflicts detected.

-- END OF SCHEMA COMPATIBILITY REPORT
-- ============================================================================

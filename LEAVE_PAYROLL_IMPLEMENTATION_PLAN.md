# Leave and payroll implementation plan - 20 November 2026

All migrations and Edge changes remain local. Preserve existing migrations and place additive changes after the pending manual migration. Use source backups in `.tools/change-backups/leave-payroll-20261120`. Do not calculate or record real employee salaries.

1. Verify current hosted schema/migration state read-only; record missing capabilities and explicit business-policy gates.
2. Implement versioned leave policies, company calendar, employee assignments/accounts, immutable balance ledger, request-day reservations, scoped multi-step decisions, cancellation and effective attendance overlay. Test the foundation on isolated PostgreSQL before Flutter integration.
3. Add Employee/Manager/Admin leave overview, policy/account/calendar configuration, server preview, request/document upload, review/history and cancellation. Hide unavailable backend operations behind a clear readiness message.
4. Implement effective-dated salary agreements and explicit company payroll rules. Calculate monthly/daily/hourly draft line items with exact numeric arithmetic, server-approved attendance/leave, versioned source snapshots and visible exceptions. Block finalization on incomplete rules or unresolved inputs.
5. Add explicit review/finalization transitions, immutable results, linked adjustments, recorded payments/partial allocations/reversals, private payslip metadata and authenticated PDF generation/download.
6. Add role-aware Payroll/My Salary screens and navigation without removing existing Geo/Attendance routes. Manager salary access stays denied by default; no hidden salary data in team views.
7. Run all Flutter, SQL/RLS, upgrade and concurrency suites; type-check/test Edge code. Use only isolated fixture data for new writes. Verify old-backend readiness screens on the existing emulator and build the configured architecture-specific APK.
8. Update TASKS, exact feature/business-rule coverage, migration review, Android acceptance steps and deployment prerequisites. Stop before shared schema/Edge/Storage deployment.

## Explicit policy decisions for local implementation

Use a validated allowlist of company-configured rules rather than executable client formulas. Leave quantities are exact full/half days. Calendars and eligibility are explicit; policy versions and request-day snapshots retain the rule that was used. Multi-year or ambiguous policy ranges must be rejected unless explicitly supported and tested. Accrual/carry/expiration are auditable server commands with deterministic source keys, not a hidden unconfigured cron job.

Payroll requires explicit monthly divisor/proration, weekly-off/holiday payment treatment, rounding precision, overtime rule, cutoff and statutory-readiness acknowledgement before finalization. Test-only fixtures may sign off their synthetic settings. No default statutory deductions or bank transfer execution. Compensation inputs after finalization require linked, audited adjustments; finalized snapshots do not change.

## Deployment gate

Check all pending migrations including manual attendance, compare reviewed hashes, verify an appropriate recoverable database/Storage backup and restoration procedure, obtain explicit user approval, then separately deploy and test with authorized test-only records. Local tests and APK success do not prove hosted readiness.

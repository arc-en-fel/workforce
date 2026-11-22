# Leave and payroll feature gap - 20 November 2026

## Evidence and existing implementation

The current task explicitly authorizes local leave/payroll implementation, superseding PLAN.md's historical phase hold. Existing Auth, memberships, employee/branch scope, command receipts, audit, attendance/GPS and corrections are reused. The previous 74 Flutter / 15 concurrency tests form the regression baseline. There are no leave, salary, payroll, payment or payslip migrations/screens yet; Home exposes disabled future-module labels. The manual attendance migration is local and must be checked against current hosted catalogs before integration.

PagarBook authentication was an exploration boundary. The supplied workflow analysis and reference inventory describe request/review/payroll organization, not verified internal business rules. No private API or proprietary asset is used.

| Capability | Starting status | Dependency |
| --- | --- | --- |
| Auth / company / HR / manager assignment | Implemented | Existing hosted schema |
| GPS / Admin marking / correction decisions | Implemented | Seven existing migrations |
| Employee manual punch pairs / Admin review | Local implementation; deployment pending verification | 202611180001 |
| Leave policies, balances, ledger, request/calendar/review | Missing | Company/employee scope, work calendar |
| Effective paid/unpaid leave attendance | Missing | Approved leave and preserved attendance evidence |
| Salary agreements / payroll policy / deterministic calculations | Missing | Effective attendance + approved business rules |
| Payroll review/finalization / immutable source snapshots | Missing | Readiness gates and source checks |
| Recorded payments / reversals | Missing | Finalized payroll, exact decimals |
| Private PDF payslips / My Salary | Missing | Finalized snapshots, Storage/Edge deployment |

## Rules confirmed by this task

Company/employee isolation, current manager scope, no self approval, transactional/idempotent commands, immutable audit/evidence, exact server-side money, versioned agreements, explicit finalization, partial payment recording without transfers, own-employee payslip access, default-denied Manager salary access, and no hosted deployment without a verified backup/restore and explicit approval.

## Rules that require client sign-off

Actual leave types/entitlements, accrual timing, carry/expiry/negative balance, eligibility/notice/documents, half-day treatment, approval levels, weekly offs/holidays, monthly proration/divisors, daily/hourly eligible units, overtime authorization/rates, cutoff/rounding, adjustment definitions, applicable statutory treatment, and production finalization approval. No statutory rates are supplied or inferred.

Local fixtures may explicitly configure synthetic rules. Production policies receive no automatic seed values or automatic sign-off. Any unsupported formula must be rejected or remain an explicit readiness blocker; no silent fallbacks.

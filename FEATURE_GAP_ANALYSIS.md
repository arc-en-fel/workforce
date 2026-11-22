# Workforce feature gap analysis

17 November 2026. Source inspection precedes implementation. The latest user
request authorizes dashboard, attendance, GPS and correction/approval expansion;
older Phase-1-only statements in PLAN.md/TASKS.md are historical.

## Existing architecture

Flutter uses feature folders, repository interfaces, ChangeNotifier session
state, GoRouter and reusable Material widgets. Supabase provides Auth, RPCs and
PostgreSQL RLS. Three deployed migrations match the local migration inventory.
All eight existing hosted structural security checks passed during this review.
There is no Git repository in this working directory; edited files must have
local backups before modification.

Existing staff, branches, access, invitation and recovery code is retained.
Public client configuration already targets ejcfjqxjogcnuwygrmds; privileged keys
must never enter Flutter or the APK.

## Classification before this milestone

"Verified" means the stated automated scope, not physical-device or full
production acceptance. Historic docs report 35 Flutter tests; current execution
results are recorded separately after changes.

| Feature | Classification | Code/schema evidence and gap |
| --- | --- | --- |
| Authentication, recovery, invitations | Partially implemented | Working repositories, Auth screens and invite-employee Edge Function; full device/recipient acceptance still pending |
| Admin/Manager/Employee access | Partially implemented | Route guards, membership checks, company RLS and assigned/own scope; real-device acceptance incomplete |
| Staff CRUD and assignments | Partially implemented | Employee screens, secure commands and SQL tests exist; imports/documents/extended HR not present |
| Branch management | Fully implemented and verified within existing SQL/widget scope | Branch screens, save_branch command, RLS and validation; preserve |
| Dashboard | Partially implemented | get_dashboard exposes directory counts and recent staff; attendance/action overview absent |
| Company switching | Partially implemented | Authorized membership selection exists; preserve in expanded shell |
| Attendance records and manual marking | Missing | No attendance tables, RPCs or screens |
| GPS check-in/check-out | Missing | No location dependency, permission flow, evidence or geofence enforcement |
| Corrections and approvals | Missing | No attendance-specific requests, decisions or evidence history |
| Attendance policies and shift duration | Missing | Existing company/branch timezone only |
| Shifts/rosters/calendar | Missing | No operational scheduling schema or UI |
| Leave/balances | Missing | No leave records/policies; do not display fabricated leave counts |
| Payroll/salary/payslips | Missing | No salary engine, finalized payroll or payment records |
| Loans/advances | Missing | No associated persistence or UI |
| Expense/fine workflows | Missing | No associated persistence or UI |
| Attendance reporting | Missing | No attendance history/filtering yet |
| General reports/exports | Missing | No report/export module |
| Work/field operations | Missing | No task/customer/visit module |
| Notifications | Backend only for invitation email | Existing invitation email is not a general notification center |
| Broadcasts | Missing | No recipient/delivery/read-state module |
| Reviews and goals | Missing | No domain models or workflows |
| Company settings | Partially implemented | Organization metadata and branch/access administration exist; attendance policy UI absent |

No existing attendance screen is classified as implemented merely from a button
or product-plan entry. PagarBook internal equivalence remains unverified because
reference access stopped at login.

## Current implementation boundary

Implement additive attendance storage, role-secured commands, immutable punch
evidence, manual statuses, corrections/decisions, history/filtering, foreground
GPS punches, workplace policy and dashboard integration. Existing authentication,
company rows, accounts, HR data and invitation behavior must be preserved.

Future leave, payroll, roster scheduling, broadcast and finance tiles are
unavailable or hidden. Unmarked attendance is not automatically absence. A GPS
coordinate is location evidence, not employee identity proof.

## Post-implementation status — 17 November 2026

The earlier table is the inspected baseline before this milestone. Current classification:

| Feature | Current classification | Verification boundary |
| --- | --- | --- |
| Dashboard and navigation | Fully implemented and verified for this milestone | Real repository queries; role routing/widget tests; hosted SQL summaries |
| Manual attendance, list/filter/history | Fully implemented and verified for this milestone | PostgreSQL/RLS/hosted tests; real Flutter repository and form tests |
| Corrections, approvals, cancellation and audit | Fully implemented and verified for this milestone | Self-approval/assignment checks, concurrent decisions and evidence retention tested |
| Foreground GPS and location exceptions | Partially implemented/verified acceptance | Backend and Flutter implementation complete; automated/hosted tests pass; physical permission/GPS acceptance pending |
| Attendance policies and branch geofences | Fully implemented and verified for this milestone | Admin RPC authorization, persistence and policy form validation tested |
| Duration-based shift templates | Backend only, configured by attendance policy UI | Provides expected/max duration; not a scheduling/roster implementation |
| Leave, roster scheduling, payroll and remaining tools | Missing/planned | Disabled or hidden; no placeholder statistics or fake operations |

Existing authentication, staff, branch, access and invitation functionality is preserved. Final Flutter analysis is clean; 51 tests, 11 concurrency scenarios, three hosted attendance suites and 18 structural security checks pass. Original business/account fingerprints match before and after deployment. See docs/ATTENDANCE_IMPLEMENTATION_REPORT.md for exact limits and artifacts.

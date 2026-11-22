# Employee Management, Attendance and Payroll — Development Plan

Prepared: 5 November 2026 (Asia/Calcutta). Updated: 8 November 2026. Status: **Phase 1 implemented, hosted backend deployed, and first company/Admin activated; remaining acceptance tracked in [TASKS.md](TASKS.md).**

This document preserves the original requirements and proposed full-product design. Flutter code, Phase 1 migrations and local tests are implemented. The hosted backend and configured Android artifact are verified; Demo Company and its first verified Admin are activated, with browser password sign-in and dashboard API access confirmed. Staff email flows, signed-in Manager/Employee acceptance and platform device testing remain pending. The later user request authorizes Phase 1 authentication, role interfaces and employee management only. Phase 2 remains on hold until Phase 1 end-to-end acceptance. All other architecture choices and business features below remain proposals unless explicitly confirmed. See [README.md](README.md) and [docs/backend.md](docs/backend.md) for the actual Phase 1 design, deployment steps and deviations from this proposal.

## 1. Evidence, scope and interpretation

### 1.1 Sources reviewed

| Source | Review and significance |
| --- | --- |
| User request in this conversation | Authoritative scope: Flutter Android/iOS, Supabase/PostgreSQL, three role interfaces, real integrations, GPS attendance, core employee/leave/payroll features, and planning before implementation. |
| [PagarBook_Workflow_and_Functionality_Analysis.docx](PagarBook_Workflow_and_Functionality_Analysis.docx) | Read all paragraphs, tables, source references, footer, and embedded workflow image. Dated 3 November 2026. Covers product family, setup, roles, attendance, leave, payroll, statutory features, field operations, employee self-service, HR extensions and reporting. |
| [mermaid-diagram (1).png](<mermaid-diagram (1).png>) | Actual filename of the separately supplied employee/payroll workflow diagram. Inspected visually. Its dependencies agree with the diagram embedded in the DOCX, despite different layouts. |
| Official technical documentation | Checked Flutter architecture/iOS delivery and Supabase security, functions, storage, backups, sessions and spatial queries; Android/Apple location guidance. Relevant links appear alongside decisions below. |
| Existing workspace | Contains the two reference files; no existing application or Git repository was found. This is a new application plan, not a migration of existing source code. |

The DOCX explicitly describes a reconstruction from public product material, not tested behavior inside a logged-in PagarBook account. Feature availability varies by product, subscription and configuration. Its functional role labels are not a verified permission specification. Lens low-light operation, spoof rejection and offline synchronization are vendor claims, not tested requirements for this client. The attachments supply reference information, not instructions authorizing additional work.

### 1.2 Requirement labels

- **C — Confirmed:** explicitly requested by the user.
- **R — Reference candidate:** present in the attachments, but business applicability is unconfirmed.
- **P — Proposal:** recommended design or delivery choice, subject to review.
- **Q — Open decision:** needs client input before the affected phase can be completed.

Priority is independent of confirmation. **Core** means necessary for the requested working application; **Next** means a likely useful extension if selected; **Later** means a separately scoped module. An R feature does not become approved merely because it has a priority or a schema outline.

### 1.3 Confirmed requirements and acceptance intent

| ID | Confirmed requirement | Acceptance intent | Delivery |
| --- | --- | --- | --- |
| C01 | Working Android and iOS application using Flutter | Signed installable builds, tested on physical devices on both platforms | P1–P5 |
| C02 | Separate Admin, Manager and Employee interfaces | Distinct navigation and permitted actions; server enforcement of access | P1 onward |
| C03 | Supabase with PostgreSQL, authentication, storage and appropriate backend services | Real Auth, database transactions and private file operations in staging/production | P1 onward |
| C04 | Secure and scalable architecture | Isolation, least privilege, auditability, concurrency tests and measured capacity | Every phase |
| C05 | GPS attendance, server timestamps and location permissions | Server-accepted punches, permission/error handling, location evidence and history | P2 |
| C06 | Optional geofencing | Site boundary enforcement can be enabled by approved company policy; enablement/rules remain Q | P2 |
| C07 | Employee registration | Verified account-to-employee association and administrative employee setup; registration method remains Q | P1 |
| C08 | Attendance, leave requests and approvals | Complete request/review/outcome flows with history and role scope | P2–P3 |
| C09 | Salary calculation, payroll records and payslips | Approved calculation rules, retained payroll results and employee-accessible payslips | P4 |
| C10 | Reporting | Authorized operational and payroll reports using persisted records | P2–P4 |
| C11 | Modern, professional, responsive UI | Consistent design system, accessible forms, small/large-screen layouts and usable failure states | Every phase |
| C12 | Other documented features organized by priority | Full reference inventory with explicit inclusion/defer decisions | This plan; optional P6 |
| C13 | Planning first; distinguish assumptions; wait before implementation | Deliver this file and approval questions; stop before Phase 1 | This deliverable |

### 1.4 Full reference feature inventory

The core rows below contain confirmed categories, but their detailed business behavior remains unconfirmed. Scope decisions should select individual capabilities, not entire PagarBook product names.

| ID / DOCX section | Functional requirements extracted | Proposed priority and disposition |
| --- | --- | --- |
| R01 / Business setup | Business account access; individual staff creation; CSV/XLSX import; groups/units/supervisors; category and employment details; extensive custom employee fields; documents | Core: essential employee fields, units and scope. Next: bulk import and document centre. No automatic requirement for 50+ fields. |
| R02 / Roles and product family | Owner/admin, HR/payroll operator, supervisor, employee, field employee; business switching; web/desktop dashboard | Core: the three requested roles. Q: separate HR/payroll capability, multiple companies, web console or separate app binaries. |
| R03 / Business setup and time rules | Fixed/flexible shifts, rosters, weekly offs, fixed/optional holidays, grace periods, late/early rules, breaks, working hours, overtime; regular/contractual/pay-per-work staff | Core proposal: fixed shifts including overnight handling, weekly offs, company holidays and hours. Next: roster UI, flexible shifts, breaks and approved overtime. Required wage/shift types must be selected before scope freeze. |
| R04 / Attendance methods | Manual marking/corrections, selfie with time/location, geofences, face kiosk on phone/tablet, dedicated attendance/access-control hardware | Core: requested GPS, optional geofence, auditable correction route. Next: authorized manual/bulk entries or selfie evidence if needed. Later: face recognition, liveness and hardware integrations. |
| R05 / Attendance exceptions | Present, absent, paid leave, half-day, overtime, fines; missed punches, duplicates, overnight shifts, offline capture/conflicts | Core: derived statuses, exception queue, duplicates, overnight correctness and approved corrections. Q: half-day thresholds, penalties and offline policy. Offline verified capture is not implied by vendor claims. |
| R06 / Leave and on duty | Leave types, dates/session/reason, balances/status, approval, category-specific policy, optional holidays, carry-forward, lapse, encashment, compensatory leave, multiple approval levels; on-duty away from normal site | Core: types, balances, paid/unpaid requests and one review level proposed. Next: on-duty, accrual/carry-forward, comp off, encashment and escalation if selected. |
| R07 / Salary structures and payroll | Daily, weekly, monthly, hourly and task/piece-work pay; components, allowances, deductions, overtime, incentives, attendance review, arrears, reimbursements, leave encashment, salary holds/release, unpaid leave, fines, advance recovery | Core: selected pay basis, components, approved adjustments, review and finalization. Monthly salary is only a planning assumption. Next: additional wage engines and selected adjustments. No assumed statutory rates or penalty formula. |
| R08 / Financial functions | Advances/early salary, loans and repayment schedules, reimbursement claims and settlement, cashbook receipts/payments/cash flow | Next: claims and advances if needed. Later: full loans and cashbook. Core accepts authorized adjustment lines with provenance, not an implied loan/claim subsystem. |
| R09 / Payments and self-service | Offline payment records, supported online/bulk payouts, disbursement status, salary holds, payslip download/share, payment history, year-to-date statements | Core proposal: payment recording and PDF payslips; Q: publication timing, partial payments and holds. Later: payment execution and banking integration. Recording UPI/cash/cheque does not execute a transaction. |
| R10 / Statutory functions | PF, ESI, professional tax, labour welfare fund, TDS, challans, Form 24Q, Form 16, investment declarations/proofs, gratuity and minimum-wage support | Separate discovery and sign-off. Applicable mandatory payroll obligations can block release or move into core; automation and filing are not assumed. |
| R11 / Employee self-service | Personal attendance, salary, payslips, leave, holidays, documents, loans, reports, YTD, daily work entries and tasks | Core: confirmed attendance/leave/payroll self-service and holidays. Remaining screens follow selected modules. |
| R12 / Geo field operations | Assigned customers/sites/tasks/visits, location/movement/stops/time, route history/distance, photographs/custom forms, customer OTP, task templates, battery and connectivity/location interruption visibility | Later, separate field-operations product scope. Foreground attendance does not authorize continuous location tracking. |
| R13 / Geo sales operations | Customers, SKUs/categories, orders, quantities, prices, discounts, taxes, staff assignment/statuses, collections, partial payments, proof/methods, receipt customization | Later, separate orders/collections scope and accounting/reconciliation design. |
| R14 / Additional HR | Offer/appointment letters, asset assignment/recovery, performance templates/feedback, KPI/KRA goals, attendance scorecards, recruitment/jobs/applicants, birthdays/anniversaries, broadcasts | Later or selected Next modules. Core account disabling and employment end dates do not imply a full HR suite. |
| R15 / Sessions and exits | Review/revoke logins, employment exit, access closure, asset return, full-and-final settlement | Core: sign-out, membership disabling and employment end dates. Next: device-session management and exit checklist. Full settlement needs separate payroll/legal rules. |
| R16 / Reports | Daily attendance/punches/hours/leave; salary/payments/advances; muster/wage/salary/attendance registers; staff/new joiners/exits; routes/tasks; pending actions/workforce cost; Excel exports/custom dashboards | Core: attendance, leave, payroll/payment and staff summaries with CSV/PDF exports proposed. Next: requested registers/XLSX/YTD; field reports only with field modules. |
| R17 / Unverified account-level behavior | Registration/recovery/business switching; permissions/escalation; attendance conflicts; payroll locking/reopening/corrections/payment failure; loan settlement; HR screens; APIs/audit/export/deletion; subscription billing/limits/renewals/entitlements | Resolve relevant operational decisions in section 12. SaaS billing, marketing/demo website and PagarBook subscription entitlements are not requested deliverables. |

### 1.5 Workflow extracted from both diagrams

1. Configure staff, organizational scope, shifts, leave and salary policies.
2. Capture attendance/work evidence.
3. Route exceptions through manager review; accepted corrections return to attendance processing.
4. Combine resolved attendance with approved leave and, if selected, on-duty records to produce final attendance.
5. Combine final attendance with approved earnings/deductions and selected claims/advances.
6. Calculate and review payroll before finalization.
7. Execute a payment **or** record an externally made payment, depending on approved scope.
8. Expose payslips/payment history and reports. Attendance reports are available independently of payroll completion.

The diagrams do not specify rejection, withdrawal, self-approval, escalation, cutoff locking, reopening, partial/failed payments or payslip publication timing. State machines in section 5 are proposed answers to those gaps, not claims about PagarBook behavior.

## 2. Proposed core boundary and non-functional requirements

### 2.1 Planning assumptions requiring confirmation

| ID | Proposed assumption | Consequence if rejected |
| --- | --- | --- |
| A01 | One client-owned legal company at launch, potentially several branches; every business row still has company scope | Multi-entity operations require entity-specific policy, administration and payroll scope. |
| A02 | One Flutter app with Admin, Manager and Employee shells | Separate apps require additional packaging, release pipelines and QA, while sharing modules. |
| A03 | Admin-created employee plus invitation/verified activation; no open self-assignment of roles | Public registration requires pending approval, abuse prevention and onboarding rules. Login channel remains open. |
| A04 | Foreground online GPS punches; offline/unreliable GPS becomes a visible exception request | Offline automatic acceptance needs a separate trust/conflict model; field tracking adds background permissions and privacy work. |
| A05 | Fixed shifts and monthly salary first, only if they cover the pilot population | Daily/hourly/task wages or flexible schedules must move into core if the company uses them. |
| A06 | One manager approval level; Admin resolves escalation; nobody approves their own request | Multiple levels or independent finance approval require explicit routing and staffing. |
| A07 | Record external salary payments; do not execute transfers in the first release | Payout execution requires a provider, secure approvals, webhooks and bank reconciliation. |
| A08 | English first; localization-ready strings; company currency and timezone explicitly configured | Additional languages/localized documents and multiple currencies need expanded QA. INR, India and Asia/Kolkata are not assumed company facts. |
| A09 | Basic attendance/leave/payroll/staff reports; CSV exports and server-generated PDF payslips | Prescribed registers, XLSX layouts and accounting exports require approved samples. |
| A10 | Client supplies and signs off applicable wage/statutory rules with its payroll adviser | Production payroll is blocked until obligations are met through an approved implementation or verified external calculation/import. |

No assumption permits removing a confirmed feature. Approval of monthly-only or online-only scope must be explicit before development relies on it.

### 2.2 Proposed measurable quality targets

The user confirmed security, scalability and professional UI; the numeric targets below are design budgets for approval and testing, not platform guarantees.

| Area | Proposed requirement / acceptance target |
| --- | --- |
| Capacity | Size initial tests for 1,000 active employees, 10 branches, and 300 punch requests within one minute. Confirm actual workforce/growth/peak distribution; test 2× agreed peak. |
| Responsiveness | On an agreed reference device/network: ordinary API reads and punch commits p95 ≤2 seconds, excluding location acquisition; ordinary screens usable within 3 seconds. Measure GPS acquisition separately and offer a recoverable timeout. |
| Payroll throughput | 1,000 employee draft calculations within 5 minutes through bounded batches; PDF/export jobs asynchronous. Confirm benchmark with actual policy complexity and hosting size. |
| Availability | Proposed 99.9% monthly application availability objective, with monitored maintenance windows and a documented attendance exception procedure for outages. Validate dependency/hosting budget before committing an SLA. |
| Correctness | No duplicate accepted punch, leave debit, finalized regular payroll or payment record from a repeated command. All financial results reproducible from versioned inputs. |
| Authorization | Deny by default; company, employee and manager-scope checks on API, RPC, storage, exports and jobs; no critical/high unresolved security defects at launch. |
| Privacy | Collect location at punches only in core; explain purpose; restrict precise coordinates, salary, banking and identity documents separately. Client defines retention, residency and access rights. |
| Recovery | Proposed database RPO ≤15 minutes/RTO ≤4 hours with a suitable backup/PITR plan; storage-object RPO ≤24 hours/RTO ≤4 hours. Confirm affordability and whether document recovery needs tighter targets; prove via restore drill. |
| Accessibility/UI | Screen-reader labels, logical focus, text scaling to 200%, adequate contrast, touch targets, no status conveyed solely by color, usable compact phone and tablet layouts. |
| Compatibility | Agree minimum Android/iOS versions using actual employee devices; pin supported Flutter/Dart/plugin versions at implementation and verify OS/store requirements again before release. |
| Maintainability | Feature modules, typed contracts, source-controlled migrations, automated checks, documented policy versions and no manual production schema drift. |
| Observability | Correlated request/job IDs, structured errors, security/audit events, queue depth/failed-job alerts and dashboards; redact tokens, banking details and raw location from general logs. |
| Data lifecycle | Defined onboarding, account recovery, transfers, offboarding, retention/export/deletion and legal-hold handling. Never cascade-delete payroll when an account is removed. |

## 3. Proposed system architecture

### 3.1 Runtime boundaries

```mermaid
flowchart TB
  subgraph Mobile[Flutter application on Android and iOS]
    UI[Admin / Manager / Employee interfaces]
    VM[Feature view models and application use cases]
    REPO[Repositories and platform services]
    UI --> VM --> REPO
  end
  REPO --> AUTH[Supabase Auth]
  REPO --> API[Authenticated reads and transactional RPC commands]
  REPO --> EDGE[Supabase Edge Functions]
  API --> DB[(PostgreSQL: RLS, constraints, policies, audit)]
  EDGE --> API
  DB --> OUTBOX[Durable outbox and job records]
  OUTBOX --> WORKER[Bounded document / export / notification workers]
  WORKER --> STORAGE[Private Supabase Storage]
  WORKER --> MSG[Approved email / push providers]
  REPO --> STORAGE
  AUTH -. verified identity .-> API
  DB -. metadata and access checks .-> STORAGE
```

- **Flutter:** presentation, forms, navigation, location capture and limited local state. Client totals are previews; the server is authoritative for salary, permissions, approval and attendance acceptance.
- **Supabase Auth:** authentication, recovery, verified identity and sessions. Authentication does not grant company membership or payroll authority.
- **PostgreSQL:** operational data, company isolation, RLS, effective policies, constraints and atomic commands. Payroll uses deterministic server-side decimal calculations.
- **Edge Functions:** authenticated entry points for invites, document access/orchestration, notifications and future external providers. Forward caller identity to user-scoped database operations; never turn a caller-supplied company/employee ID into privileged access.
- **Private Storage:** payslips and approved employee/evidence documents; authorization comes from metadata and policies. Never make payroll documents public.
- **Outbox/jobs:** commit requested side effects with the business transaction, then perform them with retries. Payroll finalization succeeds independently of a later PDF or notification retry.
- **Realtime:** optional refresh hints only. Re-fetch authorized data after reconnect; correctness must not depend on receiving a realtime message.

Flutter's separation of UI, view models, repositories and services informs the proposed mobile layers. Domain/use-case classes are added where business workflows warrant them. [Flutter architecture guide](https://docs.flutter.dev/app-architecture/guide)

Use database functions for atomic data operations and restricted privileges for callable functions. Supabase supports calling PostgreSQL functions via RPC. [Supabase database functions](https://supabase.com/docs/guides/database/functions)

Edge Functions have CPU, memory and execution limits. Process payroll/PDF/export jobs in bounded chunks with durable state; benchmark rendering early. If the chosen PDF renderer cannot operate within those limits, introduce a managed worker only after validating the need and cost. [Edge Function limits](https://supabase.com/docs/guides/functions/limits)

### 3.2 Mobile code organization and dependencies

Proposed layout after implementation is authorized:

```text
apps/mobile/lib/
  app/                 bootstrap, environment, router, role shells, theme
  core/                errors, secure session persistence, network, shared UI
  features/
    auth/ organization/ employees/ attendance/ leave/
    approvals/ payroll/ payslips/ reports/ settings/
      presentation/    views, view models, UI state
      domain/          models, application use cases, repository contracts
      data/            Supabase repositories, serialization, platform adapters
supabase/
  migrations/          ordered DDL, constraints, indexes, RLS and RPCs
  functions/           orchestration/integrations and bounded workers
  tests/               SQL/RLS/concurrency and function integration tests
docs/                  decisions, policy examples, runbooks, API contracts
```

Proposed libraries: official Supabase Flutter client, Riverpod for state/dependency injection, go_router for navigation, and maintained location/secure-storage adapters. These are recommendations, not locked versions. Phase 1 must verify maintenance, licenses, platform support and compatibility before pinning dependencies. Do not add a second general backend framework until a demonstrated requirement needs it.

Local persistence holds encrypted session material and minimal non-sensitive cache/drafts. Clear user-scoped caches on logout/company change and expire them. Do not persist a whole team payroll database on devices. A downloaded payslip is an explicit user action; disclose that an exported copy leaves app access control.

### 3.3 Environments, delivery and operations

Use separate development, staging and production Supabase projects/configuration, credentials, storage and provider settings. Local Supabase/PostgreSQL and synthetic fixtures are appropriate for automated tests; all acceptance flows must also run against actual staging services. No mock runtime data is shipped as a substitute for integration.

Keep client-owned Supabase, Apple/Google developer, email/SMS/push and signing accounts. Public project URL/publishable key can be in mobile configuration; privileged keys and provider secrets stay in backend secret storage and CI secret stores. Never put them in Dart assets or Git.

CI checks Flutter formatting/static analysis, unit/widget tests, database migration/RLS tests, functions and integration tests, dependency/secret scanning, and signed build artifacts. Use versioned migrations with backward-compatible expand/migrate/contract changes so installed app versions continue working during rollout. Take and verify backups before material data migrations; rollback application releases independently of irreversible data changes.

This workspace is Windows. iOS compilation, signing and release require macOS/Xcode, using a client Mac or hosted macOS CI, plus physical iPhone testing and Apple account access. Android can be built on the current platform once its toolchain is configured. [Flutter iOS release guide](https://docs.flutter.dev/deployment/ios)

## 4. User roles and authorization design

### 4.1 Proposed access matrix

All rights require active membership in the relevant company. “Own” means the employee record securely linked to the authenticated account; “team” means explicit active manager scope. Admin is a business role, not a database superuser.

| Capability | Admin | Manager | Employee |
| --- | --- | --- | --- |
| Company/site/policy setup | Manage | Read applicable operational policies | Read applicable policies/holidays |
| Invite staff, assign roles/scopes, disable access | Manage with audit; cannot remove last active Admin | No by default | No |
| Employee directory | Company-wide | Minimal assigned-team work fields | Own profile; wider directory only if selected |
| Private identity/bank/documents | Authorized Admin with purpose-based access | No by default | Own permitted fields/files |
| Salary structures and draft payroll | Company-wide payroll authority | No by default | No draft payroll; own published salary details |
| Capture ordinary GPS punch | Own, only if linked to an employee | Own | Own |
| View attendance | Company-wide | Assigned team and permitted dates | Own |
| Precise GPS evidence | Authorized attendance administrators | Only where expressly approved for team review | Own evidence |
| Submit leave/correction | Own if employee-linked; administrative correction separately audited | Own; propose team corrections if authorized | Own |
| Approve leave/correction | Escalation/company scope; no self-approval | Assigned scope; no self-approval | No |
| Close attendance / finalize payroll | Authorized Admin | Submit team readiness; no final payroll authority | No |
| Record/reverse salary payment | Authorized Admin | No | Read own published payment history |
| Payslip | Company access where authorized | Own if employee-linked | Own published versions |
| Reports/exports | Authorized company datasets | Operational team reports, without salary/private fields | Own selected reports |
| Audit/security/settings | Authorized Admin | Own decisions/status only | Own account settings |

Admins and managers who are also employees have a “My records” entry using the same employee rules. Switching UI context cannot grant broader access. If separate HR/payroll/finance operators are needed, introduce named capabilities and finance approval separation without granting full Admin access.

### 4.2 Server security controls

1. Enable RLS on every exposed business table; revoke unnecessary grants and deny anonymous business access. Derive identity from validated authentication, and check current active membership, employee linkage and scope for each operation. Policies also protect exports and views. [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security)
2. Use current database permissions as authority. Roles in user-editable metadata are never trusted; cached JWT role information is only a UI hint. Disabling membership must immediately stop business access. Sensitive payroll/security commands additionally validate session status and required MFA assurance. Supabase sessions/token expiry need explicit configuration and testing. [Supabase sessions](https://supabase.com/docs/guides/auth/sessions)
3. Put private personnel fields, coordinates and financial data in separately authorized tables. Row policies alone do not mask individual fields in a readable row. Use safe projections, column grants and invoker-context views as appropriate.
4. Revoke direct client writes to raw timestamps, approval outcomes, leave balances, payroll totals, payment ledgers and audit tables. All such changes use narrow commands with ownership, scope, state and version checks.
5. Prefer invoker functions where possible. Any necessary definer function has an explicit actor check, schema-qualified references, fixed empty search path, restricted owner and explicit execution grants; revoke default public/anonymous execution. Do not expose generic SQL or arbitrary-table mutation functions. [Function security](https://supabase.com/docs/guides/database/functions)
6. Enforce tenant-safe relationships through composite company foreign keys, not just application validation. Validate every uploaded object and related record belongs to the same company and subject.
7. Use private buckets and storage policies. An authenticated download endpoint re-checks entitlement on each request; a direct signed URL only checks entitlement at issuance and remains usable until expiry. Choose authenticated delivery if immediate revocation is required; otherwise use a short approved URL TTL and avoid putting links in logs/notifications. [Storage access control](https://supabase.com/docs/guides/storage/security/access-control)
8. Require MFA for administrators and payroll finalization as a proposed security baseline; agree employee authentication and recovery. Rate-limit authentication, invite, punch, export and administrative endpoints. Establish an audited first-Admin bootstrap and emergency recovery process.
9. File uploads use size/type/content checks, non-guessable names, quarantine/scanning before availability, and an explicit allowed-document list. Storage policies prohibit client overwrite/delete of accepted evidence, finalized payslips and published exports; replacements use new object paths. Retention deletion is a restricted audited job, not a client action. Do not collect national identity or banking data without a business requirement.
10. Audit privileged changes, approved corrections, policy versions, role changes, export creation, payroll transitions and payment reversals. Audit reads of especially sensitive documents where practical. Business users cannot edit audit records; an external restricted audit sink can strengthen tamper resistance if required.

Proposed transfer behavior: old managers lose access when their scope ends; new managers see operational records within the employee's applicable assignment dates. Pending earlier requests are explicitly reassigned by an Admin. Broader historical visibility and temporary delegation require client confirmation.

## 5. Business workflows and integrity rules

### 5.1 Registration and employee lifecycle

Admin creates employment record → assigns branch, manager scope and effective policies → invitation to verified contact → employee activates identity → server links the invitation to that exact record → employee sees own shell. Duplicate employee codes/contact associations are detected. A user cannot choose an Admin role or attach themselves to an existing employee by guessing an ID.

Keep identity, membership and employment separate. Staff may exist before login, and an Admin may not be an employee. Employment can end while retained payroll remains accessible only under the agreed offboarding policy. Disabling access, rehires, identity relinking and account recovery are audited actions. Rehire creates a new employment record linked to the same identity where appropriate; it does not overwrite previous employment history.

### 5.2 GPS attendance and optional site geofence

1. Employee opens Attendance and initiates a check-in/out. Explain why location is requested and request foreground access at this point.
2. Obtain a fresh location fix with coordinates, horizontal accuracy and device-reported capture time. Handle denied/permanently denied permission, approximate/reduced accuracy, disabled location, timeout and poor signal with actionable errors and an exception-request path. Other self-service remains usable.
3. Send event type, random idempotency key, location evidence and expected attendance state. Do not accept an employee ID as authority for an ordinary self-punch.
4. Server validates identity, employment status, policy, assigned site/shift, freshness/accuracy constraints, idempotency and transition. PostgreSQL assigns authoritative `received_at`; device time is evidence only.
5. If enabled, server checks the allowed site geofence using meter-based spatial distance. Proposed rule: accept when measured distance ≤ radius and accuracy is within approved tolerance; borderline/uncertain fixes go to retry or review. Client must approve radius, accuracy ceiling, freshness window and boundary policy; no default 100-meter radius is silently adopted.
6. Commit raw punch, evidence, session update, attendance revision and audit/outbox changes atomically. Respond with accepted event ID, server time, work date, next allowed action and any warning.
7. On a timeout, retry the same command key or query its outcome. Never create a fresh punch just because the response was lost.

Geofencing here is a server check at a user-initiated punch, not continuous OS region monitoring. PostGIS geography and spatial indexes are the proposed implementation. [Supabase PostGIS](https://supabase.com/docs/guides/database/extensions/postgis)

Android distinguishes foreground/background and approximate/precise access; implementation must handle the actual granted permission and current target-SDK requirements. [Android location permissions](https://developer.android.com/develop/sensors-and-location/location/permissions)

iOS should use When In Use authorization for this proposed flow; reduced accuracy and permission changes must be handled. [Apple location authorization](https://developer.apple.com/documentation/bundleresources/choosing-the-location-services-authorization-to-request), [Apple location accuracy](https://developer.apple.com/documentation/CoreLocation/CLLocationManager/desiredAccuracy)

GPS is evidence, not proof of physical presence. Device integrity/mock-location signals may flag anomalies but cannot guarantee spoof prevention. Device-reported fix time can also be altered. Selfies, device binding or attestation require a separately agreed fraud model and privacy assessment.

Proposed core is online attendance. Offline attempts may be saved as clearly labeled local exception drafts with claimed time; they do not become automatically accepted punches after reconnection. The server records submission time and an authorized reviewer decides the requested effective interval. The same exception mechanism covers staff without suitable phones if the company approves that process.

### 5.3 Time interpretation and corrections

- Store instants in UTC using `timestamptz`; determine `work_date` from the assigned shift and site IANA timezone. A shift crossing midnight belongs to its scheduled start date. Do not group by UTC calendar date.
- Permit one open attendance session per employee. Core has check-in/check-out; break transitions can be added only with agreed rules. Validate concurrent requests with employee/session locks and constraints.
- Keep missing checkout or ambiguous overnight records unresolved. Do not invent a checkout or automatically charge a fine. Maximum shift duration, grace windows and manual resolution require policy decisions.
- Derive absence only after the applicable scheduled period/cutoff, considering hire/end dates, weekly offs, holidays and approved leave. Lack of a punch at 09:00 is not immediately a final absence.
- Raw punches are immutable. Corrections produce approved revisions with requested times/status, reason, actor and decision evidence. Separate observed data from approved effective work time.
- Requests follow `draft → submitted → approved | rejected | withdrawn`. Draft can be local; only submitted requests reserve balances or enter approval queues. An approved request can transition to `cancelled` only through a separately authorized cancellation command/decision; its original approval remains in history. Rejecting a request leaves original attendance unchanged.
- Approvers cannot decide their own request, including Admins. Route to another authorized approver; if none exists, the client must nominate an exception authority before the workflow is enabled.

### 5.4 Leave and attendance closure

Leave request → validate dates/segments, employment, policy, overlaps and balance → reserve allowance → manager decision → atomically consume or release reservation → update attendance revision → notify employee. Lock the employee/type/period leave account so two simultaneous requests cannot overspend the same balance. Use compensating ledger entries on cancellation; never directly overwrite a balance. Cancellation also changes the effective day segments to cancelled and releases overlap occupancy exactly once, while retaining original requests/approvals. Effects on closed/finalized payroll follow the period rules below.

Core supports approved paid/unpaid leave and selected full/half-day segments once rules are confirmed. Accrual frequency, joining proration, weekends/holidays/sandwich rules, negative balances, carry-forward and lapse are policy decisions. Advanced rules move into core if the client needs them for correct balances.

Attendance closure is separate from payroll approval. Before closing a payroll period, resolve missing punches, pending requests and shift/policy gaps or explicitly defer them with an authorized reason under an agreed rule. Closure freezes eligible attendance revisions for payroll. Reopening before payroll finalization is audited and invalidates existing calculations/review. After finalization, approved corrections create linked adjustment inputs for a later or supplemental run.

### 5.5 Salary calculation, review and immutable results

The proposed monthly calculation is a framework, not an agreed formula:

```text
eligible contractual earnings = approved component rates × approved proration factors
gross earnings = eligible contractual earnings + approved variable earnings + arrears
net payable = gross earnings + approved reimbursements - approved deductions
outstanding payable = finalized net payable - net valid payment allocations
```

Define each component's basis, effective dates, payable units, proration/divisor, rounding and tax/statutory treatment. A loss-of-pay reduction must either be incorporated in proration or a deduction line, never applied twice. Record employer contributions separately from employee deductions and net pay. Reimbursements/adjustments have explicit classification; a salary hold affects disbursement eligibility, not earned gross salary.

The client must approve calendar-day/fixed-day/working-day divisor, paid leave/holidays, joining/exits, half days, overtime, incentives, arrears, negative net pay and statutory handling. No PF/ESI/TDS or other rates are inferred from the reference. The scope is software design; statutory obligations must be confirmed for the actual jurisdiction before production use.

Proposed run flow: `draft → calculating → review → approved → finalized`. Calculation failure records errors and may be retried; review can return to a new draft version. Approval records actor/version. Finalization verifies closed inputs, unchanged source versions, totals, required approval and uniqueness in one transaction.

- Freeze employee display/employment details, salary components, attendance revisions, leave effects, policy/rate versions, adjustment sources, calculation engine version and rounding decisions with each result.
- Use PostgreSQL decimal arithmetic; never binary floating point for payroll amounts. Serialize financial values consistently, such as decimal strings, across APIs.
- A changed input invalidates an unfinalized result and its approval. Finalized results and component lines are immutable. Corrections use linked supplemental/later adjustments; no silent reopening or overwriting of paid payroll.
- Finalized payroll is independent of PDF generation, publication and payment state. A failed PDF job retries without recalculating salary.

### 5.6 Payment records, payslips and reports

Proposed core records payments made outside the application: payee, amount, currency, method, effective payment date, recorded-at time, reference, actor and optional proof. Allocations relate payments to finalized payroll items. Repeated submission keys are idempotent. Partial payment support and overpayment handling require confirmation; proposed validation prevents allocation beyond payable amount.

Payment statuses are derived from net allocations (`unpaid`, `partial`, `paid`); reversal is an append-only compensating entry linked to the original record. A record is not evidence that a bank settled a transfer unless confirmed through an approved process. Salary hold/release and payment eligibility are separate from payroll calculation. Actual transfers would add provider requests, approval, signed webhooks, failure/retry controls and reconciliation in a later approved module.

Generate a versioned payslip PDF from the immutable payroll snapshot, retain its checksum/template version and publish according to the approved timing rule. Recommended default: publish after payroll finalization, with payment history shown separately. Do not imply “paid” merely because a payslip exists. Revise a published document by creating a linked version with a reason.

Reports specify company/scope, period, timezone, generation time, source version and permissions. Operational attendance reports can show live unresolved status; finalized salary reports use frozen results. Export jobs re-check access before delivery, expire output links, sanitize spreadsheet formula cells and omit unauthorized private fields. Report totals reconcile to source records.

## 6. PostgreSQL schema and relationships

### 6.1 Schema conventions

This is a proposed logical schema/data dictionary, not executable migrations. Create each group only in its delivery phase. Optional module tables in section 6.8 are design extension points, not approved work.

- Unless stated otherwise, every business table has `id uuid PRIMARY KEY`, `company_id uuid NOT NULL REFERENCES companies`, database-generated `created_at timestamptz`, and an actor membership reference where an action has an actor. Mutable configuration also has `updated_at timestamptz` and `row_version bigint` for optimistic concurrency. Immutable events/ledgers do not have normal edit/delete operations.
- Every company-owned referenced table has `UNIQUE(company_id, id)`. Child relationships use `(company_id, parent_id)` composite foreign keys, preventing cross-company links. Company-scoped natural keys include company ID. `auth.users` and global user profiles are the identity exceptions. Employment links to `company_memberships.id`; only membership/profile records link directly to the global Auth identity.
- In the tables below, `→ table` means a foreign key under those conventions; `?` means nullable; `date` is a business calendar date; `instant` means `timestamptz`; `period` means a half-open `daterange [from,to)`. UUID is the type for IDs/references unless otherwise specified.
- Codes, names, reasons, currency codes, IANA timezone and statuses are `text` with length/allowed-value checks. Booleans and integer counts/durations are typed explicitly. Status transitions are enforced by commands, not only a status check constraint.
- Money uses `numeric(18,4)` with explicit currency; rates use `numeric(18,6)` and quantities/leave units `numeric(10,4)`. Final display/settlement precision follows the approved currency/rule. Working durations use integer seconds or minutes with one documented conversion rule.
- Use `jsonb` for versioned policy configuration validated against a known schema and immutable evidence snapshots. Keep money, identities, dates, ownership, states and relationships in typed relational columns; no generic JSON payroll table.
- Used policy/rate payloads are immutable. Future changes create new versions; an audited supersession operation may shorten an open-ended old effective interval and insert the successor without changing already consumed historical coverage. Preserve the original range change in audit and the applicable range in payroll snapshots. Range changes obey period locks and invalidate any affected unfinalized calculations. Prevent overlapping active assignment periods with range exclusion constraints where applicable.
- Delete restrictions retain financial/attendance history. User/account removal follows a reviewed deidentification/detachment workflow; no automatic cascade from `auth.users` to business records. Soft status changes are not a substitute for the agreed personal-data retention/deletion process.

### 6.2 Identity, company, employment and file records — Phase 1, expanded as needed

| Table | Principal columns and relationships | Important constraints/access |
| --- | --- | --- |
| `companies` | `id`, legal/display names, country/jurisdiction codes, `currency_code`, `timezone`, `status`, operational settings | One configured company initially; no public company creation. Legal details confirmed by client. |
| `user_profiles` | `user_id PK → auth.users`, display name, locale, notification preferences | Global identity exception; user edits only allowed personal fields. No role or salary here. |
| `company_memberships` | `user_id? → auth.users`, `role` (admin/manager/employee), `status`, activated/disabled instants | Unique `(company_id,user_id)` when linked; active membership requires a user. Last active Admin protected; server-managed role/status. A disabled retained membership can be detached during approved account deletion. |
| `employees` | `employee_code`, `membership_id? → company_memberships`, work/display name, designation, employment category, hire/end dates, employment status | Unique `(company_id,employee_code)`; at most one active employment linked to a membership per company. Rehire retains old record. No bank/salary fields. |
| `employee_private` | `employee_id → employees`, required contact/address fields, emergency contact, optional protected identifiers/bank fields | One row per employee; restricted access. Sensitive banking/identity fields added only if selected; mask or encrypt per threat model. |
| `branches` | code/name, address, `timezone`, `holiday_calendar_id? → holiday_calendars`, status | Unique company branch code; branch is an organizational site, not another legal entity. |
| `departments` | code/name, status | Unique company department code. |
| `work_assignments` | `employee_id → employees`, `branch_id → branches`, `department_id? → departments`, effective `period` | No overlapping primary assignment for an employee. RLS and historical reports use effective assignment. |
| `manager_scopes` | `manager_membership_id → company_memberships`, `branch_id? → branches`, `employee_id? → employees`, effective `period` | Exactly one scope target; manager role validated. No implicit access to every branch. Direct reports and branch scope are explicit. |
| `invitations` | employee/member target, normalized verified-contact target, token digest, expiry/accepted/revoked instants, proposed role, invited-by membership | Single-use token, no plaintext invite secret retained; invite acceptance atomically links verified user and employment. No role selection by recipient. |
| `file_assets` | `employee_id? → employees`, bucket/object path, purpose, MIME, size bytes, checksum, classification, scan status, creator, retention/expiry | Unique object path; typed owners in payslip/export/request tables for those files. Generic personnel documents require employee owner and document type. Authorization checks metadata and object, not path alone. |

The employee membership link is optional before invitation. Historical employee records may link to the same retained membership; client decides whether departed/re-hired employees can retrieve earlier payslips. Manager-directory responses expose only selected `employees` work fields. If Auth-account deletion is approved, first disable membership/revoke access, detach its nullable user link and remove or deidentify the global profile under the retention policy, then remove the Auth user. Retain membership IDs for employment and audit relationships; do not delete payroll or cascade financial records. This workflow must be tested with the selected Auth-admin API and recovery requirements.

### 6.3 Policies, schedules and locations — Phases 1–2

| Table | Principal columns and relationships | Important constraints/access |
| --- | --- | --- |
| `attendance_policy_versions` | policy code, version number, effective `period`, timezone rule, grace/maximum-duration settings, GPS accuracy/freshness thresholds, geofence mode, versioned configuration | Unique company code/version; policy author/approval evidence. Explicit settings for absent/half-day outcomes; no active overlapping versions. |
| `shift_versions` | shift code/version, local start/end `time`, end-day offset `smallint`, expected minutes `int`, weekly workday configuration, effective `period` | Versioned fixed shift first; overnight end offset explicit. Break/flex rules only if selected. |
| `schedule_assignments` | `employee_id → employees`, `shift_version_id → shift_versions`, `attendance_policy_version_id → attendance_policy_versions`, effective `period` | No overlapping active core schedule; assigned policy/shift dates must cover assignment. Future rosters may add per-date overrides. |
| `holiday_calendars` | code/name, year or effective `period`, status | Assigned through branch; employee/category override is conditional extension. |
| `holiday_dates` | `calendar_id → holiday_calendars`, `holiday_date date`, name, paid/optional flags | Unique calendar/date/type; optional-holiday election requires a selected leave workflow. |
| `geofence_versions` | `branch_id → branches`, effective `period`, `center geography(Point,4326)`, radius meters `numeric`, enabled flag | Radius >0, versioned site geometry; GiST spatial index. Multiple allowed sites use assignments below. |
| `employee_site_assignments` | `employee_id → employees`, `branch_id → branches`, effective `period` | Explicit permitted attendance sites; default branch can be provisioned as an assignment. Server does not trust a client-selected site ID. |

PostGIS is proposed for geographic distances in meters and future site queries; install extensions in a dedicated schema. Version capture preserves which boundary was applied to a punch. [PostGIS documentation](https://supabase.com/docs/guides/database/extensions/postgis)

### 6.4 Attendance, requests and approvals — Phases 2–3

| Table | Principal columns and relationships | Important constraints/access |
| --- | --- | --- |
| `attendance_events` | `employee_id → employees`, event type, server `received_at instant`, source, idempotency key, payload digest, accepted policy/shift IDs, `work_date date` | Append-only accepted evidence; unique company/employee/idempotency key; same key with different payload rejected. Ordinary timestamp and employee are server controlled. |
| `attendance_locations` | `event_id → attendance_events`, point geography, accuracy meters, device fix time, optional device integrity signals, geofence version/result, computed distance | One per GPS event; stricter access and shorter retention than day summary. Manual corrections use their request source, not invented GPS. |
| `attendance_sessions` | employee, work date, opening event, closing event?, effective start/end instants, current revision reference | At most one open session per employee; chronological validity; event use unique where applicable. Derived state updated only by commands. |
| `attendance_days` | employee, `work_date`, current revision number, computed/resolution status, `payroll_period_id? → payroll_periods` | Unique company/employee/work date; current projection, not raw evidence. P2 can exist before payroll is configured. |
| `attendance_revisions` | `attendance_day_id → attendance_days`, revision number, source event/session/request IDs snapshot, worked/paid/unpaid/OT minutes, status, policy/shift/holiday snapshots, reason | Immutable; unique day/revision; current day points to exactly one revision. Source snapshot schema validates references and same-company ownership. |
| `employee_requests` | employee, request type (correction/leave; on-duty if selected), status, submitted/decided instants, assigned approver membership?, reason, idempotency key, row version | Common request envelope; exact subtype required; scope is rechecked at decision time. Assignment is not itself permission. |
| `attendance_correction_requests` | `request_id PK → employee_requests`, work date, requested start/end/status, original attendance revision?, explanation, evidence asset? | One correction payload per correction-type request; final values require approval. Cannot directly replace raw events. |
| `approval_decisions` | `request_id → employee_requests`, sequence, actor membership, decision, reason, decision time, expected request version | Append-only, unique request/sequence; single terminal decision per submitted revision; cancellation/reassignment audited separately. Multi-level approval steps are a later extension. |

P2 uses the request envelope for corrections; P3 adds leave subtypes. Enforce exactly one matching subtype per request with transactional validation and a deferred constraint trigger, avoiding unconstrained polymorphic `entity_id` relationships. An on-duty subtype is added only if selected.

### 6.5 Leave — Phase 3

| Table | Principal columns and relationships | Important constraints/access |
| --- | --- | --- |
| `leave_types` | code/name, paid flag, balance-required flag, allowed session units, active status | Unique company code; zero-balance/unlimited unpaid type is explicit. |
| `leave_policy_versions` | `leave_type_id → leave_types`, version/effective period, entitlement, accrual/carry/lapse rules if selected, unit/rounding, validated configuration | Immutable used version; approved entitlement rules. |
| `employee_leave_assignments` | employee, leave policy version, effective `period` | No overlapping policy assignment for the same employee/type. |
| `leave_accounts` | employee, leave type, entitlement period start/end, optional cached posted/reserved balances, last ledger version | Unique company/employee/type/entitlement period; locked during changes. Ledger is authority; cached totals reconciled. |
| `leave_ledger` | account, request?, entry kind, balance delta, reservation delta, effective date, source key, reversal-of entry? | Append-only; unique account/source/event key; reservation on submit, debit/release on approval, release on rejection, compensating entries on cancellation. |
| `leave_requests` | `request_id PK → employee_requests`, leave type, requested date range, total units, applicable policy snapshot | Leave-only subtype; split across entitlement periods/accounts explicitly when needed. |
| `leave_request_days` | leave request, work date, session segment, units, scheduled minutes, paid/unpaid minutes, leave account, effective state (reserved/approved/released/cancelled) | Unique request/date/segment; reject overlapping active employee/date/segment reservations under lock. Full-day conflicts with both half-day segments. Rejection/withdrawal releases reservations; approved cancellation releases effective occupancy with compensating ledger entries. |

Leave, correction and payroll commands validate overlapping effects. Approved paid leave and attendance cannot pay the same scheduled unit twice; precedence and partial-day reconciliation are versioned policy decisions.

### 6.6 Salary, payroll, payments and payslips — Phase 4

| Table | Principal columns and relationships | Important constraints/access |
| --- | --- | --- |
| `salary_components` | code/name, kind (earning/deduction/reimbursement/employer contribution), calculation basis, display order | Unique company code; allowlisted calculation types; arbitrary executable formulas prohibited. |
| `salary_agreements` | employee, effective `period`, pay basis, currency, payroll policy version, signed/approved metadata | No overlapping agreements; immutable once consumed. Monthly-only is conditional on scope approval. |
| `salary_agreement_lines` | agreement, component, rate/amount, quantity basis, proration/rounding rule | Unique agreement/component/sequence; approved changes create a new agreement/version. |
| `payroll_policy_versions` | code/version, effective period, pay frequency, cutoff/date rules, divisor, rounding, deduction ordering, statutory configuration reference | Client-approved rules; separate effective version and engine version. |
| `payroll_periods` | date start/end, frequency, attendance status (open/closed), closed-by/at, `input_revision bigint`, timezone/policy references | Non-overlapping regular periods per approved payroll group; initial group is whole company. Fixed lock order for closure/input mutation. |
| `payroll_runs` | period, run kind (regular/supplemental), revision, state, engine version, creator/reviewer/finalizer, source revision/hash, timestamps | One active regular draft per period and one finalized regular run per period; supplemental references original run and reason. Finalized rows immutable. |
| `payroll_items` | run, employee, currency, earning/reimbursement/deduction/employer totals, net payable, calculation status/errors | Unique run/employee; totals must reconcile to lines; no employee can be duplicated within a finalized regular run. |
| `payroll_lines` | item, component, quantity, rate, amount, basis/proration/rounding details, source adjustment? | Typed money and quantity; immutable after finalization. Employer contributions excluded from employee net deductions. |
| `payroll_input_snapshots` | item, snapshot schema version, employment/salary/policy/attendance/leave source IDs and versions, immutable JSON snapshot, checksum | Unique item/snapshot version; contains enough data to reproduce results even after retention of fine GPS evidence ends. Snapshot checksum does not alone replace access controls. |
| `payroll_adjustments` | employee, target period, optional original item, kind/component, amount, reason, source request/reference, approval state/actor, reserved-by draft run?, consumed-by finalized item? | Reserve approved entries during calculation; consume only in finalization transaction. Invalidated/abandoned drafts release reservations. Unique consumption; corrections to used entries require reversal/linked new adjustment. Covers core manual adjustments, not a full claims/loans module. |
| `payment_records` | employee, currency, amount, method, effective payment date, recorded-at/by, reference, proof asset?, idempotency key, original payment? and reversal reason | Append-only payment/reversal entries; command-level duplicate detection and no reversal beyond original net amount. Holds are optional separate instructions, not amount edits. |
| `payment_allocations` | payment record, payroll item, allocated amount, reversal-of allocation? | Same company/employee/currency; row-lock outstanding item balance; sum allocations bounded by valid payment amount and approved payable. |
| `payslips` | payroll item, version, template version, file asset, state (queued/generated/published/superseded/failed), published-at/by, previous payslip? | Unique item/version; immutable published artifact; document is based on finalized snapshot. Payment receipts/history remain separate. |

Partial payments can be represented without altering payroll. If the client selects salary holds, add `payroll_holds(item_id, amount, reason, placed_by/at, released_by/at)` with append-only hold/release events and atomic payment eligibility checks. Otherwise that workflow remains unavailable.

### 6.7 Operations and reporting — introduced with the relevant feature

| Table | Principal columns and relationships | Important constraints/access |
| --- | --- | --- |
| `audit_events` | actor/user/session reference, action, subject type/ID, time, reason, correlation ID, redacted change/provenance JSON | Append-only; retained independent of mutable application rows; no user-supplied actor/time. Referential subject type is a log label, not an authorization lookup. |
| `command_receipts` | actor membership, command type, idempotency key, payload digest, state, committed result IDs/version, created/completed instants | Unique company/actor/command/key; committed atomically with business effect. Replays validate current authorization before returning recorded outcomes; different payload with same key fails. Pre-membership invite activation uses a private token-digest/verified-user scope. Retain financial receipt keys with the related records. |
| `job_outbox` | event/job type, aggregate ID/version, idempotency key, payload, status, available-at, attempt count, lease/locked-until, last error | Inserted in same transaction as business change; unique job key; leases/backoff/dead-letter state and operator retry. At-least-once execution, idempotent side effects. |
| `notifications` | recipient membership, type, referenced request/payroll item, minimal message, created/read timestamps, delivery status | Recipient only; no sensitive salary/location in push body. In-app list is authoritative even if push fails. |
| `device_installations` | membership/user, platform, push token, token update/revocation instants | Only if push selected; one user association per active token; revoke/detach on logout and account switch. |
| `report_exports` | requester, report type, authorized scope/filters, snapshot/version, job status, file asset?, expiry | Server validates filters and rechecks requester scope at delivery; downloads follow the selected authenticated/signed-URL policy. |

Operational dashboards use indexed queries or secured views. Payroll summaries read finalized items, never a recalculation against today's rates. Add materialized summaries only after measured need, with explicit refresh/as-of timestamps and equivalent authorization.

### 6.8 Conditional extension schema

| Selected module | Additional relational entities and key relationships |
| --- | --- |
| Multi-level approvals/delegation | Approval routes → ordered steps → assigned approvers/delegations; version the selected route on each request and prevent self-approval at every step. |
| Claims/advances/loans | Expense claims → claim lines → evidence assets → approvals → payroll settlement allocations; advances/loans → disbursements → installments → recovery ledger linked to payroll lines. |
| Task/hourly/daily pay | Work entries/task completions → approved quantities/time → effective rate agreements → payroll lines; explicit pay-cycle/group and overtime policies. |
| Statutory automation | Jurisdictions → effective rule sets → employee registrations/declarations/proofs → calculation results → return/challan/export batches and submission acknowledgments. Detailed statutory schema requires specialist discovery. |
| Bank payouts | Payout batches → items/provider requests → immutable provider events → reconciliation records → payment allocations; provider IDs and webhook-event uniqueness. |
| Field operations | Customers/sites → tasks/visits/assignments → approved form definitions/responses/photos/OTP events; separate location-sample partitions and retention. |
| Orders/collections | SKU/category catalogue → orders/lines → tax/discount snapshots → collections/allocations/receipts; monetary/customer permissions separate from payroll. |
| HR suite | Letter templates/issued documents; assets/assignments/returns; review cycles/forms/feedback; KPI/KRA goals; jobs/applications; celebrations/broadcasts; exit cases/checklists/settlements. |
| Import/integrations | Import batches/rows/errors → validated transactional writes; integration credentials in secret store, mapping tables, external IDs, sync cursors and reconciliation logs. |
| Hardware/biometrics | Devices and revocable credentials → external event inbox → normalized attendance events; biometric enrollment/retention only after feasibility and authorization. |

### 6.9 Core entity relationship diagram

```mermaid
erDiagram
  COMPANIES ||--o{ COMPANY_MEMBERSHIPS : grants
  AUTH_USERS o|--o{ COMPANY_MEMBERSHIPS : authenticates
  COMPANIES ||--o{ EMPLOYEES : employs
  COMPANY_MEMBERSHIPS o|--o{ EMPLOYEES : links_identity
  EMPLOYEES ||--o{ WORK_ASSIGNMENTS : assigned
  BRANCHES ||--o{ WORK_ASSIGNMENTS : hosts
  COMPANY_MEMBERSHIPS ||--o{ MANAGER_SCOPES : receives
  EMPLOYEES ||--o{ SCHEDULE_ASSIGNMENTS : scheduled
  SHIFT_VERSIONS ||--o{ SCHEDULE_ASSIGNMENTS : defines
  EMPLOYEES ||--o{ ATTENDANCE_EVENTS : produces
  ATTENDANCE_EVENTS ||--o| ATTENDANCE_LOCATIONS : evidence
  EMPLOYEES ||--o{ ATTENDANCE_DAYS : summarizes
  ATTENDANCE_DAYS ||--o{ ATTENDANCE_REVISIONS : versions
  EMPLOYEES ||--o{ EMPLOYEE_REQUESTS : submits
  EMPLOYEE_REQUESTS ||--o{ APPROVAL_DECISIONS : reviewed
  EMPLOYEE_REQUESTS ||--o| LEAVE_REQUESTS : subtype
  EMPLOYEE_REQUESTS ||--o| ATTENDANCE_CORRECTION_REQUESTS : subtype
  LEAVE_REQUESTS ||--|{ LEAVE_REQUEST_DAYS : covers
  EMPLOYEES ||--o{ LEAVE_ACCOUNTS : holds
  LEAVE_ACCOUNTS ||--o{ LEAVE_LEDGER : balances
  EMPLOYEES ||--o{ SALARY_AGREEMENTS : compensated
  SALARY_AGREEMENTS ||--|{ SALARY_AGREEMENT_LINES : contains
  PAYROLL_PERIODS ||--o{ PAYROLL_RUNS : contains
  PAYROLL_RUNS ||--o{ PAYROLL_ITEMS : calculates
  EMPLOYEES ||--o{ PAYROLL_ITEMS : receives
  PAYROLL_ITEMS ||--o{ PAYROLL_LINES : itemizes
  PAYROLL_ITEMS ||--|| PAYROLL_INPUT_SNAPSHOTS : preserves
  PAYROLL_ITEMS ||--o{ PAYMENT_ALLOCATIONS : settled
  PAYMENT_RECORDS ||--o{ PAYMENT_ALLOCATIONS : allocates
  PAYROLL_ITEMS ||--o{ PAYSLIPS : documents
  FILE_ASSETS o|--o| PAYSLIPS : stores
```

This diagram shows major relationships only. Company-aware foreign keys and policy/audit/source links in the dictionary apply even where omitted for readability. A draft payroll item may temporarily lack its snapshot while calculating; the one-to-one snapshot requirement applies to completed calculations and finalization.

### 6.10 Constraints, indexes and transaction strategy

- Index foreign keys and common filters: membership `(user_id,company_id,status)`; manager scopes `(company_id,manager_membership_id)`; employee code/name lookup; attendance `(company_id,employee_id,work_date)` and `(company_id,received_at)`; pending requests `(company_id,status,assigned_approver_id)`; ledger `(company_id,account_id,effective_date)`; payroll `(company_id,period_id,state)`; jobs `(status,available_at)`; file ownership/purpose. Use partial indexes for pending/open states and GiST where range/spatial queries need it.
- Validate coordinate range, positive accuracy/radius, ordered date/time intervals, no negative durations, money/currency compatibility, and selected request/payment state transitions. SQL constraints backstop command checks.
- All writes affecting attendance/payroll inputs follow the same lock order: company/period gate, employee/account rows in stable order, then subject rows. Closure/finalization takes the same gates. For P2 before payroll periods exist, use the company/employee gate so later creation/closure cannot race an unguarded write.
- A mutation touching a closed but unfinalized period is rejected or processed by an explicit reopen command that atomically reopens closure, increments input revision and invalidates draft approval. Broad policy/holiday/salary changes identify every affected period under the gate; they cannot bypass this check. Finalized periods accept only separately linked correction/adjustment records.
- Batches capture a frozen input snapshot and source version under a short transaction, calculate against that snapshot, and compare versions at review/finalization. Do not hold a database transaction open while rendering a PDF or contacting a provider.
- Keep database authoritative command retries bounded. If a command committed but the response was lost, a durable command receipt lets the same authorized caller retrieve the original result; the same key with a different payload fails. Include actor/company/command type in idempotency scope, recheck current access on replay, and avoid retaining sensitive response bodies unnecessarily. Async command receipts refer to a durable job whose status can be queried; external side effects require their own provider/job idempotency keys.
- Restrict direct writes so neither REST nor a privileged worker can accidentally skip the same domain invariants. Service credentials can bypass RLS; worker code must still validate its job scope and use narrow domain procedures.
- Partition high-volume attendance/location/audit tables only after growth and query plans justify it. Retention jobs must preserve payroll snapshots and audit links. Avoid indexing every JSON field without a measured query need.

## 7. Backend command contracts

These are proposed API/RPC responsibilities, not implemented endpoints. All return structured error codes, a correlation ID, server timestamps where relevant and the new version/state. Commands carry idempotency keys; edits/decisions carry expected versions.

| Command | Caller and input | Atomic effect / key checks |
| --- | --- | --- |
| `invite_employee` / `accept_invitation` | Admin / verified recipient; target and single-use token | Membership/employee link; role cannot be chosen by recipient. Auth-provider side effects use a recoverable invite state. |
| `assign_employee_policy` | Admin; employee, version IDs, effective dates | Validate same-company policy/assignment intervals and closed-period rules; audit. |
| `record_attendance` | Employee-linked caller; event, GPS evidence, command key | Derive employee; assign server timestamp; validate transition/site/policy; append event and update projections atomically. |
| `submit_correction` | Employee or authorized team reviewer; requested interval/reason | Create request and preserve original evidence; validate affected period. |
| `submit_leave` / `withdraw_request` | Own employee; dates/type/segments | Validate overlap/balance, reserve/release ledger entries and create/transition request. |
| `decide_request` | Authorized scoped reviewer; request/version/decision/reason | Prevent self-approval; lock balance/day/period; apply decision and financial/time effect once; outbox notification. |
| `close_attendance_period` / `reopen_attendance_period` | Authorized Admin; period/version/reason | Resolve/block exceptions; freeze or explicitly invalidate source version and draft reviews. |
| `calculate_payroll` | Payroll-authorized Admin; period/run version | Capture inputs, schedule bounded work, store deterministic lines/errors; never trust client totals. |
| `approve_payroll` / `finalize_payroll` | Authorized Admin, MFA; run/version | Check maker/checker policy if selected; verify unchanged closed inputs; persist immutable result and PDF jobs. |
| `record_payment` / `reverse_payment` | Authorized Admin; finalized items/amount/reference | Validate currency, balances and duplicate keys; append allocations/reversals with audit; no bank transfer. |
| `publish_payslip` / `request_document_access` | Authorized Admin / entitled recipient | Enforce finalized data and publication status; generate access only for current entitlement. |
| `request_report_export` | Authorized role; allowlisted report/filters | Resolve server-side scope; create durable export job; recheck access before delivery. |

Common errors include `UNAUTHENTICATED`, `FORBIDDEN`, `OUT_OF_SCOPE`, `STALE_VERSION`, `INVALID_TRANSITION`, `LOCATION_UNAVAILABLE`, `GEOFENCE_REJECTED`, `LEAVE_CONFLICT`, `INSUFFICIENT_BALANCE`, `PERIOD_CLOSED` and `PAYROLL_INPUT_CHANGED`. The UI translates these into clear next actions without exposing database internals.

## 8. Screens, navigation and user experience

### 8.1 Major screens

| Area | Screens and navigation | Phase |
| --- | --- | --- |
| Shared access | Launch/session restore → sign-in → verify/invite acceptance → account activation; recovery; MFA for privileged users; expired session; disabled-account help; privacy/permission explanation | P1 |
| Shared account | Profile, preferences, notification inbox, help/support, sign-out; “My records” for employee-linked managers/admins | P1–P3 |
| Admin Home | Company overview, attendance totals, pending requests, exceptions and payroll readiness; restricted workforce-cost cards added with payroll | P1–P4 |
| Admin Staff | Search/filter/list → add/invite → employee work profile → assignment/policy history; separate authorized private-information and salary tabs; deactivate/end employment | P1, salary P4 |
| Admin Organization | Company details, branches/sites, departments, manager scopes and role administration; invite/recovery status | P1 |
| Admin Policies | Shifts/weekly offs, holidays, attendance rules, site/geofence setup, leave policy/entitlement, salary components/rates and version history | P1–P4 |
| Admin Attendance | Daily roster/month calendar → employee day/event evidence → missing-punch/exception detail → correction review → attendance-period closing checklist | P2, closure P4 |
| Admin Approvals | Pending/history filters → request details and evidence → approve/reject/reassign; action confirmation with reason where needed | P2–P3 |
| Admin Payroll | Periods → readiness/issues → run calculation → employee line detail/variance → review → approve/finalize → payslip generation/publication status | P4 |
| Admin Payments | Outstanding balances → record payment/reference/proof → allocation history → reversal details; optional hold/release if selected | P4 |
| Admin Reports | Staff, attendance, leave, payroll and payments filters → preview → export job/status/download; security/audit history restricted to authorized Admin | P2–P4 |
| Manager Home | Team present/absent/unresolved counts, today's pending approvals and team exceptions | P2 |
| Manager Team | Assigned staff list → permitted work profile/schedule → attendance calendar/day; no default salary, banking or private-document access | P1–P2 |
| Manager Approvals | Team leave/correction inbox → details/evidence → approve/reject; own requests route to another approver | P2–P3 |
| Manager Reports / Me | Scoped attendance/leave reports; personal employee interface for own attendance/leave/pay | P2–P4 |
| Employee Today | Current status, shift/site, check-in/check-out, location progress, accepted server time and exception action | P2 |
| Employee Attendance | Calendar/list → day and punch history → submit correction → request status/decision reason | P2 |
| Employee Leave | Balance/type explanation, holiday calendar → request dates/session/reason → review/submit → history/withdraw/cancellation request | P3 |
| Employee Pay | Published salary summary, payslip list → line detail/PDF download or intentional share; payment history shown separately | P4 |
| Employee More | Profile, notifications, help and optional document centre/claims/advances/on-duty/tasks as approved | P1 onward; optional P6 |

Proposed compact-phone navigation:

- Admin: **Overview · Staff · Attendance · Payroll · More**, with approvals/reports/settings accessible from Overview/More.
- Manager: **Overview · Team · Approvals · Reports · Me**.
- Employee: **Today · Attendance · Leave · Pay · More**.

Hide unavailable modules instead of showing placeholder features. Large-screen layouts use a navigation rail and master/detail lists where useful. Separate interfaces mean role-specific experiences; the proposed single binary needs explicit confirmation.

### 8.2 Critical navigation flows

```mermaid
flowchart LR
  LOGIN[Sign in / activate invitation] --> GATE{Active membership?}
  GATE -->|No| SUPPORT[Activation or recovery guidance]
  GATE -->|Admin| ADMIN[Company overview]
  GATE -->|Manager| MANAGER[Assigned team]
  GATE -->|Employee| EMPLOYEE[Today]
  EMPLOYEE --> PUNCH[Permission and location capture]
  PUNCH --> ACCEPT[Server confirmation and history]
  PUNCH --> EXCEPTION[Visible failure and correction request]
  EXCEPTION --> REVIEW[Authorized review]
  REVIEW --> HISTORY[Updated request and attendance history]
  MANAGER --> REVIEW
  ADMIN --> CLOSE[Resolve inputs and close attendance]
  CLOSE --> CALC[Calculate and review payroll]
  CALC --> FINAL[Approve and finalize]
  FINAL --> PAY[Record payments]
  FINAL --> PDF[Publish payslips per agreed rule]
  PAY --> REPORTS[Payment and payroll reports]
  PDF --> MYPAY[Employee Pay]
```

### 8.3 Design system and interaction requirements

Use a restrained company-branded palette, readable typography, consistent spacing, clear status chips and prominent next actions. Design for frequent attendance use: one clear attendance button, trustworthy confirmation, and no accidental double submission. Use accessible text explanations alongside status colors.

Every data screen needs loading, empty, error, retry, permission-denied, offline and stale-data states where relevant. Preserve draft form input after recoverable failures. Do not optimistically display a punch as accepted, a leave as approved, or a salary as paid before server acknowledgment. Labels distinguish “submitted,” “approved,” “included in payroll,” “published” and “paid.”

Deep links to requests/documents authenticate first and revalidate entitlement. Keyboard, screen-reader and large-text behavior are part of acceptance. Maps, charts and animations are used only where they improve the work; core GPS validation does not require a commercial map SDK.

## 9. Implementation phases and delivery estimates

### 9.1 Team and estimate assumptions

Planning estimate assumes one experienced Flutter engineer, one backend/Supabase engineer, a half-time QA engineer, part-time designer, and a client payroll/operations decision-maker available weekly. Implementation begins only after the explicit next instruction. Scope is the proposed core: one company, agreed fixed-shift/monthly rules, online GPS, basic leave, payment recording and basic reports, without field/hardware/banking/statutory-filing suites.

Estimated base duration is **16–22 calendar weeks including decision refinement and one full monthly shadow-payroll cycle**, with approximately **20% contingency (about 19–27 weeks total)** for integration, device and business-rule findings. This is a planning range, not a delivery commitment. A second full shadow cycle adds calendar time if it cannot overlap release preparation. One engineer working alone, delayed client inputs, multiple wage regimes or substantial statutory automation requires a new estimate. Store reviews and third-party account/provider approvals can extend the schedule.

### 9.2 Phase plan

| Phase | Indicative duration / dependency | Deliverables | Exit gate |
| --- | --- | --- | --- |
| **P0 — Confirm the business specification** | 1–2 weeks; current plan is the starting artifact | Resolve initial Q decisions; select core/reference features; payroll/leave example workbook; approve role matrix and UI flows; infrastructure ownership and release route | Written scope and policy owners; Phase 1 explicitly authorized; required P1 decisions answered |
| **P1 — Foundation, authentication and employee setup** | 2 weeks after P0 | Flutter project and real Supabase dev/staging setup; CI/migrations; membership/RLS; Admin/Manager/Employee shells; verified invitation/login/recovery; staff/sites/scopes; design system; initial policy records | Android and iOS installable development builds; real account → employee → scoped access flow; direct API isolation tests pass |
| **P2 — Working attendance pilot** | 3–4 weeks after P1 | Foreground GPS check-in/out, optional geofence configuration, server times, duplicate protection, assigned shifts/holidays, employee history, manager attendance, correction review, basic attendance report | Physical-device GPS/permission and concurrency tests pass; selected branch can capture/reconcile daily attendance with real backend records |
| **P3 — Leave and operational approvals** | 2–3 weeks after P2 | Approved leave policy, balance ledger, requests/overlap checks, approvals/withdrawals/cancellation rules, notifications inbox, team leave reporting, attendance interaction | Concurrent leave decisions are safe; balances reconcile; approved leave affects attendance correctly; no self-approval |
| **P4 — Payroll, payments and payslips** | 4–5 weeks after P3 and payroll-rule sign-off | Agreed salary engine/components, period closure, calculation issues/review/finalization, retained source snapshots, approved adjustments, payment records/reversals, PDF payslips, payroll/payment exports | Client-approved expected payroll cases match; retry/freeze/correction tests pass; full workflow works in staging on both platforms |
| **P5 — Production validation and release** | 4–6 weeks after P4; includes monthly-cycle observation | UAT, real-unit pilot, at least one full shadow payroll, migration/reconciliation, security/load/recovery checks, signed builds/store submission or agreed private distribution, runbooks and monitoring | Client signs payroll/operations acceptance; all launch criteria in section 11 pass; release separately authorized |
| **P6 — Selected extensions** | Estimate separately after selection | Additional wage/shift rules, imports/docs/claims/advances/on-duty, statutory automation, payouts, field suite, HR suite or hardware in independent increments | Each module has its own rules, schema/API review, security/privacy tests and acceptance criteria |

The first operational attendance build is expected around **5–6 implementation weeks after Phase 1 begins**, assuming P1/P2 scope is stable. It is a controlled attendance pilot; payroll production readiness comes after P4/P5. Each phase integrates with the real database rather than building a disconnected UI prototype.

Within each feature, implement a thin complete path: migration/constraints/RLS → server command/read model → Flutter screen/state → negative and end-to-end tests → staging review. Introduce security and testing alongside the feature, not only at the end.

### 9.3 Proposed reference-feature ordering after the core

1. **Operational convenience if needed:** CSV/XLSX staff import, document centre, on-duty requests, selected notification channels, roster/break/overtime rules and requested registers.
2. **Additional payroll needs:** actual daily/hourly/weekly/task wages, reimbursements, advances/loans, salary holds, arrears/encashment, exit settlement and advanced leave. Move any essential rule earlier rather than running incorrect payroll.
3. **Compliance and financial integrations:** agreed statutory engine/filings, accounting exports and bank payouts with specialist/provider support. Mandatory obligations cannot be deferred merely because automation is listed here.
4. **Separate business domains:** field routes/visits/tasks/orders/collections, HR recruitment/performance/assets and attendance hardware/biometrics.

### 9.4 Infrastructure and operating-cost decisions

Before procurement, size and obtain current quotes for Supabase compute/storage/egress/backup retention/PITR, staging isolation, email/SMS volumes, push provider setup, macOS CI/build minutes, error monitoring, document scanning, store accounts and support. GPS capture itself does not imply paid map services. Avoid a fixed monthly cost claim until active users, locations, document volume, recovery objectives and provider choices are known.

Client supplies account ownership and billing, a technical owner, payroll approver and authorized test users. The team supplies deployment runbooks, cost alerts, environment documentation and handover. No accounts or paid resources are provisioned by this planning task.

## 10. Implementation and testing strategy

### 10.1 Test layers and meaningful scenarios

| Layer | Coverage | Required evidence |
| --- | --- | --- |
| Domain/calculation tests | Approved salary/leave/attendance cases, effective dates, proration, decimal rounding, overtime only if selected, mid-period hire/exit, unpaid leave, holidays, negative-net handling and corrections | Independently checked expected outputs signed off by client's payroll owner; repeatable regression suite |
| Database constraints/RPC tests | Company FKs, status transitions, immutable events/results, overlapping assignments, leave ledger invariants, uniqueness, period locks and command idempotency | Tests against actual PostgreSQL/Supabase schema and transactions |
| Authorization tests | Admin/Manager/Employee; employee A vs B; assigned/unassigned team; company A vs B; inactive membership; transferred employee; forged IDs/roles; stale JWT; self-approval; direct REST/RPC/storage/export attempts | Explicit allowed/denied matrix, including tests that bypass the UI |
| Concurrency/retry tests | Simultaneous check-ins/outs, timeout after commit, repeated idempotency keys, conflicting keys/payloads, simultaneous leave reservations/decisions, correction vs close/finalize, double finalization, payment/allocation retries | One correct result, no duplicated debit/payment/result, and deterministic conflict/retry response |
| Flutter unit/widget tests | Form validation, role navigation, permission/error states, pending vs accepted status, reauthentication/deep links, accessibility semantics and responsive layouts | Automated targeted tests; reviewed screens on small and large displays |
| End-to-end staging tests | Real authentication → staff setup → GPS attendance → leave/correction approval → closing → payroll → payment record → payslip/report; account disable and recovery | Persisted records and artifacts from actual Supabase services on both platforms |
| Device/location tests | Physical Android/iOS devices; precise/approximate/temporary/denied/revoked permission, location off, poor accuracy, stale fix, outside/boundary site, flight mode, network switching, app killed/resumed, altered device clock/timezone, overnight shifts | Device matrix and recorded outcomes; emulator success alone is insufficient |
| File/document tests | Wrong-company file paths, access after role removal, expired links, rejected file types, quarantine failure, PDF formatting/page breaks, large values, non-ASCII names, report formula injection | Private access verified; generated PDF/CSV matches the immutable source |
| Performance tests | Agreed peak punches/reads, manager roster, report/export queue, 1,000-employee payroll baseline, RLS query plans and slow/failed worker recovery | Measured p95/throughput against agreed environment and realistic volumes |
| Security/recovery tests | Secret exposure, privilege escalation, insecure RPC/view/service-key use, API abuse, session/MFA behavior, dependency scanning, backup and object restore | No unresolved critical/high issues; restore runbook exercised and measured |

Test fixtures may use synthetic records in isolated databases. That is distinct from mocking production data sources: acceptance tests and shipped features always use real integrations. Never copy identifiable employee/bank/payroll data into developer laptops without an approved need and protection process.

### 10.2 Payroll acceptance examples to obtain

Obtain anonymized examples for a normal full period, unpaid leave, approved paid leave, weekly off/holiday, partial day, mid-period joiner/leaver, salary change, overtime where applicable, reimbursement/deduction, advance recovery if selected, payroll correction and partial/reversed payment if selected. Include the client's current payslip/register layouts and expected totals, with a documented rule for every difference.

For example, a **synthetic arithmetic test only** may specify a fixed 30-unit divisor, salary 30,000, 20 eligible units, additional earnings 1,000 and one deduction 500, yielding 20,500. This tests an explicitly configured rule and is not a proposed company wage policy or statutory calculation. Separate cases verify that unpaid time is not deducted twice and that every line rounds according to the agreed rules.

### 10.3 Migration and reconciliation

Inventory existing spreadsheets/software and data owner. Agree employee identifiers, current employment assignments, salary effective dates, opening leave balances, outstanding advances and historical payroll requirements. Import is optional until sources/volume are known, but production cutover must still have verified opening data.

If import is selected: provide template → dry-run validation and duplicate report → mapping approval → controlled staging import → count/total reconciliation → authorized production import with an audit batch ID. Validate dates, encodings, country/currency, employee mappings and no cross-company links. Do not silently overwrite existing employees or financial history. Retain original source and conversion report under the approved retention policy.

### 10.4 Pilot and shadow operation

Start with one representative branch or a client-approved small employee cohort covering the real roles and wage scenarios. Reconcile attendance daily against the current process. Track exception reasons and review turnaround, especially GPS accuracy and missing punches.

Run at least one full payroll cycle in parallel with the existing payroll process before making the new system authoritative; two cycles are preferred if rule complexity or first-cycle differences justify it. Explain and sign off every difference, including rounding. The shadow system must not trigger duplicate salary payments.

## 11. Release, maintenance and acceptance gates

### 11.1 Launch checklist

- Confirmed core flows work with actual Supabase services on signed Android and iOS builds, and the client accepts all three interfaces.
- Payroll rules/examples are approved, statutory responsibilities are covered, and shadow payroll reconciles. No unresolved critical payroll or authorization defect remains.
- RLS/Storage/RPC isolation and negative tests pass, manager/private-data separation is verified, and offboarding/recovery/MFA work as designed.
- All accepted punches carry server timestamps; retries, GPS failures, overnight shifts and correction review have known outcomes.
- Leave balances, attendance closure, payroll snapshots, payment allocations and published payslips reconcile.
- Performance targets are measured at the agreed scale; dashboards and job/error alerts have an identified responder.
- Database **and object-storage** restore drills pass within approved recovery targets. Supabase database backups include storage metadata but do not restore the actual Storage objects; object backup must be planned separately. [Supabase backups](https://supabase.com/docs/guides/platform/backups)
- Migration/opening balances are verified; support, outage attendance, payroll correction, lost-device, backup, restore and rollback runbooks are available.
- Client approves privacy notices, location disclosures, retention schedule, account lifecycle and app distribution. Complete the then-current Apple/Google privacy and review requirements before submission.
- Client owns production credentials/accounts, signs acceptance, and explicitly authorizes production release. No deployment authorization is assumed from approval of this plan.

### 11.2 After launch

Use staged rollout with a documented rollback build and compatible APIs. Monitor attendance rejection/error rates, unresolved exceptions, payroll variances, storage access errors, job failures and backup health. Agree support hours, severity response times, payroll cutoff support, escalation contacts and a maintenance budget.

Review dependencies/platform policies regularly, rotate secrets, rehearse restores, review privileged access and enforce retention. New wage/policy rules require effective-date versioning, reviewed examples and regression tests. The client needs a named operational owner; a deployed app alone is not an ongoing support arrangement.

## 12. Client decision and approval register

Questions are intentionally grouped by the phase they unblock. Not every later decision must be answered before foundational work, but the team must not implement dependent behavior using an unapproved assumption.

| ID / required by | Question requiring confirmation | Proposed starting point / accountable owner |
| --- | --- | --- |
| **Q01 / P1** | What is the legal company, country/state/jurisdiction, currency, business timezone, number of employees/branches, expected growth and peak punch load? Is multi-company operation needed? | One legal entity, explicit branch timezones, company isolation from day one. Client business owner. |
| **Q02 / P1** | Do separate interfaces mean one role-based app or separate app listings? Which device/OS versions and phone/tablet sizes must work, and how will employees receive the app? | One Flutter binary with three shells; agree public/private/managed distribution. Client IT/owner. |
| **Q03 / P1** | Email/password, email OTP, phone OTP or enterprise login? Invite-only or self-registration with approval? Do all staff have personal phones/contact methods, and who handles recovery and the first Admin? | Admin invitation plus verified activation; Admin MFA. Employee channel remains undecided. Client HR/IT. |
| **Q04 / P1** | Which managers can access which employees/branches and historical records? Is HR/payroll a separate capability? Who can view salary, banking, documents and precise location? Is independent payroll approval required? | Scoped managers without financial/private access; no self-approval; Admin handles escalations. Client owner/HR/finance. |
| **Q05 / P1** | Which employee fields/documents are necessary, who may edit them, and what data exists to import? How should transfers, contractors, rehires and employee exits work? | Minimal employment/contact fields; private data separated; immutable history. Client HR/data owner. |
| **Q06 / P1 and P5** | Who owns Supabase/cloud billing, Apple/Google accounts, signing keys, Mac/CI access and production support? What budget, deadline and staff availability are committed? | Client-owned accounts; separate staging/prod; agreed team from section 9. Client sponsor/IT. |
| **Q07 / P2** | What shifts/rosters, weekly offs, holidays, overnight rules, breaks, late/early grace, half-day thresholds, missing checkout and maximum-duration rules apply? | Fixed-shift core only if representative; unresolved exceptions require review. Client operations/HR. |
| **Q08 / P2** | Where is attendance allowed? Is geofencing enabled by site/employee? What radii, accuracy/freshness limits and boundary handling are acceptable? How should remote/on-duty staff and bad GPS be treated? | Foreground punch evidence, server geofence if enabled, review path for failed evidence. Client operations/HR. |
| **Q09 / P2** | Is online-only attendance acceptable? Who may submit manual entries, bulk attendance or offline corrections, with what evidence and cutoff? Are selfie/attestation controls actually required? | Offline drafts become approval requests; no automatic backdated accepted punches. Client operations. |
| **Q10 / P2–P3** | Who approves which request, who substitutes for absent managers, and what happens on transfer, rejection, escalation, withdrawal or approved cancellation? Who handles an Admin's own request? | One level, explicit reassignment, separate approver for own requests. Client HR/owner. |
| **Q11 / P3** | What leave types, entitlement year, accrual/joining proration, carry/lapse, paid/unpaid rules, half days, holiday/weekend/sandwich rules, negative balances, comp off and cancellation rules apply? Is on-duty needed? | Implement only the signed policy set; ledger/reservations regardless of complexity. Client HR/payroll. |
| **Q12 / P4** | Which pay bases and frequencies are used? What components, divisor/proration, rounding, joining/exit/salary-change rules, overtime, incentives, penalties and minimum/negative-net rules apply? | Monthly is provisional. Provide representative anonymized calculations before engine implementation. Client finance/payroll adviser. |
| **Q13 / P4** | What are attendance/payroll cutoffs and pay dates? Who closes, reviews, approves and finalizes? How are late approvals, retroactive changes, reopen requests, arrears and salary holds handled? | Separate attendance close and payroll finalization; immutable final result; later/supplemental adjustments. Client payroll owner. |
| **Q14 / P4** | Which statutory obligations apply, who calculates/verifies them, and must the app calculate, import, export or file them? What official registers/forms are required? | No inferred rates or filing promise; approved external values are possible only if client/adviser confirms completeness. Client finance/legal/payroll adviser. |
| **Q15 / P4** | Record payments or execute bank/UPI transfers? Are partial payments, holds/releases, payment proofs, reversals and independent finance authorization required? | Record external payments first; provider transfer integration separately scoped. Client finance. |
| **Q16 / P4** | When are payslips published, which format/language/branding is required, and what historical/YTD/payment information can employees see after leaving? | Publish finalized salary document; payment history separate; post-exit access explicitly defined. Client HR/finance. |
| **Q17 / P2–P4** | Which dashboards/reports/registers are required, at what scope, and in CSV/XLSX/PDF or accounting formats? Who can export them? | Core staff/attendance/leave/payroll/payment reports; request sample layouts. Client operations/finance. |
| **Q18 / P1 before sensitive live data; P5 final** | Required hosting region, privacy notices, document/GPS/payroll retention, deletion/employee data rights, sensitive access, backup RPO/RTO and acceptable signed-link lifetime? | Foreground-only location, least collection, private storage, explicit retention schedule; numeric recovery targets are proposals. Client IT/privacy owner. |
| **Q19 / P3 and P5** | Which languages and notification channels are needed? Who owns email/SMS/push configuration, delivery cost and support communications? | English/localization-ready, in-app notifications first; external channels selected by need. Client HR/IT. |
| **Q20 / P0 scope; P6 otherwise** | Which reference-only modules are actually wanted: docs/imports, claims/advances/loans, advanced wages/leave, field tracking/orders/collections, HR suite, cashbook, hardware/biometrics, web admin or integrations? | Select individual requirements from R01–R17; no blanket feature parity commitment. Client sponsor. |
| **Q21 / P5** | What is the migration cutoff, approved opening data, pilot cohort, shadow-payroll duration, acceptance authority and production support/rollback process? | Representative branch; at least one complete payroll cycle; signed reconciliation and release gate. Client operations/finance/IT. |

## 13. Risks and decisions that change the estimate

| Risk | Impact | Planned response |
| --- | --- | --- |
| Unknown wage/leave/statutory rules | Correct-looking UI can produce wrong pay | Signed policy examples before P4; specialist review; move mandatory rules into core. |
| Feature-parity expectations across all PagarBook products | Expands a payroll app into field sales, hardware and HR platforms | Use C/R/P labels and explicit optional-module scope decisions. |
| GPS reliability/spoofing or staff without phones | Attendance disputes and unusable punch flow | Physical-site pilot, configurable evidence quality, approved correction process; no promise of spoof-proof GPS. |
| Offline expectations | Conflicts with authoritative server-time acceptance | Approve online/exception model or separately estimate trusted offline workflow. |
| Broad/stale role access or service-key misuse | Employee/location/payroll data exposure | Current-membership checks, scoped commands, data separation and direct API negative tests. |
| Concurrent corrections and payroll changes | Lost updates, double balances or inconsistent final pay | Shared transaction gates, frozen snapshots, version checks, immutable finalization. |
| iOS signing/accounts/device gaps | Cannot validate or release both requested platforms | Secure Mac/CI and real iPhone access during P1, not at release week. |
| Missing opening data/client review capacity | Pilot and payroll reconciliation delayed | Early data inventory and named decision/acceptance owners. |
| Worker/provider outages | Delayed PDF, export or notification | Durable outbox, retries, idempotent workers, operator visibility; never repeat payroll/payment to regenerate a PDF. |
| Incomplete backup coverage or unsupported recovery targets | Irrecoverable documents/payroll evidence | Separate DB/object backups and restore drills; budget explicitly. |
| Multiple legacy mobile versions | Release breaks installed clients | Versioned contracts and backward-compatible migrations; staged rollout. |

## 14. Approval boundary and next action

The original planning handoff requested explicit Phase 1 authorization; the subsequent user request supplied that authorization. Continue Phase 1 verification and environment setup using TASKS.md. Later-phase business decisions remain tracked and must be resolved before their dependent work; Phase 1 authorization does not approve all reference features.

**Stop here. No application implementation, resource provisioning, database migration or deployment is authorized by this planning deliverable.**

## Authorized attendance expansion — 17 November 2026

The latest user request extends the original phase scope to dashboard, attendance, GPS and correction approvals. This milestone is implemented and deployed additively; existing Auth/HR data and behavior are preserved. See FEATURE_IMPLEMENTATION_ROADMAP.md and docs/ATTENDANCE_IMPLEMENTATION_REPORT.md. Payroll and the remaining modules stay in the future dependency roadmap. Physical Android acceptance is pending because no device was attached.

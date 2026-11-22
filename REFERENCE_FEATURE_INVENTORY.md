# Reference feature inventory

Review date: 17 November 2026 (Asia/Calcutta).

## Access and evidence

A clean automated Chrome session opened https://web.pagarbook.com/dashboard and
was redirected to https://web.pagarbook.com/login. No connected document/browser
session was available. Exploration stopped at authentication. No login attempt,
OTP request, cookie/token extraction, hidden API or proprietary source inspection
was performed. Evidence: .tools/research/pagarbook-access.json and
.tools/research/pagarbook-access.png.

The supplied DOCX explicitly describes public-source research, not a logged-in
walkthrough. The latest attachment contains text only; no PagarBook/Workforce UI
screenshots are accessible with that attachment. The workspace also contains a
workflow diagram, which is not screen-level evidence.

Evidence labels:
- OBSERVED: visible in the unauthenticated browser.
- PUBLIC DEMONSTRATION: visible on an official public product page, not exercised
  against a signed-in business account.
- DOCUMENTED: described in the supplied DOCX; not independently exercised.
- UNKNOWN: requires authorized screenshots or a walkthrough.

## Accessible module: sign-in

| Aspect | Observation |
| --- | --- |
| Purpose | Entry to the business application |
| Navigation | Dashboard URL redirects to /login |
| Layout | Product introduction, phone sign-in form and assistance information |
| Action | Continue button; not submitted |
| Fields | Country calling-code selector and numeric mobile-number input |
| Search/filter | None observed |
| Validation | No required HTML attribute; validation on submission not tested |
| Statistics/data | Public assistance and product information only |
| Employee operations | Not accessible |
| Approvals | Not accessible |
| Role behavior | Not accessible |
| Dependencies | Account authentication; subsequent steps unverified |

## Module inventory

All internal navigation paths, editable field constraints, actual approval
transitions, role differences and persisted results below remain UNKNOWN unless
explicitly stated otherwise. A menu label is not evidence that a workflow works.

| Module | Purpose / evidence available | Dependencies to verify |
| --- | --- | --- |
| Dashboard | PUBLIC DEMONSTRATION: workforce overview and pending work | Attendance, staff, approvals |
| Staff management | DOCUMENTED: employee records and organizational assignments | Company, identity, branches |
| Attendance | PUBLIC DEMONSTRATION: daily staff status and punch activity | Staff, time policy, shifts |
| GPS attendance | PUBLIC DEMONSTRATION: location-associated employee punches | Device permission, workplace policy |
| Shifts and rosters | DOCUMENTED: work schedules and time rules | Staff, calendar, attendance |
| Leave | PUBLIC DEMONSTRATION: type/date/reason request and supervisor review | Leave policy, balances, attendance |
| Salary/payroll | PUBLIC DEMONSTRATION: earnings, deductions and payout overview | Approved attendance, pay rules |
| Loans/advances | DOCUMENTED: requests and recoveries | Employee, approvals, payroll |
| Expense claims | DOCUMENTED: submission and settlement | Employee, approval, finance |
| Fines | DOCUMENTED: attendance-related adjustments | Policy, approvals, payroll |
| Reports | DOCUMENTED: attendance and payroll views/exports | Authorized underlying records |
| Work management | DOCUMENTED: assignments and completion | Staff, permissions |
| Notifications | UNKNOWN: delivery and read-state behavior | Domain events, recipients |
| Broadcast messages | DOCUMENTED: staff communication | Company/recipient scope |
| Reviews | DOCUMENTED: performance feedback | Reviewer assignments, templates |
| Goals | DOCUMENTED: objectives and progress | Staff, review cycles |
| Access management | PUBLIC DEMONSTRATION: supervisor scope and restricted salary visibility | Company membership and assignments |
| Company settings | DOCUMENTED: organization and policy configuration | Authorized company administration |

Public demonstrations inspected before reaching the login boundary:
- https://pagarbook.com/product/desktop-app/
- https://pagarbook.com/product/staff-app/

These show an overview-to-action organization and an employee self-service
orientation. They do not establish the authenticated application's exact
permissions, validation rules or database behavior. Workforce styling and code
will remain original.

## References needed for a complete comparison

Provide redacted screenshots or a walkthrough of:
1. Admin home/navigation and attendance date, branch and status filters.
2. A staff attendance detail, manual marking, correction submission and decision.
3. Employee GPS permission, successful punch and location-exception screens.
4. Manager scope, approval queue and denied-access behavior.
5. Shift/policy setup, overnight attendance and report export.
6. Each remaining module's form, validation error and completed result.

Do not include passwords, OTPs, session tokens or unnecessary employee/pay data.

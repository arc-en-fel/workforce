# Supabase setup and Phase 1 security

Use a dedicated development/staging project first. The migrations are a new application baseline, not an upgrade for an unrelated existing public schema. They deliberately restrict table/function grants. All three migrations and `invite-employee` are deployed to the user-supplied project. Demo Company and its first verified Admin have now been initialized, with actual browser password sign-in and Admin dashboard RPC access confirmed. Custom SMTP and the remaining staff/device acceptance checks are pending. See [hosted-deployment.md](hosted-deployment.md).

## Deploy in order

1. Create a Supabase project in the client-approved region. Record its URL, project reference and publishable key locally. Keep the database password, service key and CLI token out of source control.
2. Review and apply these files in order, using the SQL Editor or the CLI migration workflow:

   | Migration | Contents |
   | --- | --- |
   | `202611050001_phase1_schema.sql` | Companies, memberships, branches, employees, private contacts, manager assignment history, audit, invitations, command receipts, constraints, indexes and RLS |
   | `202611050002_phase1_commands.sql` | Scoped queries and Admin-only employee/branch/access transactions, versions and idempotency |
   | `202611050003_phase1_invitations.sql` | Verified invitation acceptance, password onboarding flag, delivery leases/retries and revocation |

   Using the Supabase CLI from the repository root:

   ```powershell
   supabase.cmd login
   supabase.cmd link --project-ref YOUR_PROJECT_REFERENCE
   supabase.cmd db push
   supabase.cmd secrets set INVITE_REDIRECT_URL=com.example.workforce://auth/callback
   supabase.cmd functions deploy invite-employee
   ```

   On macOS/Linux the command is `supabase`. Prefer the interactive database password prompt. Review pending migrations before `db push`. After a baseline is deployed, make future changes in a new migration rather than editing its history. If applying files through SQL Editor, reconcile migration history before switching to CLI deployment.
3. In Auth settings, disable public sign-up, require confirmed email, set minimum password length to 12, enable secure password changes, and configure the exact callback URL above as an allowed redirect. `supabase/config.toml` configures the local stack; hosted settings must also be applied in the Dashboard.
4. Configure a production SMTP provider and approved sender domain for hosted invitation/recovery mail. Default email delivery limits are unsuitable for assuming successful client onboarding. Test receipt, spam handling and expired links.
5. Deploy `invite-employee`. Its runtime needs `SUPABASE_URL` and the Supabase-injected `SUPABASE_PUBLISHABLE_KEYS` / `SUPABASE_SECRET_KEYS` JSON dictionaries, plus the explicitly configured `INVITE_REDIRECT_URL`. It selects their `default` keys; if you use a different shared key name, set server-only `INVITE_API_KEY_NAME`. When those dictionaries are absent, it supports the injected legacy `SUPABASE_ANON_KEY` / `SUPABASE_SERVICE_ROLE_KEY` for compatibility. Only the server receives the privileged credential. Malformed/missing configured dictionaries fail closed. Configure network access so the function can reach Auth and the database API. See [Supabase's injected environment variables](https://supabase.com/docs/guides/functions/secrets#default-secrets).
6. Send the first Admin a supported Auth invitation so they verify email ownership and choose their own password. The [development browser helper](../scripts/activation/README.md) supports this before a workspace exists; the app also offers password setup to authenticated accounts without membership. Fill a local copy of `supabase/bootstrap.example.sql` with confirmed company/Admin details. The trusted script requires verified email and a nonempty password hash, serializes bootstrap calls, reuses an exactly matching existing workspace/Admin, and aborts conflicting or ambiguous records. It creates company/membership/audit records, never an Auth account or password. Do not manually mark an email verified as an activation shortcut.
7. Fill `apps/mobile/config/local.json`, install/run the app and complete staging acceptance. There is no client-side Admin signup or role selector at login.

Do not commit a filled bootstrap script with client identities. Do not run the example unchanged. Preserve a controlled record of the bootstrap in the deployment runbook.

## Local Supabase alternative

Install/start Docker and a supported Supabase CLI, then run `supabase.cmd start` from the root. It starts the local stack and applies migrations. There is no automatic application data seed. Obtain local client configuration with `supabase.cmd status`; treat any service key in its output as a server secret.

For local Edge serving, create ignored `supabase/.env.local` with `INVITE_REDIRECT_URL=com.example.workforce://auth/callback`, then run:

```powershell
supabase.cmd functions serve invite-employee --env-file supabase/.env.local
```

The Auth emulator's email viewer is configured on port 54324. Local bootstrap uses the same verified-user process. On an Android emulator use `http://10.0.2.2:54321` as the API URL; localhost inside that emulator is not the Windows host. Debug Android permits cleartext development traffic; release Android and the application release configuration require HTTPS. Prefer hosted HTTPS staging for physical devices and iOS; this project does not loosen iOS transport security for LAN HTTP.

Docker Desktop now runs, but the initial Supabase start failed after C: ran low on space. The user selected relocating Docker's disk to D:; that move remains unconfirmed. The real Auth/API/email runner is prepared in [local-integration.md](local-integration.md). Its live execution remains pending. Do not run `db reset` against any database with data you need to preserve.

## Data relationships and permission contract

```mermaid
erDiagram
  AUTH_USERS ||--o{ COMPANY_MEMBERSHIPS : identity
  COMPANIES ||--o{ COMPANY_MEMBERSHIPS : authorizes
  COMPANIES ||--o{ BRANCHES : contains
  COMPANIES ||--o{ EMPLOYEES : employs
  BRANCHES o|--o{ EMPLOYEES : assigned
  COMPANY_MEMBERSHIPS o|--o| EMPLOYEES : optional_login
  EMPLOYEES ||--o| EMPLOYEE_PRIVATE : contacts
  EMPLOYEES ||--o{ MANAGER_ASSIGNMENTS : history
  COMPANY_MEMBERSHIPS ||--o{ MANAGER_ASSIGNMENTS : manager
  COMPANIES ||--o{ EMPLOYEE_INVITATIONS : invites
  COMPANIES ||--o{ AUDIT_EVENTS : records
```

Each business record carries `company_id`. Composite foreign keys prevent linking another company's branch, manager, employee or membership. A membership can link at most one employee record; an HR record can exist without a login. One current manager assignment per employee is a Phase 1 choice, with ended assignments retained.

| Capability | Admin | Manager | Employee |
| --- | --- | --- | --- |
| Employee work profiles | Own company | Current assignments and own linked profile | Own linked profile |
| Private email/phone | Own company | Own linked profile only | Own linked profile |
| Employee, branch or assignment changes | Authorized RPCs | Denied | Denied |
| Memberships | Company list | Own membership | Own membership |
| Invite/revoke/change roles/disable access | Authorized RPC/Edge flow | Denied | Denied |
| Audit and invitation rows | Company-scoped read | Denied | Denied |
| Company/branch reference metadata | Own company | Own company | Own company |
| Cross-company records | Denied | Denied | Denied |

An authenticated user without an active company membership has no workspace access. RLS checks current database membership on every query, not a cached role claim or editable Auth metadata. Anonymous callers have no application table access. UI guards supplement database enforcement.

All user-accessible tables have RLS and authenticated SELECT policies. Direct client INSERT/UPDATE/DELETE is denied, including for Admins. Mutations execute explicitly authorized `SECURITY DEFINER` functions with fixed empty search paths and qualified identifiers. Internal helpers/receipt tables are in unexposed `app_private`. No public signup flow can assign a role. The invitation Edge Function disables the gateway's legacy JWT check but explicitly calls Auth `getUser` with the bearer token before invoking any privileged operation.

Administrative changes lock the company row before checking authority, serialize company mutations, check expected row versions and protect the last active Admin. Users cannot change their own access. Employee deactivation atomically disables the linked membership and ends relevant assignments while retaining HR history. Access disablement alone retains the employee record; inactive employee reactivation is not implemented in Phase 1.

Idempotency keys are scoped to company, actor and command. An identical retry returns the persisted result; changed input under the same key is rejected. Employee, branch, assignment, membership and invitation changes generate audit events. Audit UPDATE/DELETE is denied by grants and a trigger. Database owners can still change schema/triggers; this is application audit integrity, not a tamper-proof external ledger.

## Invitation and password behavior

1. Admin creates an HR record, then invites its recipient email with an explicit role. Independent Admin/Manager invitations may omit an HR record. Employee invitations require one.
2. The server verifies the caller, checks company authority, validates the target, and persists a pending invitation. It never accepts a client-supplied callback URL. The delivery worker holds a five-minute lease, with at most ten delivery attempts per invitation.
3. Supabase Auth sends its invitation link. An existing Auth account is not reset or recreated; the UI tells that recipient to sign in (or use password recovery if necessary). It does not claim email was sent in that case.
4. After verified authentication, `accept_my_invitations` matches the current Auth user's verified email to an unexpired pending invitation. It rechecks the inviting Admin and employee eligibility under locks, creates the membership and links the HR record in one transaction. Existing memberships cannot be escalated or re-enabled by replaying an invitation.
5. New invited users without a password are routed to password setup. Auth stores the password; the database stores only an onboarding flag. Password recovery uses PKCE; open recovery mail on the same device that requested it. Long-lived sessions may require the email verification code handled by the password screen.

Business invitations expire after seven days; Auth email-token expiry is independently configured. A mail error keeps delivery retryable, including after reopening the form. A duplicate request with a different employee/role is rejected; revoke the old invitation explicitly before changing it. Admins can inspect the latest 100 pending invitations under User access, retry failed delivery and revoke invitations. Revoke expired entries and invite again, or direct an already-created Auth account to password recovery when its original email link has expired. Revocation cancels business access, not an existing Auth identity.

Delivery spans a database transaction and an external Auth email operation; it is not exactly-once email delivery. A process failure after sending mail can require a retry or recovery. Activation is idempotent and never depends solely on a claimed delivery status. There is no background retry queue in Phase 1.

## Staging operations and remaining decisions

Confirm brand/app IDs, owned redirect domain, sender domain, company region and reference data before rollout. Configure backups, restore drills, retention for HR/audit/invitations/command receipts, alerting and operator access. No scheduled purge deletes employee or audit history here. Enable an appropriate budget and capacity plan; company-level serialization is deliberately simple for the first company's administrative writes and needs measurement before large-scale use.

Administrative MFA, device-bound sessions, verified HTTPS links and an independent security review are release decisions from the broader plan, not implemented controls claimed by Phase 1. Attendance permissions, geofencing, leave policies, salary rules, payroll storage and statutory rules are outside this implementation.

References checked during design/implementation: [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), [Flutter deep linking](https://supabase.com/docs/guides/auth/native-mobile-deep-linking), [password updates](https://supabase.com/docs/reference/dart/auth-updateuser), [Auth invitations](https://supabase.com/docs/reference/javascript/auth-admin-inviteuserbyemail), [custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp).

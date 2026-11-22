# Local Supabase integration checks

Update, 7 November 2026: the user supplied a hosted project, and its Phase 1 backend is now deployed. See [hosted-deployment.md](hosted-deployment.md). Docker is no longer a dependency for that deployment; this document retains the separate local fixture-suite procedure. Its live execution remains pending.

The user selected local Supabase for Phase 1 integration. The runner is implemented, but its live execution is **pending**. Docker Desktop is running; its disk was still on C: at the last check on 6 November 2026. The requested move to D: has not been confirmed. The earlier Supabase startup failed after low disk space and stopping Docker. Do not count that attempt as a successful backend deployment.

## Start the backend

Complete Docker's disk relocation or provide sufficient free space first. Docker documents the WSL disk location under [Settings → Resources → Advanced](https://docs.docker.com/desktop/features/wsl/). No Docker data has been manually moved or deleted by this project.

From the repository root, with Docker running:

```powershell
supabase.cmd start
New-Item -ItemType Directory -Path .tools -Force | Out-Null
supabase.cmd status -o json | Set-Content -Encoding UTF8 .tools/supabase-status.json
Copy-Item supabase/.env.example supabase/.env.local
supabase.cmd functions serve invite-employee --env-file supabase/.env.local
```

Keep the function-serving terminal open. Preserve an existing `.env.local` rather than overwriting local settings. The status JSON contains privileged local credentials; it is ignored by Git and must not be pasted into chat, committed or copied into mobile configuration. The test runner never prints its contents. Use the installed CLI; this workstation has **2.116.0**. Startup can download several large container images. No database reset or automatic company seed is required. See [Supabase CLI documentation](https://supabase.com/docs/reference/cli/supabase-start).

In another terminal:

```powershell
npm.cmd --prefix scripts/db ci
npm.cmd --prefix scripts/db run test:supabase
```

On macOS/Linux use `supabase` and `npm`. Write the status JSON as UTF-8. The runner accepts an optional UTF-8 BOM from Windows PowerShell.

## What the runner checks

`scripts/db/validate-supabase.mjs` uses real Supabase Auth, PostgREST, PostgreSQL, the local invitation Edge Function and Mailpit. It does not load the Auth shim used by the isolated SQL runners. Nine groups cover:

1. Real Auth identities, company fixtures and Admin branch/employee persistence.
2. Refresh tokens and database membership restoration.
3. Direct REST and RPC role/company scope and private contacts.
4. Anonymous/direct-write denial, user-metadata escalation prevention and service-only commands.
5. Persisted edits, search/pagination, idempotent retries, conflicting input and stale versions.
6. Edge authorization, invitation email verification, HR linking, password setup and replay rejection.
7. Existing-account invitations without changing the recipient's password or falsely reporting email delivery.
8. Recovery mail, PKCE code exchange, password change and one-time code enforcement.
9. Offboarding with a previously issued JWT and retention of inactive HR history.

Expected database errors must match their SQL codes and, where applicable, exact application error identifiers. A generic server failure does not satisfy an authorization or stale-version assertion. HTTP requests have timeouts. Email verification redirects are inspected without opening the native app or following arbitrary destinations.

## Fixture boundaries

Only literal loopback API, database and Mailpit hosts are accepted, with ports matching this repository's `supabase/config.toml`. The project ID must be `pagar-book-phase1`, and the database must already have real Supabase Auth and the Phase 1 migrations. HTTP origins cannot contain credentials, path prefixes, queries or fragments. Remote projects are rejected before network access. Do not forward these local ports to a hosted or shared database.

Each run creates random `phase1-...` test email addresses, Auth users and two isolated companies. UTC/USD/US are **test fixture values**, not client configuration. These are test accounts, not app demonstration accounts or login defaults. Fixture creation starts only after the schema checks succeed.

In `finally`, the runner retires only its exact generated IDs/emails: companies become inactive, memberships disabled, pending invitations revoked, assignments ended and Auth identities banned. Business/audit history and Mailpit test messages remain for diagnosis. No existing company is reset, no broad email-prefix deletion is performed, and no credentials are printed. A forced process termination can prevent cleanup; use the printed run identifier to inspect and retire only its records before using the local stack. Ordinary failures report cleanup failure explicitly if retirement could not finish.

## Evidence and limits

`node --check` passed. Ten unsafe/mismatched configuration probes were rejected without network access. **The nine integration groups have not yet run successfully against the local stack.** A passing static check is not evidence of Auth, mail or RLS integration success.

Even after these groups pass, Android/iOS native callback delivery, secure storage, cold/warm startup, lifecycle behavior, hosted SMTP, expired-link behavior and client UAT need separate verification. The local backend also needs a verified first Admin and actual company data before manual business use; see [backend.md](backend.md). The initial bootstrap now requires both verified email and an existing password.

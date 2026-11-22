# Attendance implementation decisions

17 November 2026. These are Workforce decisions, not claims about PagarBook.

- Existing Auth, memberships, company/HR records, invitation functions and RLS
  are retained. New attendance tables and scoped RPCs are additive.
- Company timezone defines work dates. A session belongs to the local date of
  check-in; checkout may fall on the next day. Elapsed time uses UTC instants,
  including DST. The original timezone and duration policy are stored per day.
- Unmarked, present, half-day and absent are separate. Absence is explicitly
  marked, never inferred from a missing punch. Leave is not enabled in this
  milestone and is displayed as unavailable, not fabricated zero leave usage.
- One GPS work session per employee/work date is supported initially. Break
  tracking and roster scheduling are later modules. A duration shift template
  configures expected/max session minutes; it does not claim roster coverage.
- Default manual-day duration targets are 480/1440 minutes until configured;
  these are editable attendance targets, not wage or statutory overtime rules.
  Working/overtime minutes require actual/approved timestamps.
- GPS requires an active linked employee and configured branch workplace.
  Only foreground permission and one fix per punch are collected. Auth establishes
  the account; location is evidence, not proof of identity. No background tracking.
- Server time is authoritative for GPS. Inaccurate/outside-geofence evidence is
  retained as a pending location exception, requiring a distinct authorized reviewer.
- Admin marks manual attendance. Managers read/review only currently assigned
  employees. Employees read/request corrections only for their own HR record.
  No one approves their own request or their own employee attendance exception.
- Corrections propose replacement effective times/status with a reason; original
  GPS events and approval decisions are immutable. Rejections retain evidence.
- Company locking, unique constraints, expected versions and existing command
  receipts make mutations atomic and retries idempotent. Pending requests and
  locked attendance cannot be silently overwritten.
- This phase never reads or writes finalized payroll. Attendance locking is
  reserved for future payroll integration; payroll itself is not implemented.
- New GPS evidence retention needs an organization-approved period before
  production rollout; only coordinates, accuracy, site snapshot and punch
  timestamps needed for review are collected. No contacts, photos or routes.

Technical references:
[Supabase database functions](https://supabase.com/docs/guides/database/functions),
[Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security),
[Geolocator](https://pub.dev/packages/geolocator).


## 19 November continuation ? local manual workflow

Employee manual punches are separate unverified evidence; they never create GPS events. The company permission defaults off and is changed by a versioned, idempotent Admin RPC. Approval is mandatory and Admin-only for manual pairs and their corrections; ordinary assigned-Manager correction/GPS review continues unchanged. Only server receipt times are accepted. Cancellation closes an attempt without marking attendance or erasing evidence. Disabling the company permission stops new sessions but allows an existing one to finish.

The Employee screen checks both backend capability and policy permission before enabling punches. The old hosted backend remains supported, with explicit unavailability messages. Ready Auth sessions revalidate on resume without disposing the active capture; revoked access and identity changes still reset the workspace. See [validation](EMULATOR_VALIDATION_20261119.md) and [local migration review](MANUAL_ATTENDANCE_MIGRATION_REVIEW.md). Deployment is explicitly on hold.

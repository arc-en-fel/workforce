# Android attendance acceptance

Use the configured debug build at:
apps/mobile/build/app/outputs/flutter-apk/app-debug.apk

Emulator acceptance was completed on the existing Pixel 6 / emulator-5554 on 18?19 November 2026. See [observed results and screenshots](EMULATOR_VALIDATION_20261119.md). The steps below also serve as physical-device acceptance; actual phone GPS and iOS remain unverified.

1. Install the APK as an update to Workforce, or run:
   adb install -r "D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk"
2. Sign in with an existing verified account. The app uses the original hosted project and native Auth callback. Select the authorized workspace from Account options if you have multiple memberships.
3. Use a designated test employee in an authorized test workspace. Confirm Home shows real employee counts, Attendance today and unavailable future modules. Open Settings to verify Employees, Branches, Access and My profile remain reachable for the appropriate roles.
4. As Admin, open Attendance. Search by employee name/ID, change branch/status/date, open a day and Mark attendance. Save Present, Half day or Absent with a reason, refresh, and confirm persistence. A manual status alone has no fabricated working hours.
5. Open Settings > Attendance policy and workplaces. Save the expected daily minutes, maximum session length and accuracy limit. Save the selected active branch's actual workplace latitude, longitude and radius, and enable GPS. GPS is disabled until this setup exists.
6. Sign in as the active Employee linked to that employee record and branch. Open Geo, tap Check in and grant Location while using the app. Confirm an in-policy punch records a company-local time. Check out and confirm hours/history. Location is captured only for the requested punch.
7. Deny Location or switch device Location off and repeat: expect a clear message with no punch. Re-enable permission in Android Settings. Slow location capture should show a timeout message.
8. Submit a punch outside the workplace or with insufficient accuracy: expect a pending location exception, with no effective punch until review. Open My requests to see or cancel it.
9. As the assigned Manager or another authorized Admin, open Attendance > Approvals. Inspect the day/evidence, approve or reject with a reason, then refresh the employee's history. An unrelated Manager/Employee must not gain access. Requesters cannot approve their own requests.
10. Submit an attendance correction using company-local YYYY-MM-DD HH:MM times. Both times are required together; a checkout may be on the next day. Verify that submitting alone does not change the day and approval retains original GPS evidence.
11. For a network interruption after sending a punch, use Retry captured punch. It reuses the coordinates, operation and idempotency key. Do not expect offline queueing: online confirmation is required.
12. Switch accounts/workspaces and sign out. Verify previous employee data disappears. Existing staff invitation, verification and password recovery flows should remain available.

Known boundaries: one GPS session per employee/company day; no break tracking, roster engine, automatic absence inference, leave ledger, payroll, exports or notification inbox. Long/open sessions beyond the saved maximum require a correction. A check-in location exception older than that maximum must be rejected and corrected rather than opening a stale session. Daylight-saving gaps/folds in manual local timestamps are rejected for clarification. GPS coordinates alone cannot prove identity.


## Employee manual attendance acceptance ? after approved deployment only

The candidate migration remains local. Follow [backup, authorization and deployment gates](MANUAL_ATTENDANCE_MIGRATION_REVIEW.md) first. The current hosted app must explain that manual punches are unavailable; no button may submit a manual RPC there.

After authorized deployment, Admin enables manual punch requests in Attendance settings for Demo Company only. A distinct authorized test Employee with no attendance attempt that day checks in/out with reasons. Verify server times, duplicate prevention and pending status; effective attendance must remain unmarked until a different Admin approves. Rejection preserves effective attendance and both captured times. Corrections retain the original evidence and require Admin review. Assigned Managers may read within scope but cannot decide manual requests. Confirm disabling policy stops new check-ins while allowing an existing open session to finish for review.

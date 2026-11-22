# Phase 1 Android role testing

Updated: **11 November 2026**, Asia/Calcutta. Tests/build were completed on 8 November. Use the configured development APK at `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk`. Install it as an update to Workforce. This guide uses the existing deployed project and Demo Company; no new bootstrap is needed.

## What already exists

The read-only audit on 8 November found one Demo Company, one verified first Admin with an active Admin membership, two employee records (one active and one inactive), and one pending Manager invitation. The invitation's recipient already has a verified email and password, but had no company membership at the time of inspection. The latest missing-email diagnostic on 11 November found the original invitation revoked and a replacement pending until 18 November with delivery status **existing account**. No new email is sent for that verified account: sign in with its own password to accept the pending Manager invitation. The active HR record remains unlinked/unassigned. Confirm that invitation's recipient in **Access → Pending invitations** before using it. Preserve verified accounts; do not recreate them.

An HR employee record and a login account are separate. Creating an employee does not create credentials. Invitations grant only the role selected by an authorized Admin, after the matching recipient authenticates with a verified email. There is no role selector on the login screen.

## Manager: invite or finish the existing invitation

1. Open Workforce and sign in with the existing Admin email and password. The app bar must show **Demo Company / Admin workspace**.
2. Tap **Access** in the bottom navigation. The screen title is **User access**.
3. Inspect existing accounts and **Pending invitations** first. If the intended Manager is already invited, reuse that invitation. If that recipient is verified and has a password, proceed to step 6; another email is unnecessary.
4. For a new recipient only, tap **Invite user**, enter their real email, leave **Access role → Manager**, and tap **Send invitation → Done**. This path does not require an HR profile. If the Manager also needs an HR profile, create that record first and invite from its **Invite app access** button, choosing **Manager**.
5. The recipient installs the APK, signs out of any other app account, opens the invitation in their email on that Android phone, and allows it to open Workforce. If an in-app email browser blocks the link, use its **Open in browser** action. Keep the link private. On **Choose your password**, enter and confirm a unique password of at least 12 characters, then tap **Save password**. Enter an emailed verification code if Auth asks for reauthentication.
6. To test password login, use the top-right **Account options → Sign out**. Enter the Manager's own email/password on **Welcome back → Sign in**. A verified existing account does not need another password reset. Opening/signing into Workforce accepts its matching live company invitation automatically.
7. Expect **Manager workspace**, **Overview**, **My team**, and **My profile**. **Access**, **Branches**, employee creation and editing are unavailable. An empty team is expected until the Admin assigns employees. A standalone Manager account can legitimately have no HR profile.
8. Sign out and sign back in as Admin. Refresh **Access**; the Manager should now appear as an active member and the invitation should leave the pending list.

## Employee: link the correct HR record

1. As Admin, tap **Employees** and search before creating anything. Reuse the intended person's active record. An inactive record cannot receive new access, and an already-linked record should not be invited again.
2. If no record exists, tap **Add employee**. Enter **Full name**, a unique **Employee code**, **Employment type**, **Joining date**, and the real **Email address**. Branch is optional. Choose the now-active Manager under **Assignments → Manager**, then tap **Create employee**.
3. For an existing record, open it → **Edit details**, verify the email and choose **Manager**, then **Save changes**. Pending invitations are not assignable Managers; finish Manager login first. Manager display names for standalone invitations initially come from the email prefix.
4. Open that employee's **Employee profile → Invite app access**. Verify the recipient email, keep **Access role → Employee**, then **Send invitation → Done**. The selected HR record is attached to this invitation. **Access → Invite user** deliberately offers Admin/Manager only, because an Employee must have a linked record.
5. Sign out before opening the Employee invitation on the Android phone. Follow the email, choose/confirm the Employee's password, and save it. If the email already belongs to a verified account, sign in with that account instead; acceptance links the selected HR record without changing its password.
6. Expect **Employee workspace**, **Overview**, and **My profile**. The overview/profile must contain only this Employee's employment and private contact details. There is no employee directory, **My team**, **Branches**, or **Access** tab.
7. Sign out and sign back in with the Employee password to prove password login separately from the one-time email session. As Admin, refresh the employee record and **Access** to confirm the link and role.

## Assignment and account-switching checks

| Check | Action and expected result |
| --- | --- |
| Manager scope | Admin assigns the intended active employee to the Manager. Manager signs in/refreshes **My team** and sees that employee's work profile. The Manager cannot see another person's private contacts or edit/invite/deactivate them. Managers may also see their own linked HR profile. |
| Assignment removal | With permission to change the test record, Admin edits **Manager → Not assigned → Save changes**. Manager refreshes **My team**; the record disappears. Restore the intended assignment as Admin. This tests exclusion without creating a fake account or deleting a record. |
| Employee scope | Employee sees the linked profile only. Verify that other existing employees never appear. Automated SQL tests separately cover direct-ID reads, cross-company reads and denied writes; phone observation alone is not a complete RLS test. |
| Switch all roles | Repeat **Account options → Sign out** and sign in as Admin → Manager → Employee → Admin. Each login must show its own workspace and allowed tabs, with no previous user's profile or credentials. There is no in-app switch to someone else's role. |
| Restart | Close/reopen the app after each role's login; it should restore that account and revalidate current company access. After sign-out, reopening must require login. |
| Callback/lifecycle | Exercise an email link with the app closed and with it already running, plus background/resume. No stale workspace should remain during an identity change. Do not reuse an already-consumed link to test a new invitation. |

Record the role, visible workspace/tabs, and pass/fail for each step. Share error text only, never passwords, verification codes, invitation URLs, or session tokens. Direct REST/RPC checks with real Manager/Employee sessions remain a separate acceptance item; no session was fabricated for them.

## Delivery, verification, and recovery

The hosted audit confirms public signup is disabled, email autoconfirm and unverified sign-in are disabled, the password minimum is 12, password reauthentication is enabled, and the exact Android callback is allowed. Custom SMTP is **not configured**.

Supabase's default mail service only sends to pre-authorized project team addresses, has tight rate limits, and is intended for development. Arbitrary employee inboxes need custom SMTP. See [Supabase SMTP documentation](https://supabase.com/docs/guides/auth/auth-smtp).

- For both real inboxes, the preferred path is to configure an approved SMTP provider and verified sender in the project's **Authentication → Email/SMTP settings**. Enter its credentials directly in Supabase. Keep email verification and invite-only signup settings enabled. Disable link tracking if it rewrites verification URLs; validate the sender/provider logs and Spam folders.
- For a limited development test without custom SMTP, use real inboxes that **already legitimately belong to the project's team**, if available, within the service's limits. Do not grant employees Supabase organization access merely to deliver app invitations. App roles and infrastructure roles are separate.
- If neither delivery route is available, stop real activation at the pending invitation. Local email-capture testing can validate a separate development stack but cannot verify ownership of a hosted mailbox. Do not manually confirm users, inject Auth/database users, set passwords for recipients, hand out generated login links, or disable verification to finish a test.
- **Email delivery failed:** after correcting SMTP or waiting for the mail limit, refresh **Access**, find the existing invitation and tap **Retry delivery**. The existing company/recipient/role/HR association is reused; do not add another employee record. The app reports a general delivery failure; an operator should inspect redacted Auth/provider logs for the cause.
- **Email sent; awaiting activation:** this means the Auth service accepted delivery, not that the mailbox received it or the recipient joined. Check the inbox and Spam. The app does not currently expose resend for an already-sent invitation. For a still-unverified recipient with a lost/expired Auth email, an authorized operator can resend using the supported server-side `inviteUserByEmail` API with the exact native callback, after checking the existing company invitation and account state. Auth reuses an unconfirmed account; never use `createUser`, manual confirmation or `generateLink` as an ownership bypass. See [invite API](https://supabase.com/docs/reference/javascript/auth-admin-inviteuserbyemail) and [upstream invite handler](https://github.com/supabase/auth/blob/master/internal/api/invite.go).
- **Expired company invitation:** the Admin reviews and revokes/replaces that invitation with the intended role and record. Revoking an invitation does not delete an Auth account. Do not revoke the first Admin or alter verified accounts while investigating an address mistake.
- **Existing account:** the recipient signs in with its own password. If forgotten, use **Forgot password?** on the same phone, follow the delivered recovery email on that phone, and set the new password. Recovery depends on working email delivery too.
- **Your account is ready / no active company access:** check the exact sign-in email, invitation expiry/revocation, linked employee status, and inviter's active Admin status. Tap **Check invitation** after the Admin resolves the cause. Never change metadata or database rows to force a role.

## Evidence and limits

This work added 10 Flutter regressions: Admin Manager/Employee invitation interfaces, non-Admin invitation denial, Manager/Employee password gating, full app role routing/logout, and identity-change/stale-request isolation. All **35 tests** and static analysis pass. These tests use in-memory test doubles, not created Supabase Auth users.

The existing isolated PostgreSQL suite passes verified/wrong/unverified invitation acceptance, duplicate prevention, role restrictions, own/assigned/cross-company scope, private contact restrictions, assignment, deactivation and audited commands. Eight read-only checks also pass against the deployed schema. No hosted SQL fixtures, Auth users, passwords, role grants or emails were created by this test run. Existing company/Admin records and deployed migrations/services were preserved.

No Android device was attached to this workstation. Real Manager/Employee password login, mail delivery, actual email callback, secure storage and native account switching require the phone checks above. The developer did not observe these merely because widget tests passed. Phase 2 remains on hold.

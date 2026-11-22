# Information for Employee Invitation Workflow Testing

## SMTP Configuration Status

**Gmail SMTP Configuration:**
The user states "I am using Gmail SMTP temporarily for development."

This means:
- ✅ SMTP is configured in Supabase Auth settings (not visible in CLI secrets)
- Provider: Gmail SMTP
- Configuration location: Supabase Dashboard → Authentication → Email/SMTP
- Status: Should be active and working

**To Proceed:**
Workflow agent should:
1. Verify SMTP is configured by checking if test invitations receive emails
2. NOT attempt to configure SMTP (user has already done this)
3. Focus on testing the end-to-end workflow with real email

## Test Email Address

Since the user has not specified a test email address, the workflow should:

**Option 1 (Preferred):** Use an existing pending invitation
- Check: TASKS.md mentions "one pending Manager invitation whose Auth recipient is verified/password-equipped"
- Look for: Existing invitations in database that are still valid
- Reuse: That invitation to test the full flow

**Option 2 (If no existing):** Create new test employee
- Create: New employee with a test email
- Send: Invitation
- Note: Workflow should inform main orchestrator which email was used

## Constraints

- ✅ Do NOT reset Supabase project
- ✅ Do NOT modify Demo Company
- ✅ Do NOT change Admin account  
- ✅ Do NOT expose SMTP credentials in any output
- ✅ Only diagnose, don't fabricate data
- ✅ Use existing valid invitations if available
- ✅ No Phase 2 work (attendance/payroll)

## Success Criteria

Workflow succeeds if ALL of these are confirmed:

1. ✅ SMTP Status: Verified working (email received, no credential exposure)
2. ✅ Invitation: Sent successfully to test email
3. ✅ Email Delivery: Test invitation email received in inbox
4. ✅ Email Content: Contains valid activation link
5. ✅ Account Activation: Email link opens and allows password setup
6. ✅ Password Creation: Employee sets 12+ character password successfully
7. ✅ Employee Login: Can sign in to app with email + new password
8. ✅ Dashboard Access: Employee dashboard loads correctly
9. ✅ Permissions: Employee sees only own profile (no employees/branches/access tabs)
10. ✅ RLS Enforcement: Database correctly denies unauthorized access
11. ✅ Flutter Tests: All 35 tests still passing
12. ✅ Documentation: TASKS.md updated with workflow completion

## Workflow Steps

1. **Verify SMTP**: Check that SMTP is configured without exposing credentials
2. **Identify Test Email**: Find existing pending invitation or prepare new one
3. **Send Invitation**: If needed, create test employee and send invitation
4. **Verify Email Delivery**: Confirm invitation email was received
5. **Test Activation**: Verify email link works and password can be set
6. **Test Login**: Verify employee can sign in on mobile app
7. **Test Dashboard**: Verify permissions are correctly enforced
8. **Run Tests**: Confirm all Flutter tests still pass
9. **Update Docs**: Mark workflow as complete in TASKS.md
10. **Report Results**: Provide summary of what was verified

## Notes

- Workflow is authorized to make read-only queries
- Workflow can create test data (test employee) but should note it
- Workflow should NOT delete anything
- Workflow should be verbose about what it's checking
- Any failures should be clearly documented with evidence

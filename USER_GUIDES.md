# Workforce Application - User Guides
**Version**: 1.0.0  
**Date**: November 26, 2026

---

## 📋 Table of Contents

1. [Admin User Guide](#admin-user-guide)
2. [Manager User Guide](#manager-user-guide)
3. [Employee User Guide](#employee-user-guide)
4. [FAQ & Troubleshooting](#faq--troubleshooting)

---

## 👨‍💼 Admin User Guide

### Overview
Admins have full access to all system features and are responsible for company-wide settings, employee management, payroll, and approvals.

### Key Responsibilities
- Manage employees and their roles
- Configure company policies
- Approve financial transactions
- Generate company reports
- Manage system settings

### Admin Dashboard

**Accessing the Dashboard**:
1. Log in with your admin email
2. Tap "Home" at bottom navigation
3. See company-wide metrics:
   - Total employees
   - Today's check-ins
   - Pending approvals
   - Payroll status
   - Outstanding loans/advances

**Dashboard Cards**:
- **Employee Count**: Total active employees
- **Check-In Status**: Who's checked in today
- **Pending Actions**: Approval count (blue badge)
- **Payroll Status**: Current payroll cycle
- **Financial Summary**: Total advances, loans, expenses

---

### Employee Management

#### Adding New Employees

1. **Navigate to Employees**:
   - Tap "Settings" (bottom right)
   - Select "Employees"
   - Tap "+" button

2. **Enter Employee Details**:
   - Full Name *
   - Email Address *
   - Phone Number (optional)
   - Department
   - Role: Employee, Manager, Admin
   - Salary (annual)
   - Start Date

3. **Review & Invite**:
   - Verify all details
   - Tap "Send Invitation"
   - System sends email to employee
   - Employee receives invite and creates password

4. **Verification**:
   - Invitation shows "Pending" until employee accepts
   - Once accepted, shows "Active"
   - Employee can now log in

#### Editing Employee Information

1. Navigate to Employees
2. Find employee, tap to open profile
3. Tap "Edit" (pencil icon)
4. Update relevant fields
5. Tap "Save"

**Fields That Can Be Changed**:
- Phone number
- Department
- Salary (future changes)
- Leave balance
- Status (Active/Inactive)

#### Disabling/Terminating Employees

1. Open employee profile
2. Tap "More Options" (three dots)
3. Select "Mark Inactive"
4. Confirm action
5. Employee can no longer log in
6. Historical data preserved

---

### Leave Policy Management

#### Configuring Leave Types

1. **Navigate to Policies**:
   - Tap "Settings"
   - Select "Leave Policies"

2. **Leave Types Available**:
   - Paid Leave (annual)
   - Sick Leave
   - Casual Leave
   - Special Leave
   - Unpaid Leave

3. **For Each Leave Type**:
   - Annual allocation (days)
   - Carry-over rules
   - Minimum duration
   - Maximum consecutive days
   - Approval required: Yes/No

4. **Example Configuration**:
   ```
   Annual Paid Leave:
   - Allocation: 20 days/year
   - Carry-over: 5 days max
   - Min duration: 0.5 days (can apply for half-day)
   - Max consecutive: 15 days
   - Requires approval: Yes (Manager + Admin)
   ```

#### Approving Leave Requests

1. **View Pending Requests**:
   - Dashboard → "Pending Approvals"
   - Or: Settings → Leave Management → Pending

2. **For Each Request**:
   - Review employee name
   - Review dates requested
   - View reason (if provided)
   - Check employee's remaining balance

3. **Decision**:
   - **Approve**: Tap "Approve"
   - **Reject**: Tap "Reject", provide reason
   - Request appears in employee's calendar

---

### Advance & Loan Management

#### Configuring Advance Policies

1. **Navigate to Policies**:
   - Tap "Settings"
   - Select "Advance Policies"

2. **Policy Parameters**:
   - Maximum advance amount per employee
   - Maximum outstanding advances
   - Repayment period (months)
   - Manager approval required: Yes/No

3. **Example**:
   ```
   Policy: "Salary Advance"
   - Max advance per request: 50% of monthly salary
   - Max outstanding total: 2 months salary
   - Repayment period: 6 months
   - Manager approval: Required
   - Admin approval: Required
   ```

#### Approving Advances

1. **View Pending**:
   - Dashboard → "Pending Approvals"
   - Tap on advance request

2. **Review Details**:
   - Employee: [Name]
   - Amount requested: [₹X]
   - Reason: [reason]
   - Current outstanding: [₹X]
   - Repayment period: [X months]

3. **Decision**:
   - **Approve**: Advances to "Approved" status
   - **Reject**: Enter reason
   - If approved, funds can be disbursed

#### Processing Disbursements

1. **Navigate to Advances**:
   - Settings → Advances
   - Filter by "Approved"

2. **For Each Approved Advance**:
   - Tap advance record
   - Review bank details (if stored)
   - Tap "Disburse"
   - Confirm amount
   - Advance marked as "Disbursed"
   - System records disbursement date

#### Loan Management

Similar to advances:
1. Review loan applications
2. Approve/reject based on eligibility
3. Record repayment schedule
4. Monitor outstanding balances

---

### Expense Management

#### Approving Expense Claims

1. **View Pending**:
   - Dashboard → "Pending Approvals"
   - Or: Settings → Expenses

2. **Review Expense**:
   - Employee: [Name]
   - Category: Travel/Food/Other
   - Amount: [₹X]
   - Description
   - Receipt: [attached/not attached]
   - Date: [submitted on]

3. **Decision**:
   - **Approve**: Marked for reimbursement
   - **Request More Info**: Send message to employee
   - **Reject**: Enter reason (not eligible, missing receipt, etc.)

4. **Recording Reimbursement**:
   - Approved expenses → "Reimbursement Queue"
   - After payout: Mark as "Reimbursed"
   - System records payment date

#### Managing Allowances & Bonuses

1. **Configure Allowances**:
   - Settings → Allowances
   - Set monthly allowance amounts:
     - Travel Allowance: [₹X]
     - Food Allowance: [₹X]
     - Other: [₹X]

2. **Configure Bonuses**:
   - Settings → Bonuses
   - Set bonus policies:
     - Performance Bonus: [criteria + amount]
     - Incentive Bonus: [criteria + amount]
     - Special Bonus: [one-time, manual]

3. **Applying Bonuses**:
   - Settings → Bonuses → Grant Bonus
   - Select employee
   - Select bonus type
   - Enter amount (if custom)
   - Apply to next payroll

---

### Payroll Management

#### Creating Payroll Cycle

1. **Navigate to Payroll**:
   - Settings → Payroll
   - Tap "New Payroll Cycle"

2. **Enter Payroll Details**:
   - Month: [Select]
   - Year: [Select]
   - Salary period: [Start Date - End Date]
   - Payment date: [Date]

3. **Review Employees**:
   - System shows all active employees
   - For each employee:
     - Base salary
     - Allowances (auto-calculated)
     - Deductions (auto-calculated)
     - Advances/loan deductions
     - Bonuses (if applicable)
     - Net salary = Base - Deductions - Advances

4. **Final Review**:
   - Total payroll cost
   - Verify calculations
   - Review employee summaries

5. **Finalize**:
   - Tap "Finalize Payroll"
   - Payroll marked as "Locked" (can't be edited)
   - System generates payslips
   - Employees can download payslips

#### Recording Payments

1. **After Payroll Finalized**:
   - Payroll → [Current Month]
   - Status shows "Finalized - Pending Payment"

2. **Record Payment**:
   - Tap "Payment Status"
   - Confirm payment date
   - Mark as "Paid"
   - System records payment

---

### Reports & Analytics

#### Generating Company Reports

1. **Navigate to Reports**:
   - Settings → Reports
   - Select report type

2. **Available Reports**:
   - **Attendance Report**: Daily presence, absences, late arrivals
   - **Leave Report**: Leave usage by type, balances
   - **Payroll Report**: Salary payments, deductions
   - **Financial Report**: Advances, loans, expenses
   - **Performance Report**: KPIs, attendance rate, compliance

3. **Filtering Reports**:
   - Date range
   - Department
   - Employee (optional)
   - Status

4. **Exporting Data**:
   - Tap "Export"
   - Choose format: CSV, Excel, PDF
   - Download file

#### Viewing Analytics

1. **Dashboard Analytics**:
   - Attendance rate by day
   - Leave usage trends
   - Payroll spend trend
   - Financial commitments

2. **Drill-Down**:
   - Tap on chart to see details
   - View individual employees
   - Compare periods

---

### System Settings

#### Configuring Attendance Policy

1. **Settings → Attendance**:
   - Allow manual punch: Yes/No
   - GPS required: Yes/No
   - Radius for office (meters): [100-500]
   - Late threshold (minutes): [5-30]
   - Early leave threshold (minutes): [5-30]

#### Managing Access & Invitations

1. **Settings → Access Control**:
   - View pending invitations
   - Resend invitation
   - Revoke access
   - View access history

#### Configuring Notifications

1. **Settings → Notifications**:
   - Approval notifications: On/Off
   - Daily reports: On/Off
   - Payroll alerts: On/Off
   - System alerts: On/Off

---

### Troubleshooting for Admins

**Q: Employee invitation not received**
- A: Check spam folder, resend invitation, verify email address

**Q: Payroll calculation incorrect**
- A: Verify allowances and deductions configuration, check advance/loan deductions

**Q: Permission denied on report**
- A: Verify user role is Admin, check company isolation

---

---

## 👨‍💼 Manager User Guide

### Overview
Managers supervise team members and are responsible for approving leave, managing expenses, and monitoring team performance.

### Key Responsibilities
- Approve team member leave requests
- Review and approve expense claims
- Monitor team attendance
- Review advance/loan requests (team only)
- Generate team reports

### Manager Dashboard

**Accessing the Dashboard**:
1. Log in with your manager email
2. See team-specific metrics:
   - Team members count
   - Present today
   - On leave today
   - Pending approvals (your team)
   - Team performance

---

### Team Management

#### Viewing Team Members

1. **Navigate to Team**:
   - Tap "Team" at bottom navigation
   - Shows all employees you manage

2. **Employee Profile**:
   - Tap employee name
   - View basic info
   - See attendance history
   - View leave balance
   - See financial info (advances, loans - if applicable)

#### Monitoring Attendance

1. **View Attendance**:
   - Team → Select date
   - Shows check-in/check-out times
   - Shows location (if GPS enabled)

2. **Filter Options**:
   - Date range
   - View by: Daily, Weekly, Monthly
   - Absent, Late, On Time, Early Leave

---

### Approving Leave Requests

1. **View Pending**:
   - Dashboard → "Pending Approvals"
   - Or: Settings → Leave Approvals

2. **For Each Request**:
   - Employee name
   - Leave type
   - Dates
   - Duration (days/hours)
   - Reason (if provided)
   - Current balance

3. **Decide**:
   - **Approve**: Sends to Admin if required
   - **Reject**: Enter reason
   - **Request Info**: Ask employee for details

4. **Result**:
   - Status updates to employee
   - Appears in employee calendar

---

### Approving Expenses

1. **View Pending**:
   - Dashboard → "Pending Approvals"
   - Settings → My Approvals

2. **Review Expense**:
   - Category
   - Amount
   - Receipt attached
   - Business justification
   - Date submitted

3. **Decision**:
   - **Approve**: Funds employee for reimbursement
   - **Request Info**: Ask employee for details
   - **Reject**: Provide reason

---

### Team Reports

#### Creating Team Reports

1. **Navigate to Reports**:
   - Settings → Reports
   - You can only see your team's data

2. **Report Types**:
   - Attendance summary
   - Leave usage
   - Performance metrics

3. **Export**:
   - CSV, Excel, or PDF
   - Download for personal records or sharing

---

### Troubleshooting for Managers

**Q: Can't see employee's data**
- A: Verify they're assigned to your team, check role permissions

**Q: Approval not reaching Admin**
- A: Some approvals require Admin sign-off, check status in email

---

---

## 👷 Employee User Guide

### Overview
Employees use Workforce to log attendance, manage leave, track financial documents, and view payslips.

### Getting Started

#### First Login

1. **Receive Invitation**:
   - Check email from company
   - Tap link in invitation

2. **Create Account**:
   - Set password
   - Verify identity (if required)
   - Accept terms

3. **Grant Permissions**:
   - GPS location (for attendance)
   - Notifications
   - Storage access

#### Home Dashboard

**Dashboard Shows**:
- Today's check-in status
- Pending leave balance
- Upcoming payslip date
- Recent advances/loans
- Notifications count

---

### Attendance Management

#### Daily Check-In

1. **Check-In**:
   - Tap "Check In" button
   - System captures GPS location
   - System records time

2. **What You See**:
   - "Checked In at [Time]" confirmation
   - Location: [Office/Remote]
   - Elapsed time since check-in

3. **Check-Out**:
   - Tap "Check Out" button (after check-in)
   - Confirm you're leaving
   - System records exit time
   - Shows worked time

4. **Offline Mode**:
   - If no internet:
     - Check-in still works (stored locally)
     - Syncs when connection restored
     - See sync status at top

#### Manual Punch (if enabled)

1. **Tap "Manual Punch"**:
   - If punch failed or internet down
   - Requires approval from manager

2. **Enter Details**:
   - Type: Check-In or Check-Out
   - Time: Actual time
   - Location: Where you were
   - Reason: Why manual punch needed

3. **Submit**:
   - Tap "Request"
   - Sent to manager for approval
   - Status shows "Pending" until approved

#### Viewing Attendance History

1. **Navigate to Attendance**:
   - Tap "Attendance" at bottom
   - Shows daily records

2. **View Details**:
   - Tap on date
   - See check-in/check-out times
   - See worked hours
   - See location (if GPS enabled)

3. **Filter**:
   - By month
   - By week
   - Search specific date

---

### Leave Management

#### Applying for Leave

1. **Navigate to Leave**:
   - Tap "Leave" in settings or top menu
   - See your leave balance

2. **Request Leave**:
   - Tap "Apply for Leave"
   - Select leave type:
     - Paid Leave
     - Sick Leave
     - Casual Leave
     - Unpaid Leave

3. **Enter Details**:
   - From date
   - To date
   - Duration: Full day or Half day
   - Reason (optional but recommended)

4. **Submit**:
   - Review summary
   - Tap "Submit Request"
   - Sent to manager for approval

5. **Waiting for Approval**:
   - Status shows "Pending"
   - You'll get notification when approved/rejected
   - Leave added to calendar once approved

#### Viewing Leave Status

1. **Leave Screen**:
   - Current balance for each leave type
   - Upcoming leave (approved)
   - Pending requests

2. **Calendar View**:
   - Shows approved leave on calendar
   - Shows holidays

---

### Advances & Loans

#### Requesting an Advance

1. **Navigate to Advances**:
   - Menu → Financial → Advances
   - Tap "Request Advance"

2. **Enter Details**:
   - Amount (can't exceed policy limit)
   - Reason
   - Repayment preference:
     - Monthly deduction
     - Lump sum

3. **Submit**:
   - Review and confirm
   - Sent to manager (if required) then admin
   - Status shows "Submitted"

4. **Wait for Approval**:
   - Notification when approved/rejected
   - If approved, funds disbursed (3-5 business days)
   - You'll receive payment in salary account

#### Requesting a Loan

1. **Navigate to Loans**:
   - Menu → Financial → Loans
   - Tap "Apply for Loan"

2. **Enter Details**:
   - Loan amount
   - Reason
   - Preferred repayment period (months)
   - Desired loan terms

3. **Submit**:
   - System evaluates eligibility
   - Sent for manager approval
   - Then admin approval

4. **Approval & Terms**:
   - If approved, see repayment schedule
   - Repayment automatically deducted from salary
   - Monthly statement shows repayment

#### Tracking Advances & Loans

1. **View All**:
   - Menu → Financial → My Advances/Loans
   - See all past and current

2. **For Each**:
   - Original amount
   - Date disbursed
   - Outstanding balance
   - Repayment schedule (if loan)
   - Status

---

### Expense Management

#### Submitting Expense Claim

1. **Navigate to Expenses**:
   - Menu → Expenses
   - Tap "Submit Expense"

2. **Enter Expense Details**:
   - Category:
     - Travel (cabs, flights, hotels)
     - Food (meals, restaurant)
     - Other (approved items)
   - Amount
   - Date of expense
   - Description/Business purpose

3. **Attach Receipt**:
   - Tap "Add Receipt"
   - Take photo OR upload file
   - System stores receipt securely

4. **Submit**:
   - Review all details
   - Tap "Submit for Approval"
   - Sent to manager

5. **Wait for Processing**:
   - Notification when approved/rejected
   - If approved, marked for reimbursement
   - Gets paid in next cycle or separate transfer

#### Viewing Expense History

1. **Navigate to Expenses**:
   - Menu → Expenses
   - See all submitted expenses

2. **Filter by Status**:
   - Pending (awaiting approval)
   - Approved (approved, pending reimbursement)
   - Reimbursed (paid)
   - Rejected

3. **View Details**:
   - Tap expense to see receipt
   - View manager comments
   - See approval status

---

### Notifications

#### Managing Notifications

1. **Notification Center**:
   - Tap bell icon (top)
   - See all notifications

2. **Notification Types**:
   - Leave approved/rejected
   - Advance approved/rejected
   - Expense approved/rejected
   - Payslip available
   - Announcement from company
   - System alerts

3. **Mark as Read**:
   - Tap notification to read
   - Swipe to dismiss
   - Tap "Mark All as Read"

#### Setting Preferences

1. **Notification Settings**:
   - Menu → Settings → Notifications
   - Toggle notifications on/off:
     - Approvals
     - Payslip alerts
     - Leave reminders
     - System updates

---

### Payslips & Payroll

#### Viewing Payslips

1. **Navigate to Payslips**:
   - Menu → Payroll → My Payslips
   - See all previous payslips

2. **For Each Payslip**:
   - Month/Year
   - Gross salary
   - Deductions:
     - Tax
     - Insurance
     - Loan repayment
     - Advance repayment
   - Allowances
   - Net salary (amount you receive)

3. **Download**:
   - Tap payslip
   - Tap "Download"
   - Saved as PDF to device

#### Understanding Payslip

```
Sample Payslip Layout:
---
Period: November 2026
Gross Salary: ₹100,000

Earnings:
  Base Salary: ₹100,000
  Travel Allowance: ₹5,000
  Food Allowance: ₹2,000

Deductions:
  Income Tax: ₹10,000
  Advance Repayment: ₹5,000
  Loan EMI: ₹2,000
  Insurance: ₹1,000

Net Salary: ₹89,000
---
```

---

### Reports & Analytics

#### Viewing Your Reports

1. **Navigate to Reports**:
   - Menu → Reports
   - You can only see your own data

2. **Available Reports**:
   - Attendance summary
   - Leave balance summary
   - Financial summary (advances, loans, expenses)

3. **Export**:
   - Tap "Export"
   - Choose format: PDF, Excel
   - Download to device

---

### Profile Management

#### Updating Your Profile

1. **Tap Settings** (bottom right):
   - Select "My Profile"

2. **Can Edit**:
   - Phone number
   - Emergency contact
   - Address (optional)
   - Bank account (for payments)

3. **Cannot Edit**:
   - Name (contact HR)
   - Email (contact HR)
   - Department (contact HR)
   - Salary (view only)

#### Changing Password

1. **Settings → Security**:
   - Tap "Change Password"
   - Enter current password
   - Enter new password (8+ characters)
   - Confirm new password
   - Tap "Update"

#### Logout

1. **Settings → Account**:
   - Tap "Logout"
   - Confirm
   - App returns to login screen

---

### Offline Mode

#### Using App Offline

**When Internet Unavailable**:
- Check-in/check-out still works
- Data stored locally
- See offline indicator (orange banner)

**After Internet Restored**:
- Automatic sync starts
- See sync status at top
- All local changes synced to server

**What Works Offline**:
- ✅ Check-in/Check-out
- ✅ View history (cached data)
- ✅ Read notifications

**What Doesn't Work Offline**:
- ❌ Submit new leave/expense
- ❌ View latest updates
- ❌ Download payslips

---

### Troubleshooting for Employees

**Q: Check-in failed, but app shows "Checked In"**
- A: App stored locally, will sync when internet back. No duplicate will occur.

**Q: Advance request rejected**
- A: Check approval email for reason. Common causes:
  - Outstanding balance too high
  - Salary too low
  - Policy limits exceeded
  Contact HR to appeal or adjust request.

**Q: Payslip not downloading**
- A: Ensure internet connection is stable. Try again or contact HR.

**Q: Leave not appearing on calendar after approval**
- A: Refresh app (pull down on screen). Approve time may be 1-2 minutes.

**Q: Can't submit expense - button disabled**
- A: Check if submission period is closed (usually closed after payroll date).

**Q: GPS location won't turn on**
- A: Check if GPS is enabled in phone Settings.
  - Android: Settings → Location → On
  - Turn off airplane mode
  - Ensure app has location permission

---

---

## ❓ FAQ & Troubleshooting

### General Questions

**Q: How do I log in?**
- A: Use your company email and password. First time? Use link from invitation email.

**Q: I forgot my password, what do I do?**
- A: Tap "Forgot Password" on login screen. Click link in email to reset.

**Q: What if I can't find the email invitation?**
- A: Check spam folder. Ask HR/Admin to resend.

**Q: Can I use the app on multiple devices?**
- A: Yes. Log in on any device. Data syncs across devices.

**Q: What happens to my data if I change devices?**
- A: Your data stays on the server. Just log in on new device.

---

### Attendance Questions

**Q: Can I check in early?**
- A: Depends on company policy. Usually allowed 15 minutes before shift start.

**Q: What if I forgot to check in?**
- A: Use Manual Punch feature if enabled. Manager approval required.

**Q: Does the app use a lot of battery?**
- A: Normal usage consumes ~5% per hour. GPS during check-in is higher (~10%).

**Q: What if my GPS is not accurate?**
- A: Ensure GPS is on and you have clear sky view. Usually accurate within 100-200m.

---

### Leave Questions

**Q: Can I apply for half-day leave?**
- A: Yes, if policy allows. Select "Half Day" when applying.

**Q: What if my leave gets rejected?**
- A: Check rejection reason in notification. Contact manager to discuss.

**Q: Can I cancel leave after approval?**
- A: Most systems don't allow this. Contact HR if urgent.

**Q: Can I apply for leave before the leave year starts?**
- A: Depends on policy. Usually allowed 30 days in advance.

---

### Financial Questions

**Q: What's the difference between Advance and Loan?**
- A: 
  - **Advance**: Short-term (1-6 months), against future salary, faster approval
  - **Loan**: Long-term (12-60 months), formal terms, requires interest calculation

**Q: Can I get advance if I already have a pending one?**
- A: Depends on policy limits. Check "Max Outstanding" limit.

**Q: What happens if I don't repay advance on time?**
- A: Company policy determines. Usually:
  - Extension available (request from HR)
  - Late fees may apply
  - Future advances suspended

**Q: Can I repay advance early?**
- A: Usually yes. Contact HR to arrange.

**Q: Are expenses taxable income?**
- A: No. Reimbursements are not income. No tax deducted.

---

### Technical Issues

**Q: App keeps crashing**
- A: 
  1. Close app completely (swipe away from recent apps)
  2. Clear cache: Settings → Apps → Workforce → Storage → Clear Cache
  3. Reopen app
  4. If still crashes, uninstall and reinstall

**Q: Sync is not working**
- A:
  1. Check internet connection
  2. Try manual sync (pull down refresh)
  3. Check if pending queue shows failed items
  4. Restart app

**Q: Can't download report**
- A:
  1. Ensure device has storage space
  2. Check internet connection
  3. Try a different format
  4. Contact IT support if problem persists

**Q: App is very slow**
- A:
  1. Clear app cache
  2. Close other apps running
  3. Restart phone
  4. Check if device storage is full

---

### Data Privacy Questions

**Q: Is my data secure?**
- A: Yes. Data encrypted in transit and at rest. Only accessible to authorized users.

**Q: Who can see my salary?**
- A: Only you, HR, payroll admin, and your direct manager (if configured).

**Q: Can manager see my personal info?**
- A: Managers see: name, role, department, attendance, performance. Not: bank, address, personal contact.

**Q: Is my GPS location stored permanently?**
- A: GPS coordinates stored for verification. Usually deleted after 90 days.

---

### Support

**When to Contact IT Support**:
- App crashes repeatedly
- Can't log in after trying reset
- Data seems incorrect
- Technical error messages

**When to Contact HR**:
- Policy questions
- Leave balance questions
- Approval delays
- Advance/loan eligibility

**Contact Details**:
- IT Support: [Email/Phone]
- HR Support: [Email/Phone]
- Emergency: [Emergency hotline]

---

**Last Updated**: November 26, 2026  
**Version**: 1.0.0

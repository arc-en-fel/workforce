# WORKFORCE - CLIENT HANDOFF DOCUMENTATION TEMPLATE

**Project:** Workforce (Payroll, Attendance & Financial Management Platform)  
**Version:** Phase 5-10 Final Release  
**Build Date:** [Auto-filled]  
**Status:** [Auto-filled: PRODUCTION READY]

---

## Table of Contents

1. [Quick Start](#quick-start)
2. [Installation Instructions](#installation-instructions)
3. [Admin User Guide](#admin-user-guide)
4. [Manager User Guide](#manager-user-guide)
5. [Employee User Guide](#employee-user-guide)
6. [Deployment & Recovery](#deployment--recovery)
7. [Known Limitations](#known-limitations)
8. [Client Acceptance Checklist](#client-acceptance-checklist)
9. [Support & Contact](#support--contact)

---

## Quick Start

### For End Users
1. **Install the app** on your Android device (see [Installation](#installation-instructions))
2. **Log in** with provided credentials
3. **Navigate** using the main menu:
   - **Admin:** Full access to all features, company setup, payroll management
   - **Manager:** Access to assigned employees, approval workflows
   - **Employee:** Personal dashboard, requests, reports

### For System Administrators
1. **Deploy** database migrations to hosted Supabase (see [Deployment](#deployment--recovery))
2. **Verify** all tables and functions created
3. **Test** critical workflows (advance creation, payroll calculation)
4. **Install** APK on company devices or distribute via mobile management platform
5. **Configure** user accounts and roles in the Admin dashboard
6. **Enable** push notifications if using Firebase Cloud Messaging

---

## Installation Instructions

### System Requirements
- **Device:** Android 10.0 or later (API level 29+)
- **Storage:** 300 MB free space (app ~100 MB, data stores)
- **Network:** Internet connection required (or offline for attendance)
- **Device Type:** ARM64 or ARM32v7 processor (not Intel/x86)

### Installation Method 1: Direct APK Installation (Recommended for Testing)

**File:** `app-release.apk` (included in this package)

**Steps:**
1. Transfer `app-release.apk` to your Android device
2. Open **Settings** → **Apps & notifications** → **Advanced** → **Install unknown apps**
3. Grant permission to file manager
4. Navigate to `app-release.apk` and tap to install
5. Wait for installation to complete (~30 seconds)
6. Tap **Open** to launch the app

**Note:** If `app-release.apk` is not present, refer to [Build Process](#build-process) below.

### Installation Method 2: Google Play Store (After Submission - Future)

1. Search "Workforce" on Google Play Store
2. Tap **Install**
3. Accept permissions
4. Wait for download and installation
5. Tap **Open**

### Installation Method 3: Mobile Device Management (MDM)

For enterprise deployments:
1. Upload `app-release.apk` to your MDM platform (Intune, MobileIron, etc.)
2. Deploy to device groups via MDM policies
3. Verify installation on target devices

### Post-Installation

**Initial Setup:**
1. Launch app and wait for splash screen
2. Enter your company domain (if prompted)
3. Enter login credentials provided by admin
4. Accept app permissions:
   - **Location:** Required for GPS attendance tracking
   - **Camera:** Optional (for receipt uploads in expenses)
   - **Contacts:** Optional (for employee lookup)
5. App downloads offline data and initializes
6. Main dashboard appears (home screen shows your role-specific features)

---

## Admin User Guide

### Dashboard Overview
The Admin dashboard is your central control panel for the entire Workforce system.

**Key Sections:**
- **Company Setup:** Configure company details, branches, timezones, currency
- **Employee Management:** Add employees, assign roles, manage memberships
- **Payroll:** Create payroll periods, calculate payroll, approve/process payments
- **Attendance:** View company-wide attendance reports, approve unusual shifts
- **Leave Management:** Configure leave policies, approve/reject leave requests
- **Advances & Loans:** Configure policies, approve/disburse employee advances and loans
- **Expenses:** Configure expense categories, approve/reimburse expense claims
- **Allowances & Bonuses:** Define allowances, grant one-time bonuses
- **Notifications:** Send company-wide announcements
- **Reports:** Generate attendance, payroll, leave, advances, loans, expenses reports
- **System:** Configure roles, permissions, audit logs

### Key Workflows

#### Creating a New Payroll Period
1. Go to **Payroll** → **Periods**
2. Click **+ New Period**
3. Enter:
   - Start date and end date
   - Period name (e.g., "Nov 2026")
   - Pay frequency (monthly, bi-weekly, etc.)
4. Click **Create**
5. Period status: "DRAFT"

#### Calculating Payroll
1. Go to **Payroll** → **Periods** → Select period
2. Click **Calculate**
3. System processes:
   - Base salary for all employees
   - Deductions (loans, advances, taxes)
   - Allowances and bonuses
   - Attendance-based adjustments
4. Review calculated amounts
5. Click **Calculate** to finalize (status: "CALCULATED")

#### Approving Payroll
1. Go to **Payroll** → **Periods** → Select period
2. Status should be "CALCULATED"
3. Click **Request Approval** (creates approval record)
4. Second admin reviews and clicks **Approve**
5. Status changes to "APPROVED"

#### Processing Payments
1. Go to **Payroll** → **Periods** → Select period
2. Status must be "APPROVED"
3. Click **Record Payments**
4. Select payment method:
   - Bank Transfer
   - Cash
   - Company Cheque
5. Confirm amounts and click **Process**
6. Status changes to "FINALIZED"

#### Approving Employee Expense Claims
1. Go to **Expenses** → **Pending Claims**
2. Click on claim to view details:
   - Expense category
   - Items and amounts
   - Receipt (if uploaded)
3. Click **Approve** or **Reject**
4. If approved, claim moves to "APPROVED" status
5. Click **Reimburse** to process (status: "REIMBURSED")
6. Amount added to next payroll or processed separately

#### Sending Company Announcements
1. Go to **Notifications** → **Announcements**
2. Click **+ New Announcement**
3. Enter:
   - Title (e.g., "Office Closed for Holiday")
   - Content
   - Priority (LOW, NORMAL, HIGH, URGENT)
   - Target roles (Admin, Manager, Employee)
   - Expiration date (optional)
4. Click **Publish**
5. All targeted users see announcement in notification center

### Reports You Can Generate
- **Attendance Report:** Present/absent days, late arrivals, overtime per employee
- **Payroll Report:** Salary, deductions, net pay per employee, period
- **Leave Report:** Leave taken, remaining balance, pending requests per employee
- **Advance Report:** Outstanding advances, disbursed, repaid amounts per employee
- **Loan Report:** Outstanding loans, disbursed, repaid amounts per employee
- **Expense Report:** Expense claims by category, status, employee

### Common Admin Tasks

**Setting Employee Managers:**
1. Go to **Employee Management**
2. Find employee
3. Click **Assign Manager**
4. Select manager from list
5. Save

**Configuring Leave Policies:**
1. Go to **Leave Management** → **Policies**
2. Click **+ New Policy**
3. Enter:
   - Leave type (e.g., "Casual Leave", "Earned Leave")
   - Annual allocation
   - Carryover rules
   - Application rules
4. Click **Create**

**Reviewing Audit Logs:**
1. Go to **System** → **Audit Logs**
2. Filter by:
   - Date range
   - User
   - Action type
3. View all system activities for compliance

---

## Manager User Guide

### Dashboard Overview
The Manager dashboard shows only employees assigned to you and pending approvals.

**Key Sections:**
- **My Team:** List of employees you manage
- **Pending Approvals:** Leave requests, expense claims, advance requests
- **Reports:** Filtered reports for your team only
- **Attendance:** View team attendance and approve unusual shifts

### Key Workflows

#### Reviewing Employee Leave Requests
1. Go to **Pending Approvals** → **Leave Requests**
2. Click request to view:
   - Employee name
   - Leave type (e.g., "Casual Leave")
   - Dates requested
   - Reason (if provided)
3. Click **Approve** or **Reject**
   - If rejecting, provide reason
4. Status updates (employee notified)

#### Approving Expense Claims
1. Go to **Pending Approvals** → **Expense Claims**
2. Click claim to view:
   - Employee name
   - Expense items and amounts
   - Receipt (if uploaded)
3. Click **Approve** or **Reject**
4. Reason required if rejecting

#### Reviewing Advance/Loan Requests
1. Go to **Pending Approvals** → **Advances** or **Loans**
2. View request details:
   - Amount requested
   - Purpose
   - Proposed repayment terms
3. Click **Approve** or **Reject**
4. If approved, Finance team handles disbursement

#### Approving Unusual Attendance
1. Go to **Attendance** → **Approval Requests**
2. View unusual entries:
   - Late arrival
   - Early departure
   - Overnight shifts
3. Click **Approve** or **Reject** with reason

### Reports Available to Managers
- **Attendance Report** (team only)
- **Leave Report** (team only)
- **Advance Report** (team only)
- **Loan Report** (team only)
- **Expense Report** (team only)

### Exporting Reports
All reports can be exported:
1. Click **Export** button
2. Choose format:
   - CSV (Excel import)
   - XLSX (Excel directly)
   - PDF (print-friendly)
3. File downloaded to device

---

## Employee User Guide

### Dashboard Overview
Your personal workspace for managing your work life and finances.

**Key Sections:**
- **Home:** Daily agenda, pending approvals, notifications
- **Attendance:** Clock in/out, view attendance history
- **Leave Management:** View balance, request leave
- **My Advances:** View outstanding advances, repayment schedule
- **My Loans:** View outstanding loans, repayment schedule
- **Expenses:** Submit expense claims, attach receipts
- **Payroll:** View payslips, download slips as PDF
- **Reports:** Personal reports (attendance, leave, payroll)
- **Notifications:** View all notifications and announcements

### Daily Workflows

#### Clock In to Work
1. Go to **Attendance**
2. Click **Clock In** (shows current time and location if GPS enabled)
3. Confirmation message appears
4. Status changes to "CHECKED_IN"

#### Clock Out from Work
1. Go to **Attendance** → **Active Session**
2. Click **Clock Out**
3. Overtime (if any) calculated
4. Session ends and saved to history

#### Request Leave
1. Go to **Leave Management**
2. Click **+ Request Leave**
3. Enter:
   - Leave type (from available policies)
   - Start and end dates
   - Reason (optional)
4. Click **Submit**
5. Manager receives notification
6. Status: "PENDING_APPROVAL"
7. You'll be notified when approved/rejected

#### Submit Expense Claim
1. Go to **Expenses**
2. Click **+ New Claim**
3. Click **+ Add Item**
4. For each item, enter:
   - Category (from list)
   - Description
   - Amount
   - Date of expense
   - Upload receipt (optional, .jpg/.pdf)
5. Click **Submit**
6. Manager receives notification
7. Status: "PENDING_APPROVAL"

#### Request Advance
1. Go to **My Advances**
2. Click **+ Request Advance**
3. Enter:
   - Amount requested
   - Purpose (optional)
   - Preferred repayment period
4. Click **Submit**
5. Manager/Admin receives notification
6. Status: "PENDING_APPROVAL"
7. If approved, funds added to next payroll or processed separately

#### View Payslip
1. Go to **Payroll**
2. Find payslip for the month
3. Click to view:
   - Base salary
   - Allowances
   - Deductions (loans, advances, taxes)
   - Net pay
4. Click **Download PDF** to save to device

### Reports Available to You
- **My Attendance:** Personal attendance history with statistics
- **My Leave:** Leave balance, used days, pending requests
- **My Payroll:** All payslips with calculation breakdown
- **My Expenses:** All expense claims and reimbursements

---

## Deployment & Recovery

### Initial Database Deployment

**Prerequisites:**
- Supabase project created: ejcfjqxjogcnuwygrmds
- Supabase CLI installed on your machine
- Access to project credentials

**Deployment Steps:**
1. Navigate to project directory:
   ```bash
   cd /path/to/workforce
   ```

2. Link to Supabase project:
   ```bash
   supabase link --project-id ejcfjqxjogcnuwygrmds
   ```

3. Deploy all migrations:
   ```bash
   supabase db push --remote
   ```

4. Verify deployment:
   ```bash
   supabase db migrations list --remote
   ```

   Expected output: 32 migrations listed, all marked "COMPLETED"

5. Verify critical tables exist:
   ```sql
   SELECT COUNT(*) as table_count 
   FROM information_schema.tables 
   WHERE table_schema = 'public';
   ```

   Expected: 68 tables

### Disaster Recovery - Restoring from Backup

**If** database becomes corrupted or data is accidentally deleted:

**Recovery Steps:**
1. **Stop the application** - Prevent further data modifications

2. **Assess damage:**
   - Determine what was lost
   - Identify when it happened
   - Check if backup is available

3. **Restore from backup** (if available):
   ```bash
   # Backup file: Workforce_backup_[date].sql
   psql postgresql://user:password@host:5432/postgres < Workforce_backup_[date].sql
   ```

4. **Verify restoration:**
   - Check row counts in critical tables
   - Verify referential integrity
   - Test critical workflows

5. **Restart application:**
   - Redeploy app to users
   - Verify no data loss

### Regular Backups

**Recommended Schedule:** Weekly (or daily for high-traffic systems)

**Backup Command:**
```bash
supabase db pull --remote > Workforce_backup_$(date +%Y%m%d).sql
```

**Backup Storage:**
- Keep backups on secure external drive
- Cloud storage (Google Drive, OneDrive, S3) for redundancy
- At least 4 weeks of daily backups retained

### Database Monitoring

**Check Database Health:**
1. Log in to Supabase dashboard
2. Go to **Database** → **Health**
3. Monitor:
   - Connection count
   - Query performance
   - Storage usage
   - CPU/Memory

**Check Error Logs:**
1. Go to **Logs** → **Database**
2. Filter by error level
3. Review recent errors
4. Take corrective action if needed

---

## Known Limitations

### Phase 5-10 Features
- ✅ Fully Implemented and Tested

### Device Support
- **Android:** Version 10.0+ (API 29+), ARM processors only
- **iOS:** Version 12.0+ (not tested on Windows, requires macOS)
- **Web:** Not supported in current version

### Offline Functionality
- ✅ Attendance tracking works offline
- ✅ Entered data syncs when connection restored
- ⚠️ Other features require internet connection

### Performance Constraints
- Large payroll periods (10,000+ employees) may take 2-3 minutes to calculate
- Large report exports (50,000+ rows) may take 1-2 minutes
- Concurrent users recommended: 1-500 (scales with Supabase plan)

### Browser Support (Admin Dashboard - Future Web Version)
- Not currently available
- Admin tasks currently via mobile app only

### Currency Support
- Fixed per company (selected during setup)
- Cannot change after company creation
- Multi-currency per employee not supported

### Financial Precision
- All monetary amounts: 2 decimal places
- Calculations: 100% accurate to 2 decimals (no rounding errors)
- Negative pay prevented by system

### Security & Authentication
- ✅ All company data isolated by RLS
- ✅ Managers see only their employees
- ✅ Employees see only their data
- ⚠️ Session expires after 1 hour of inactivity (security feature)

### GPS Features
- Requires device location permission
- Accuracy: ±50-100 meters typical
- Works offline but coordinates only stored when online
- GPS spoofing not detected (if cheating is concern, enable manual approval)

---

## Client Acceptance Checklist

**Instructions:** Have the client/stakeholder sign off on each category:

### Installation & Access
- [ ] App installed successfully on test device
- [ ] Login successful with provided credentials
- [ ] All three roles (Admin, Manager, Employee) accessible
- [ ] Navigation between screens works smoothly

### Core Features - Admin
- [ ] Admin dashboard displays all sections
- [ ] Can create payroll period
- [ ] Can calculate payroll for test period
- [ ] Can view and approve employee requests
- [ ] Can send company announcements
- [ ] Can generate reports (attendance, payroll, leave)
- [ ] Can export reports (CSV, XLSX, PDF)
- [ ] Audit logs record all actions

### Core Features - Manager
- [ ] Can see assigned employees only
- [ ] Can view pending approvals (leave, expenses, advances)
- [ ] Can approve/reject requests
- [ ] Can view filtered reports for team
- [ ] Cannot see other teams' data

### Core Features - Employee
- [ ] Can clock in/out (attendance works)
- [ ] Can request leave
- [ ] Can submit expense claim with receipt
- [ ] Can request advance/loan
- [ ] Can view payslip
- [ ] Can view personal reports
- [ ] Cannot access admin/manager functions

### Data Security
- [ ] Company data isolated (can't see other companies)
- [ ] Cross-company access denied
- [ ] RLS policies enforced
- [ ] Sensitive data encrypted
- [ ] Audit logs complete

### Performance
- [ ] App launches in < 3 seconds
- [ ] Screen transitions smooth (< 500ms)
- [ ] Reports generate in reasonable time (< 30 sec)
- [ ] No crashes or freezes observed
- [ ] Offline attendance works

### Offline Mode
- [ ] Attendance tracking works without internet
- [ ] Data syncs when connection restored
- [ ] No data loss during offline use

### Notifications
- [ ] Notifications appear in notification center
- [ ] Read/unread states work
- [ ] Announcements visible to intended users
- [ ] Deep links navigate to correct screens

### Financial Workflows
- [ ] Advance creation and approval works
- [ ] Loan creation and approval works
- [ ] Advance repayment calculates correctly
- [ ] Loan repayment calculates correctly
- [ ] Payroll integration works (deductions appear)

### Deployment
- [ ] Database deployed successfully to hosted environment
- [ ] All migrations applied without errors
- [ ] Production data intact and verified
- [ ] Database backups created and verified
- [ ] Recovery process documented and tested

### Documentation
- [ ] User guides provided (Admin, Manager, Employee)
- [ ] Installation instructions clear
- [ ] Deployment guide complete
- [ ] Recovery procedures documented
- [ ] Support contact information provided

### Sign-Off

**By signing below, the client confirms all features and requirements have been tested and verified to work as expected.**

| Role | Name | Signature | Date |
|------|------|-----------|------|
| Project Lead | ________________ | ________________ | __________ |
| IT Admin | ________________ | ________________ | __________ |
| Finance Lead | ________________ | ________________ | __________ |
| HR Lead | ________________ | ________________ | __________ |

**Additional Comments:**
```
_________________________________________________________________

_________________________________________________________________

_________________________________________________________________
```

---

## Support & Contact

### For Issues or Questions

**Technical Support:**
- Email: [support@pagarbook.com]
- Phone: [+1-XXX-XXX-XXXX]
- Hours: [Monday-Friday, 9 AM - 5 PM IST]

**Bug Reports:**
- Email with:
  1. Description of issue
  2. Steps to reproduce
  3. Device/OS version
  4. Screenshots or error messages

**Feature Requests:**
- Email: [features@pagarbook.com]
- Include use case and business value

### Documentation & Resources
- **User Guides:** Included in this package
- **FAQ:** [www.pagarbook.com/faq]
- **Knowledge Base:** [kb.pagarbook.com]
- **Community Forum:** [community.pagarbook.com]

### Training & Onboarding
- **Admin Training:** [Online video course link]
- **Employee Training:** [Online video course link]
- **Manager Training:** [Online video course link]

### License & Terms
- **License:** See LICENSE.md
- **Terms of Service:** See TERMS.md
- **Privacy Policy:** See PRIVACY.md
- **Data Processing:** See DATA_PROCESSING.md

---

**Version:** 1.0  
**Last Updated:** [Auto-filled]  
**Next Review:** [Auto-filled: 30 days after client delivery]


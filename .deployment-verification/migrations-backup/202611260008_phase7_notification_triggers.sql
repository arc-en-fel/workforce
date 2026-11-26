-- Phase 7: Notification Triggers
-- Date: 26 November 2026
-- Sets up triggers for automatic notification creation on events

BEGIN;

-- Trigger on attendance records (if table exists)
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'attendance_records') THEN
    DROP TRIGGER IF EXISTS notify_attendance_trigger ON attendance_records;
    CREATE TRIGGER notify_attendance_trigger
      AFTER INSERT OR UPDATE ON attendance_records
      FOR EACH ROW
      EXECUTE FUNCTION public.notify_attendance_recorded_v1();
  END IF;
END $$;

-- Trigger on leave requests (if table exists)
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'leave_requests') THEN
    DROP TRIGGER IF EXISTS notify_leave_trigger ON leave_requests;
    CREATE TRIGGER notify_leave_trigger
      AFTER UPDATE ON leave_requests
      FOR EACH ROW
      EXECUTE FUNCTION public.notify_leave_status_v1();
  END IF;
END $$;

-- Trigger on advance requests (if table exists)
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'advance_requests') THEN
    DROP TRIGGER IF EXISTS notify_advance_trigger ON advance_requests;
    CREATE TRIGGER notify_advance_trigger
      AFTER UPDATE ON advance_requests
      FOR EACH ROW
      EXECUTE FUNCTION public.notify_advance_status_v1();
  END IF;
END $$;

-- Trigger on loan applications (if table exists)
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'loan_applications') THEN
    DROP TRIGGER IF EXISTS notify_loan_trigger ON loan_applications;
    CREATE TRIGGER notify_loan_trigger
      AFTER UPDATE ON loan_applications
      FOR EACH ROW
      EXECUTE FUNCTION public.notify_loan_status_v1();
  END IF;
END $$;

-- Trigger on expense claims (if table exists)
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'expense_claims') THEN
    DROP TRIGGER IF EXISTS notify_expense_trigger ON expense_claims;
    CREATE TRIGGER notify_expense_trigger
      AFTER UPDATE ON expense_claims
      FOR EACH ROW
      EXECUTE FUNCTION public.notify_expense_status_v1();
  END IF;
END $$;

-- Trigger on payroll periods (if table exists)
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'payroll_periods') THEN
    DROP TRIGGER IF EXISTS notify_payroll_trigger ON payroll_periods;
    CREATE TRIGGER notify_payroll_trigger
      AFTER UPDATE ON payroll_periods
      FOR EACH ROW
      EXECUTE FUNCTION public.notify_payroll_finalized_v1();
  END IF;
END $$;

COMMIT;

-- Phase 9: Offline Attendance and Location Enhancements
-- Date: 26 November 2026
-- Adds: Offline sync queue, local pending state tracking, conflict resolution

BEGIN;

-- Table: Offline Attendance Queue (for local mobile persistence)
-- Note: This is a server-side audit log. Actual offline data persists locally on mobile device.
CREATE TABLE public.offline_attendance_queue (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  queue_id TEXT NOT NULL UNIQUE,  -- Mobile device generated ID for deduplication
  
  operation_type TEXT NOT NULL CHECK (operation_type IN ('CHECK_IN', 'CHECK_OUT', 'CORRECTION')),
  
  -- Data from offline operation
  intended_timestamp TIMESTAMPTZ NOT NULL,
  local_device_timestamp TIMESTAMPTZ NOT NULL,
  
  -- Location data
  latitude NUMERIC(10,8),
  longitude NUMERIC(11,8),
  accuracy_meters NUMERIC(10,2),
  
  sync_status TEXT NOT NULL DEFAULT 'PENDING' CHECK (sync_status IN ('PENDING', 'SYNCED', 'FAILED', 'CONFLICT', 'MANUAL_REVIEW')),
  
  sync_attempts INTEGER NOT NULL DEFAULT 0,
  last_sync_attempt TIMESTAMPTZ,
  
  conflict_reason TEXT,
  resolution TEXT,
  
  applied_session_id UUID,  -- Which session this created/updated
  
  device_id TEXT,
  app_version TEXT,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, applied_session_id) REFERENCES public.attendance_sessions(company_id, id) ON DELETE SET NULL
);

CREATE INDEX offline_queue_employee_pending ON public.offline_attendance_queue(employee_id, sync_status);
CREATE INDEX offline_queue_intended_timestamp ON public.offline_attendance_queue(intended_timestamp DESC);
CREATE INDEX offline_queue_created_at ON public.offline_attendance_queue(created_at DESC);

ALTER TABLE public.offline_attendance_queue ENABLE ROW LEVEL SECURITY;

CREATE POLICY offline_queue_read_own ON public.offline_attendance_queue
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND employee_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
  );

CREATE POLICY offline_queue_admin_all ON public.offline_attendance_queue
  FOR ALL
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'ADMIN'
  );

-- Table: Attendance Sync History (tracking sync events)
CREATE TABLE public.attendance_sync_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  queue_id UUID NOT NULL,
  
  sync_type TEXT NOT NULL CHECK (sync_type IN ('AUTO_RETRY', 'MANUAL_SYNC', 'CONFLICT_RESOLUTION', 'ADMIN_INTERVENTION')),
  
  status_before TEXT,
  status_after TEXT,
  
  success BOOLEAN NOT NULL,
  error_message TEXT,
  
  server_timestamp TIMESTAMPTZ,
  device_timestamp TIMESTAMPTZ,
  
  timestamp_offset_ms INTEGER,  -- Server time minus device time
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, queue_id) REFERENCES public.offline_attendance_queue(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX sync_history_queue ON public.attendance_sync_history(queue_id);
CREATE INDEX sync_history_created_at ON public.attendance_sync_history(created_at DESC);

-- ============================================================================
-- OFFLINE ATTENDANCE MANAGEMENT RPCs
-- ============================================================================

CREATE OR REPLACE FUNCTION public.enqueue_offline_attendance_v1(
  p_company_id UUID,
  p_employee_id UUID,
  p_operation_type TEXT,
  p_queue_id TEXT,
  p_intended_timestamp TIMESTAMPTZ,
  p_local_device_timestamp TIMESTAMPTZ,
  p_latitude NUMERIC DEFAULT NULL,
  p_longitude NUMERIC DEFAULT NULL,
  p_accuracy_meters NUMERIC DEFAULT NULL,
  p_device_id TEXT DEFAULT NULL,
  p_app_version TEXT DEFAULT NULL
)
RETURNS TABLE(
  queue_id TEXT,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_queue_id TEXT;
  v_exists BOOLEAN;
BEGIN
  -- Get authenticated actor
  SELECT id INTO v_actor_id FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::TEXT, 'ERROR'::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Employee can only enqueue own, Admin can enqueue for anyone
  IF (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'EMPLOYEE' THEN
    IF p_employee_id != v_actor_id THEN
      RETURN QUERY SELECT NULL::TEXT, 'ERROR'::TEXT, 'FORBIDDEN'::TEXT;
      RETURN;
    END IF;
  END IF;

  -- Check for duplicate queue_id (idempotency)
  SELECT EXISTS(SELECT 1 FROM public.offline_attendance_queue WHERE queue_id = p_queue_id) INTO v_exists;
  IF v_exists THEN
    SELECT queue_id INTO v_queue_id FROM public.offline_attendance_queue WHERE queue_id = p_queue_id;
    RETURN QUERY SELECT v_queue_id, 'DUPLICATE'::TEXT, NULL::TEXT;
    RETURN;
  END IF;

  -- Insert into queue
  INSERT INTO public.offline_attendance_queue (
    company_id,
    employee_id,
    queue_id,
    operation_type,
    intended_timestamp,
    local_device_timestamp,
    latitude,
    longitude,
    accuracy_meters,
    device_id,
    app_version
  ) VALUES (
    p_company_id,
    p_employee_id,
    p_queue_id,
    p_operation_type,
    p_intended_timestamp,
    p_local_device_timestamp,
    p_latitude,
    p_longitude,
    p_accuracy_meters,
    p_device_id,
    p_app_version
  );

  RETURN QUERY SELECT p_queue_id, 'QUEUED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.get_pending_offline_operations_v1(
  p_company_id UUID,
  p_employee_id UUID
)
RETURNS TABLE(
  queue_id TEXT,
  operation_type TEXT,
  sync_status TEXT,
  intended_timestamp TIMESTAMPTZ,
  sync_attempts INTEGER,
  conflict_reason TEXT,
  created_at TIMESTAMPTZ
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    oaq.queue_id,
    oaq.operation_type,
    oaq.sync_status,
    oaq.intended_timestamp,
    oaq.sync_attempts,
    oaq.conflict_reason,
    oaq.created_at
  FROM public.offline_attendance_queue oaq
  WHERE oaq.company_id = p_company_id
    AND oaq.employee_id = p_employee_id
    AND oaq.sync_status IN ('PENDING', 'CONFLICT', 'FAILED')
  ORDER BY oaq.intended_timestamp DESC;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.resolve_offline_conflict_v1(
  p_company_id UUID,
  p_queue_id TEXT,
  p_resolution TEXT
)
RETURNS TABLE(
  queue_id TEXT,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::TEXT, 'ERROR'::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin or Employee (own records)
  IF v_actor_role NOT IN ('ADMIN', 'MANAGER') THEN
    RETURN QUERY SELECT NULL::TEXT, 'ERROR'::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Update queue entry
  UPDATE public.offline_attendance_queue
  SET
    sync_status = 'MANUAL_REVIEW',
    resolution = p_resolution
  WHERE company_id = p_company_id
    AND queue_id = p_queue_id
    AND sync_status = 'CONFLICT';

  RETURN QUERY SELECT p_queue_id, 'RESOLVED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

COMMIT;

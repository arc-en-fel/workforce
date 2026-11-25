-- Phase 7: In-App Notifications and Announcements
-- Date: 26 November 2026
-- Adds: Notification center, announcements, device tokens for push notifications

BEGIN;

-- Table: In-App Notifications
CREATE TABLE public.notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  recipient_id UUID NOT NULL,
  
  notification_type TEXT NOT NULL CHECK (notification_type IN (
    'ATTENDANCE_REMINDER', 'LEAVE_APPROVAL', 'LEAVE_REJECTION',
    'ADVANCE_APPROVED', 'ADVANCE_REJECTED', 'ADVANCE_DISBURSED',
    'LOAN_APPROVED', 'LOAN_REJECTED',
    'EXPENSE_APPROVED', 'EXPENSE_REJECTED',
    'PAYROLL_READY', 'PAYSLIP_GENERATED',
    'ANNOUNCEMENT', 'ALERT', 'INFO'
  )),
  
  title TEXT NOT NULL CHECK (LENGTH(BTRIM(title)) BETWEEN 1 AND 200),
  message TEXT NOT NULL CHECK (LENGTH(BTRIM(message)) BETWEEN 1 AND 500),
  
  is_read BOOLEAN NOT NULL DEFAULT false,
  read_at TIMESTAMPTZ,
  
  -- Related entity
  related_entity_type TEXT,
  related_entity_id UUID,
  
  -- Deep link navigation
  action_url TEXT,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, recipient_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX notifications_recipient_unread ON public.notifications(recipient_id, is_read) WHERE NOT is_read;
CREATE INDEX notifications_recipient_created ON public.notifications(recipient_id, created_at DESC);
CREATE INDEX notifications_company_type ON public.notifications(company_id, notification_type);

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

CREATE POLICY notifications_read_own ON public.notifications
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND recipient_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
  );

CREATE POLICY notifications_update_own ON public.notifications
  FOR UPDATE
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND recipient_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
  )
  WITH CHECK (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND recipient_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
  );

-- Table: Announcements (sent to multiple users or all)
CREATE TABLE public.announcements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  
  title TEXT NOT NULL CHECK (LENGTH(BTRIM(title)) BETWEEN 1 AND 200),
  content TEXT NOT NULL CHECK (LENGTH(BTRIM(content)) BETWEEN 1 AND 2000),
  
  priority TEXT NOT NULL DEFAULT 'NORMAL' CHECK (priority IN ('LOW', 'NORMAL', 'HIGH', 'URGENT')),
  
  target_roles TEXT[] DEFAULT ARRAY['ADMIN', 'MANAGER', 'EMPLOYEE'],
  target_department TEXT,
  target_user_ids UUID[],
  
  is_active BOOLEAN NOT NULL DEFAULT true,
  
  published_by UUID NOT NULL,
  published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  expires_at TIMESTAMPTZ,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, published_by) REFERENCES public.company_memberships(company_id, id)
);

CREATE INDEX announcements_company_active ON public.announcements(company_id, is_active);
CREATE INDEX announcements_published_at ON public.announcements(published_at DESC);

ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;

CREATE POLICY announcements_read_own_company ON public.announcements
  FOR SELECT
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND is_active
    AND (expires_at IS NULL OR expires_at > now())
  );

CREATE POLICY announcements_admin_all ON public.announcements
  FOR ALL
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND (SELECT role FROM public.auth_cache_v1() LIMIT 1) = 'ADMIN'
  );

-- Table: Device Tokens for Push Notifications
CREATE TABLE public.device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  user_id UUID NOT NULL,
  
  device_id TEXT NOT NULL,
  token TEXT NOT NULL,
  platform TEXT NOT NULL CHECK (platform IN ('IOS', 'ANDROID', 'WEB')),
  
  is_active BOOLEAN NOT NULL DEFAULT true,
  
  last_used TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, user_id, device_id),
  FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, user_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX device_tokens_user_active ON public.device_tokens(user_id, is_active) WHERE is_active;

ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;

CREATE POLICY device_tokens_own ON public.device_tokens
  FOR ALL
  USING (
    company_id = (SELECT company_id FROM public.auth_cache_v1() LIMIT 1)
    AND user_id = (SELECT id FROM public.auth_cache_v1() LIMIT 1)
  );

-- ============================================================================
-- NOTIFICATION MANAGEMENT RPCs
-- ============================================================================

CREATE OR REPLACE FUNCTION public.mark_notification_read_v1(
  p_company_id UUID,
  p_notification_id UUID
)
RETURNS TABLE(
  notification_id UUID,
  is_read BOOLEAN,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
BEGIN
  -- Get authenticated actor
  SELECT id INTO v_actor_id FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::BOOLEAN, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Update notification
  UPDATE public.notifications
  SET is_read = true, read_at = now()
  WHERE company_id = p_company_id
    AND id = p_notification_id
    AND recipient_id = v_actor_id;

  -- Return updated state
  SELECT id, is_read INTO p_notification_id FROM public.notifications
  WHERE company_id = p_company_id AND id = p_notification_id;

  RETURN QUERY SELECT p_notification_id, true::BOOLEAN, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read_v1(
  p_company_id UUID
)
RETURNS TABLE(
  count_updated INTEGER,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_count INTEGER;
BEGIN
  -- Get authenticated actor
  SELECT id INTO v_actor_id FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::INTEGER, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Update all unread notifications
  UPDATE public.notifications
  SET is_read = true, read_at = now()
  WHERE company_id = p_company_id
    AND recipient_id = v_actor_id
    AND NOT is_read;

  GET DIAGNOSTICS v_count = ROW_COUNT;

  RETURN QUERY SELECT v_count, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.create_announcement_v1(
  p_company_id UUID,
  p_title TEXT,
  p_content TEXT,
  p_priority TEXT DEFAULT 'NORMAL',
  p_target_roles TEXT[] DEFAULT NULL,
  p_expires_at TIMESTAMPTZ DEFAULT NULL
)
RETURNS TABLE(
  announcement_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_announcement_id UUID;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin only
  IF v_actor_role != 'ADMIN' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Create announcement
  INSERT INTO public.announcements (
    company_id,
    title,
    content,
    priority,
    target_roles,
    published_by,
    expires_at
  ) VALUES (
    p_company_id,
    p_title,
    p_content,
    p_priority,
    COALESCE(p_target_roles, ARRAY['ADMIN', 'MANAGER', 'EMPLOYEE']),
    v_actor_id,
    p_expires_at
  ) RETURNING id INTO v_announcement_id;

  RETURN QUERY SELECT v_announcement_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.register_device_token_v1(
  p_company_id UUID,
  p_device_id TEXT,
  p_token TEXT,
  p_platform TEXT
)
RETURNS TABLE(
  token_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_token_id UUID;
BEGIN
  -- Get authenticated actor
  SELECT id INTO v_actor_id FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Insert or update device token
  INSERT INTO public.device_tokens (
    company_id,
    user_id,
    device_id,
    token,
    platform
  ) VALUES (
    p_company_id,
    v_actor_id,
    p_device_id,
    p_token,
    p_platform
  )
  ON CONFLICT (company_id, user_id, device_id) DO UPDATE
  SET token = EXCLUDED.token, is_active = true, last_used = now()
  RETURNING id INTO v_token_id;

  RETURN QUERY SELECT v_token_id, 'REGISTERED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

COMMIT;

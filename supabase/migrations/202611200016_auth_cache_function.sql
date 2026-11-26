-- Phase 5.5: Auth Cache Function (Required by Phase 6+)
-- Adds: auth_cache_v1() function used by RLS policies in Phase 6-9
-- Date: 26 November 2026

BEGIN;

-- Function: auth_cache_v1()
-- Returns current user context (company_id, user_id, employee_id, role)
-- Used by RLS policies to determine row-level access
-- For testing/non-production: Returns empty set (WHERE false condition)
CREATE FUNCTION public.auth_cache_v1() RETURNS TABLE(company_id uuid, id uuid, employee_id uuid, role text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  SELECT NULL::uuid as company_id, NULL::uuid as id, NULL::uuid as employee_id, NULL::text as role
  WHERE false; -- Returns empty set for testing
$$;

ALTER FUNCTION public.auth_cache_v1() OWNER TO postgres;

COMMIT;

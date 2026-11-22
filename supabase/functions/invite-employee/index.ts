import { createClient } from "npm:@supabase/supabase-js@2.98.0";

const response = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

const isUuid = (value: unknown): value is string =>
  typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);

// Hosted projects may disable legacy API keys. Prefer the named modern keys
// injected by Supabase, retaining compatibility with the local legacy stack.
function projectKey(dictionaryName: string, legacyName: string): string | undefined {
  const raw = Deno.env.get(dictionaryName);
  if (!raw) return Deno.env.get(legacyName);
  try {
    const keys = JSON.parse(raw);
    if (!keys || Array.isArray(keys) || typeof keys !== "object") return undefined;
    const key = keys[Deno.env.get("INVITE_API_KEY_NAME") ?? "default"];
    return typeof key === "string" && key.length > 0 ? key : undefined;
  } catch {
    return undefined;
  }
}

async function handleInvitation(request: Request): Promise<Response> {
  if (request.method !== "POST") return response(405, { error: "METHOD_NOT_ALLOWED" });
  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) return response(401, { error: "UNAUTHENTICATED" });
  const url = Deno.env.get("SUPABASE_URL");
  const publicKey = projectKey("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY");
  const serviceKey = projectKey("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY");
  const redirectTo = Deno.env.get("INVITE_REDIRECT_URL");
  if (!url || !publicKey || !serviceKey || !redirectTo) return response(503, { error: "INVITATION_SERVICE_NOT_CONFIGURED" });
  // Never accept redirectTo from a client; it could exfiltrate an Auth session.
  const caller = createClient(url, publicKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: identity, error: identityError } = await caller.auth.getUser(authorization.slice(7));
  if (identityError || !identity.user) return response(401, { error: "UNAUTHENTICATED" });
  let body: Record<string, unknown>;
  try {
    const text = await request.text();
    if (text.length > 4096) return response(413, { error: "REQUEST_TOO_LARGE" });
    body = JSON.parse(text);
    if (!body || Array.isArray(body) || typeof body !== "object") throw new Error("invalid body");
  } catch {
    return response(400, { error: "INVALID_REQUEST" });
  }
  const { company_id, employee_id, email, role, idempotency_key } = body;
  if (!isUuid(company_id) || !isUuid(idempotency_key) || (employee_id != null && !isUuid(employee_id)) ||
    typeof email !== "string" || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim()) ||
    !["admin", "manager", "employee"].includes(String(role))) {
    return response(400, { error: "INVALID_INVITATION" });
  }
  const { data: prepared, error: preparationError } = await caller.rpc("prepare_employee_invitation", {
    p_company_id: company_id,
    p_employee_id: employee_id ?? null,
    p_email: email.trim().toLowerCase(),
    p_role: role,
    p_idempotency_key: idempotency_key,
  });
  if (preparationError) {
    const forbidden = preparationError.code === "42501";
    const duplicate = preparationError.code === "23505";
    return response(forbidden ? 403 : 409, { error: forbidden ? "FORBIDDEN" : duplicate ? "INVITATION_ALREADY_PENDING" : "INVITATION_NOT_ALLOWED" });
  }
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  // Re-read persisted delivery state rather than a cached command receipt.
  const { data: invitation, error: stateError } = await admin.from("employee_invitations")
    .select("id,email,status,delivery_status,expires_at,delivery_attempts")
    .eq("id", prepared.invitation_id).single();
  if (stateError || !invitation) return response(500, { error: "INVITATION_STATE_UNAVAILABLE" });
  if (!["pending", "sent"].includes(invitation.status) || new Date(invitation.expires_at).getTime() <= Date.now()) {
    return response(409, { error: "INVITATION_NO_LONGER_PENDING" });
  }
  if (["sent", "existing_account"].includes(invitation.delivery_status)) {
    return response(200, { invitation_id: invitation.id, status: invitation.status, existing_account: invitation.delivery_status === "existing_account" });
  }
  if (invitation.delivery_attempts >= 10) return response(429, { error: "INVITATION_RETRY_LIMIT", invitation_id: invitation.id });
  const { data: claimed, error: claimError } = await admin.rpc("claim_invitation_delivery", {
    p_invitation_id: invitation.id,
  });
  if (claimError) return response(503, { error: "INVITATION_DELIVERY_UNAVAILABLE" });
  if (!claimed) return response(202, { invitation_id: invitation.id, status: "sending", existing_account: false });
  const { error: inviteError } = await admin.auth.admin.inviteUserByEmail(invitation.email, { redirectTo });
  // Existing verified users sign in normally. We never reset their password or
  // claim an email was sent when Auth declined to create another account.
  const existingAccount = inviteError?.code === "email_exists" || inviteError?.code === "user_already_exists" ||
    (inviteError?.status === 422 && /already.*registered|already.*exists/i.test(inviteError.message));
  const delivery = inviteError ? (existingAccount ? "existing_account" : "failed") : "sent";
  const { error: recordError } = await admin.rpc("record_invitation_delivery", {
    p_invitation_id: invitation.id,
    p_delivery_status: delivery,
  });
  if (recordError) return response(503, { error: "DELIVERY_STATUS_PENDING_RETRY", invitation_id: invitation.id });
  if (inviteError && !existingAccount) return response(502, { error: "INVITATION_EMAIL_FAILED", invitation_id: invitation.id });
  return response(200, { invitation_id: invitation.id, status: delivery === "sent" ? "sent" : "pending", existing_account: existingAccount });
}

Deno.serve((request: Request) => handleInvitation(request).catch(() =>
  response(503, { error: "INVITATION_SERVICE_UNAVAILABLE" })
));

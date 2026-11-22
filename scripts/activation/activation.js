// No tokens or passwords are written to local/session storage, URLs or logs.
const fragment = new URLSearchParams(location.hash.slice(1));
let accessToken = fragment.get('access_token');
const callbackError = fragment.has('error') || new URL(location.href).searchParams.has('error');
fragment.delete('access_token'); fragment.delete('refresh_token');
history.replaceState(null, '', '/activation');
const status = document.querySelector('#status');
const passwordForm = document.querySelector('#password-form');
const loginForm = document.querySelector('#login-form');
const workspace = document.querySelector('#workspace');
let config;
let busy = false;
function show(message, error = false) { status.textContent = message; status.classList.toggle('error', error); }
function report(event) { void fetch('/event', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ event }) }).catch(() => {}); }
async function api(path, { method = 'GET', body, token = accessToken } = {}) {
  const headers = { apikey: config.key, 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const response = await fetch(`${config.url}${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body), redirect: 'error', signal: AbortSignal.timeout(20000) });
  const data = await response.json().catch(() => null);
  if (!response.ok) {
    const code = data?.error_code ?? data?.code;
    if (code === 'reauthentication_needed') throw new Error('This session requires fresh verification. Sign in again before changing your password.');
    if (code === 'weak_password') throw new Error('Choose a stronger password with at least 12 characters.');
    if (response.status === 429) throw new Error('Too many attempts. Please wait before trying again.');
    throw new Error('The request could not be completed. Check your details, connection, and whether the verification link has expired.');
  }
  return data;
}
async function verifyIdentity() {
  const user = await api('/auth/v1/user');
  if (user.email?.toLowerCase() !== config.email.toLowerCase() || !user.email_confirmed_at) {
    accessToken = null;
    throw new Error('This session does not verify the requested Admin email. Use the invitation sent to the address shown above.');
  }
  return user;
}
async function checkWorkspace() {
  await verifyIdentity();
  const memberships = await api('/rest/v1/rpc/get_my_memberships', { method: 'POST', body: {} });
  const admin = memberships.find((item) => item.role === 'admin' && item.company_name === config.company);
  workspace.hidden = false;
  if (!admin) {
    document.querySelector('#workspace-result').textContent = 'Your account is verified. The trusted company bootstrap is still pending. Return to the chat to finish setup, then check again.';
    return;
  }
  const dashboard = await api('/rest/v1/rpc/get_dashboard', { method: 'POST', body: { p_company_id: admin.company_id } });
  document.querySelector('#workspace-result').textContent = `${admin.company_name} · Admin access verified. Employees: ${dashboard.total_employees}; active: ${dashboard.active_employees}; branches: ${dashboard.total_branches}.`;
  report('admin_dashboard_loaded');
}
async function action(work) {
  if (busy) return;
  busy = true;
  document.querySelectorAll('button').forEach((button) => { button.disabled = true; });
  try { await work(); } catch (error) { show(error instanceof TypeError ? 'Connection failed. Check your network and try again.' : error.message, true); }
  finally { busy = false; document.querySelectorAll('button').forEach((button) => { button.disabled = false; }); }
}
passwordForm.addEventListener('submit', (event) => {
  event.preventDefault();
  void action(async () => {
    const first = document.querySelector('#new-password');
    const second = document.querySelector('#confirm-password');
    if (first.value !== second.value) throw new Error('The two passwords must match.');
    if (first.value.length < 12) throw new Error('Use at least 12 characters.');
    await verifyIdentity();
    try { await api('/auth/v1/user', { method: 'PUT', body: { password: first.value } }); }
    finally { first.value = ''; second.value = ''; }
    await api('/rest/v1/rpc/complete_invited_password_setup', { method: 'POST', body: {} });
    passwordForm.hidden = true;
    show('Password saved. Verify password sign-in below; company access is granted only by the trusted bootstrap.');
    report('password_saved');
    await checkWorkspace();
  });
});
loginForm.addEventListener('submit', (event) => {
  event.preventDefault();
  void action(async () => {
    const input = document.querySelector('#login-password');
    let session;
    try { session = await api('/auth/v1/token?grant_type=password', { method: 'POST', token: null, body: { email: config.email, password: input.value } }); }
    finally { input.value = ''; }
    accessToken = session.access_token;
    await verifyIdentity();
    show('Password sign-in succeeded. Checking company access…');
    report('signed_in');
    await checkWorkspace();
  });
});
document.querySelector('#check-workspace').addEventListener('click', () => void action(checkWorkspace));
try {
  const response = await fetch('/config.json', { cache: 'no-store' });
  if (!response.ok) throw new Error('Local activation configuration is unavailable.');
  config = await response.json();
  document.querySelector('#identity').textContent = `${config.company} · ${config.email}`;
  if (callbackError) { accessToken = null; throw new Error('The verification link was rejected or expired. Request another invitation through the trusted setup process.'); }
  if (accessToken) {
    await verifyIdentity();
    report('email_verified');
    passwordForm.hidden = false;
    show('Your email is verified. Choose your own password to continue.');
  } else show('Open the Supabase verification email on this computer to begin. If you already set a password, sign in below.');
} catch (error) { show(error.message, true); }

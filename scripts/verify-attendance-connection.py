import json, pathlib, urllib.request, urllib.error, zipfile, sys
root=pathlib.Path(__file__).resolve().parents[1]
config=json.loads((root/'apps/mobile/config/local.json').read_text(encoding='utf-8-sig'))
base=config['SUPABASE_URL'].rstrip('/')
key=config['SUPABASE_PUBLISHABLE_KEY']
assert base=='https://ejcfjqxjogcnuwygrmds.supabase.co','Unexpected Supabase target'
assert key.startswith('sb_publishable_'),'Expected an unprivileged publishable key'
def request(path, body=None):
    req=urllib.request.Request(base+path, data=None if body is None else json.dumps(body).encode(),
      headers={'apikey':key,'Content-Type':'application/json'})
    try:
        with urllib.request.urlopen(req,timeout=30) as response: return response.status,json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code,json.loads(error.read())
health,_=request('/auth/v1/health')
assert health==200,'Auth endpoint unavailable'
status,data=request('/rest/v1/rpc/list_attendance_day',{'p_company_id':'00000000-0000-4000-8000-000000000000'})
assert status in (401,403) and data.get('code')=='42501','Attendance RPC must exist and deny anonymous access'
status,data=request('/rest/v1/attendance_records?select=id')
assert status in (401,403) and data.get('code')=='42501','Anonymous table read must be denied'
print('PASS configured hosted Auth health (200), deployed RPC access denial and table access denial.')
apk=root/'apps/mobile/build/app/outputs/flutter-apk/app-debug.apk'
if '--apk' in sys.argv:
    with zipfile.ZipFile(apk) as archive:
        kernel=archive.read('assets/flutter_assets/kernel_blob.bin')
    assert base.encode() in kernel,'Configured URL missing from APK kernel'
    assert key.encode() in kernel,'Configured public key missing from APK kernel'
    assert b'com.example.workforce://auth/callback' in kernel,'Auth callback missing from APK'
    print('PASS APK contains the exact existing Supabase URL/public configuration and Auth callback; key not printed.')

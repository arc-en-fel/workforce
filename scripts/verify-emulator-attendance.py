"""Real Auth/PostgREST checks for explicitly configured test-only accounts.
No business rows are written. Rejected writes target a nonexistent UUID.
Credentials/tokens remain in memory and are never logged or stored in artifacts.
"""
import json, pathlib, sys, urllib.request, urllib.error, uuid
ROOT = pathlib.Path(__file__).resolve().parents[1]
ZERO = '00000000-0000-0000-0000-000000000000'

def main():
    configuration = json.loads((ROOT/'apps/mobile/config/local.json').read_text(encoding='utf-8-sig'))
    scope = json.loads((ROOT/'apps/mobile/config/emulator-test.local.json').read_text(encoding='utf-8-sig'))
    assert scope.get('isolated_test_workspace') is True, 'Explicit test workspace flag required'
    company = str(uuid.UUID(scope['company_id']))
    base, key = configuration['SUPABASE_URL'].rstrip('/'), configuration['SUPABASE_PUBLISHABLE_KEY']
    assert base.startswith('https://') and key.startswith('sb_publishable_'), 'HTTPS and public client configuration required'
    results, tokens, memberships = [], {}, {}
    def request(path, body=None, token=None, method=None):
        headers = {'apikey':key, 'Content-Type':'application/json'}
        if token: headers['Authorization'] = 'Bearer '+token
        req = urllib.request.Request(base+path, data=None if body is None else json.dumps(body).encode(), headers=headers, method=method)
        try:
            with urllib.request.urlopen(req,timeout=25) as response:
                raw=response.read(); return response.status, json.loads(raw) if raw else None
        except urllib.error.HTTPError as error:
            raw=error.read()
            try: data=json.loads(raw)
            except ValueError: data={}
            return error.code,data
    def rpc(name, parameters, token=None): return request('/rest/v1/rpc/'+name, parameters, token)
    def check(condition,label):
        assert condition,label
        results.append(label);print('PASS '+label)
    try:
        status, data = rpc('get_my_attendance',{'p_company_id':company})
        check(status in (401,403) and data.get('code')=='42501','anonymous attendance denied')
        for role in ['admin','manager','employee']:
            account=scope['accounts'][role]
            status,data=request('/auth/v1/token?grant_type=password',{'email':account['email'],'password':account['password']})
            check(status==200 and bool(data.get('access_token')),role+' Auth sign-in')
            token=data['access_token'];tokens[role]=token
            status,data=rpc('get_my_memberships',{},token)
            check(status==200 and len(data)==1 and data[0]['company_id']==company and data[0]['role']==role and data[0]['status']=='active',role+' active role and exclusive tenant membership')
            memberships[role]=data[0]
            status,data=rpc('get_attendance_settings',{'p_company_id':ZERO},token)
            check(status in (401,403) and data.get('code')=='42501',role+' foreign-company RPC denied')
            status,data=request('/rest/v1/attendance_records?id=eq.'+ZERO, {'status':'present'},token,method='PATCH')
            check(status in (401,403) and data.get('code')=='42501',role+' direct attendance write denied')
        employee=memberships['employee']['employee_id']
        status,own=rpc('get_my_attendance',{'p_company_id':company},tokens['employee'])
        check(status==200 and own['eligible'] and own['employee']['id']==employee,'Employee own attendance and eligibility')
        policy=own['settings']['policy'];workplace=next(w for w in own['settings']['workplaces'] if w['branch_id']==own['employee']['branch_id'])
        check(policy['gps_enabled'] and workplace['is_active'] and all(abs(float(workplace[k])-float(scope['test_location'][k]))<1e-7 for k in ['latitude','longitude']),'test workplace matches configured coordinates and GPS policy')
        today=own['settings']['company_today']
        for role in ['manager','employee']:
            status,data=rpc('mark_attendance',{'p_company_id':company,'p_employee_id':ZERO,'p_date':today,'p_status':'present','p_reason':'Authorized permission rejection test','p_expected_version':0,'p_idempotency_key':str(uuid.uuid4())},tokens[role])
            check(status in (401,403) and data.get('code')=='42501',role+' Admin-only manual status command denied')
        status,admin_day=rpc('list_attendance_day',{'p_company_id':company,'p_date':today},tokens['admin'])
        check(status==200,'Admin attendance list')
        other=next((e['id'] for e in admin_day['items'] if e['id']!=employee),None)
        if other:
            for role in ['manager','employee']:
                status,data=rpc('get_attendance_detail',{'p_company_id':company,'p_employee_id':other,'p_date':today},tokens[role])
                check(status in (401,403) and data.get('code')=='42501',role+' out-of-scope employee detail denied')
        status,data=rpc('get_attendance_detail',{'p_company_id':company,'p_employee_id':employee,'p_date':today},tokens['manager'])
        check(status==200,'Manager assigned employee history')
        status,data=request('/rest/v1/attendance_records?select=company_id,employee_id',token=tokens['employee'])
        check(status==200 and all(r['company_id']==company and r['employee_id']==employee for r in data),'Employee direct REST reads remain own-record scoped')
        for role,token in tokens.items():
            status,data=rpc('list_attendance_requests',{'p_company_id':company,'p_status':'pending'},token)
            check(status==200,role+' scoped approval queue')
        status,approved=rpc('list_attendance_requests',{'p_company_id':company,'p_status':'approved'},tokens['employee'])
        if status==200 and approved:
            status,data=rpc('decide_attendance_request',{'p_request_id':approved[0]['id'],'p_approve':True,'p_reason':'Self approval rejection check','p_idempotency_key':str(uuid.uuid4())},tokens['employee'])
            check(status in (401,403) and data.get('code')=='42501','Employee cannot decide own attendance request')
        out=ROOT/'.tools/emulator-20261118/real-auth-checks.json'
        out.parent.mkdir(parents=True,exist_ok=True)
        out.write_text(json.dumps({'passed':len(results),'checks':results},indent=2),encoding='utf-8')
        print(str(len(results))+' real Auth/PostgREST checks passed; no business rows changed.')
    finally:
        for token in tokens.values():
            try: request('/auth/v1/logout?scope=local',{},token)
            except Exception: pass
        tokens.clear()

if __name__ == '__main__':
    try: main()
    except AssertionError as error:
        print('FAIL '+str(error));sys.exit(1)
    except Exception as error:
        print('Integration check could not complete ('+type(error).__name__+'); credentials remain private.');sys.exit(1)

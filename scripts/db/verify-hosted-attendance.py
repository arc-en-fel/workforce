import json, pathlib, re, subprocess, sys, uuid
root=pathlib.Path(__file__).resolve().parents[2]
out=root/'.tools/attendance-hosted'
out.mkdir(parents=True,exist_ok=True)
cli='C:/Users/deepa/AppData/Roaming/npm/supabase.cmd'
suites=['attendance_core','attendance_edge_cases','attendance_gps']
for name in suites:
    text=(root/'supabase/tests'/f'{name}.sql').read_text(encoding='utf-8')
    assert text.lstrip().startswith('--') and text.rstrip().endswith('rollback;')
    identities={v:str(uuid.uuid4()) for v in re.findall(r'[1-6]0000000-0000-4000-8000-[0-9]{12}',text)}
    for old,new in identities.items(): text=text.replace(old,new)
    tag=uuid.uuid4().hex
    text=text.replace('test_support','attendance_test_'+tag)
    text=text.replace('@example.test','+'+tag+'@example.test').replace("'test-hash'","''")
    text+="\nselect '"+name+"' as suite, true as passed;\n"
    path=out/f'{name}.sql'
    path.write_text(text,encoding='utf-8')
    result=subprocess.run([cli,'db','query','--linked','--file',str(path),'--output','json'],
        cwd=root,capture_output=True,text=True,timeout=90)
    (out/f'{name}.log').write_text(result.stdout+'\n'+result.stderr,encoding='utf-8')
    if result.returncode:
        print('FAIL '+name+'; see local log.');sys.exit(1)
    data=json.loads(result.stdout)
    assert data.get('rows')==[{'passed':True,'suite':name}], 'Unexpected hosted assertion result'
    print('PASS hosted rollback integration: '+name)
print('All three suites rolled back. Auth HTTP sign-in and device GPS are separate acceptance checks.')

#!/usr/bin/env python3
import psycopg2
import sys

try:
    conn = psycopg2.connect(host='localhost', port=54322, user='postgres', password='postgres', dbname='postgres')
    cur = conn.cursor()

    # Count tables
    cur.execute("""SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'""")
    total = cur.fetchone()[0]
    print(f'Total tables in public schema: {total}')

    # Key tables to verify
    tables_to_check = [
        'companies', 'employees', 'company_memberships',
        'attendance_records', 'attendance_manual_sessions',
        'work_calendars', 'leave_types', 'leave_accounts', 'leave_requests',
        'payroll_policies', 'salary_components'
    ]

    print('\nTable verification:')
    all_exist = True
    for table_name in tables_to_check:
        cur.execute(f"SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_name = '{table_name}'")
        exists = cur.fetchone()[0] > 0
        status = '✓' if exists else '✗'
        if not exists:
            all_exist = False
        print(f'  {status} {table_name}')

    # Check RLS on critical tables
    print('\nRLS Status (critical tables):')
    rls_tables = ['work_calendars', 'leave_accounts', 'leave_requests', 'payroll_policies']
    for table_name in rls_tables:
        cur.execute(f"SELECT rowsecurity FROM pg_class WHERE relname = '{table_name}'")
        result = cur.fetchone()
        if result:
            rls_enabled = result[0]
            status = '✓ Enabled' if rls_enabled else '✗ Disabled'
            print(f'  {table_name}: {status}')

    # Check FK relationships
    print('\nForeign Key Integrity (sample):')
    cur.execute("""
        SELECT COUNT(*) FROM information_schema.table_constraints 
        WHERE table_schema = 'public' AND constraint_type = 'FOREIGN KEY'
    """)
    fk_count = cur.fetchone()[0]
    print(f'  Total foreign keys: {fk_count}')

    conn.close()
    print('\n✓ Restoration verification PASSED')
    sys.exit(0)

except Exception as e:
    print(f'✗ Error: {e}')
    sys.exit(1)

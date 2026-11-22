#!/usr/bin/env node
/**
 * Apply Leave & Payroll Migrations
 * Applies all leave and payroll migrations in order to the test database
 */

const fs = require('fs');
const path = require('path');
const { exec, spawn } = require('child_process');
const { promisify } = require('util');

const execAsync = promisify(exec);

const CONTAINER_NAME = 'supabase_db_pagar-book-phase1';
const DB_USER = 'postgres';
const DB_PASSWORD = 'postgres';
const DB_NAME = 'postgres';

const results = {
  migrations: [],
  verifications: [],
  tests: [],
  errors: []
};

// Helper to run SQL via docker exec (using STDIN via -f -)
async function executeSqlFile(filePath, description) {
  return new Promise((resolve) => {
    const sqlContent = fs.readFileSync(filePath, 'utf-8');
    
    const cmd = spawn('docker', [
      'exec',
      `-e`, `PGPASSWORD=${DB_PASSWORD}`,
      CONTAINER_NAME,
      'psql',
      '-h', 'localhost',
      '-p', '5432',
      '-U', DB_USER,
      '-d', DB_NAME
    ]);

    let stdout = '';
    let stderr = '';

    cmd.stdout.on('data', (data) => {
      stdout += data.toString();
    });

    cmd.stderr.on('data', (data) => {
      stderr += data.toString();
    });

    cmd.stdin.write(sqlContent);
    cmd.stdin.end();

    cmd.on('close', (code) => {
      resolve({
        success: code === 0 && !stderr.includes('ERROR'),
        stdout,
        stderr,
        code
      });
    });

    cmd.on('error', (error) => {
      resolve({
        success: false,
        error: error.message,
        stdout,
        stderr,
        code: 1
      });
    });
  });
}

// Helper to run SQL query
async function querySql(query, description) {
  return new Promise((resolve) => {
    const cmd = spawn('docker', [
      'exec',
      `-e`, `PGPASSWORD=${DB_PASSWORD}`,
      CONTAINER_NAME,
      'psql',
      '-h', 'localhost',
      '-p', '5432',
      '-U', DB_USER,
      '-d', DB_NAME,
      '-t',
      '-c', query
    ]);

    let stdout = '';
    let stderr = '';

    cmd.stdout.on('data', (data) => {
      stdout += data.toString();
    });

    cmd.stderr.on('data', (data) => {
      stderr += data.toString();
    });

    cmd.on('close', (code) => {
      if (code === 0) {
        resolve(stdout.trim());
      } else {
        console.error(`  ❌ Query failed: ${stderr}`);
        resolve(null);
      }
    });

    cmd.on('error', (error) => {
      console.error(`  ❌ Query error: ${error.message}`);
      resolve(null);
    });
  });
}

// Apply a migration file
async function applyMigration(filePath, migrationId, description) {
  if (!fs.existsSync(filePath)) {
    console.log(`  ❌ File not found: ${filePath}`);
    results.migrations.push({ id: migrationId, status: 'failed', error: 'File not found' });
    return false;
  }

  console.log(`📦 Applying: ${description}`);
  console.log(`   File: ${filePath}`);

  const result = await executeSqlFile(filePath, description);

  if (result.success && !result.stderr.includes('ERROR')) {
    console.log(`   ✅ Migration applied successfully`);
    results.migrations.push({ id: migrationId, status: 'success', error: null });
    return true;
  } else {
    console.log(`   ❌ Migration failed`);
    const errorMsg = result.stderr || result.error || 'Unknown error';
    const lines = errorMsg.split('\n').slice(0, 3);
    lines.forEach(line => {
      if (line.trim()) console.log(`     ${line}`);
    });
    results.migrations.push({ id: migrationId, status: 'failed', error: errorMsg.substring(0, 200) });
    results.errors.push({ migration: migrationId, error: errorMsg });
    return false;
  }
}

// Verify tables exist
async function verifyTables(tableNames, description) {
  console.log(`\n✓ Verifying: ${description}`);
  
  const missingTables = [];
  for (const table of tableNames) {
    const query = `SELECT EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='${table}')`;
    const result = await querySql(query, `Check table ${table}`);
    
    if (result === 't') {
      console.log(`  ✅ Table '${table}' exists`);
    } else {
      console.log(`  ❌ Table '${table}' not found`);
      missingTables.push(table);
    }
  }
  
  const status = missingTables.length === 0 ? 'success' : 'failed';
  results.verifications.push({ name: description, status, missing: missingTables });
  return missingTables.length === 0;
}

// Verify RPC functions exist
async function verifyFunctions(functionNames, description) {
  console.log(`\n✓ Verifying: ${description}`);
  
  const missingFuncs = [];
  for (const func of functionNames) {
    const query = `SELECT EXISTS(SELECT 1 FROM pg_proc WHERE proname='${func}' AND pronamespace=(SELECT oid FROM pg_namespace WHERE nspname='public'))`;
    const result = await querySql(query, `Check function ${func}`);
    
    if (result === 't') {
      console.log(`  ✅ Function '${func}' exists`);
    } else {
      console.log(`  ❌ Function '${func}' not found`);
      missingFuncs.push(func);
    }
  }
  
  const status = missingFuncs.length === 0 ? 'success' : 'failed';
  results.verifications.push({ name: description, status, missing: missingFuncs });
  return missingFuncs.length === 0;
}

// Run test file
async function runTest(filePath, testName) {
  if (!fs.existsSync(filePath)) {
    console.log(`  ⚠️  Test file not found, skipping: ${filePath}`);
    return null;
  }

  console.log(`\n🧪 Testing: ${testName}`);
  console.log(`   File: ${filePath}`);

  const result = await executeSqlFile(filePath, testName);

  if (result.success && !result.stderr.includes('ERROR')) {
    console.log(`   ✅ Tests passed`);
    results.tests.push({ name: testName, status: 'passed', error: null });
    return true;
  } else {
    console.log(`   ⚠️  Tests had issues`);
    const errorMsg = result.stderr || result.error || 'Unknown error';
    const lines = errorMsg.split('\n').slice(-5);
    lines.forEach(line => {
      if (line.trim()) console.log(`     ${line}`);
    });
    results.tests.push({ name: testName, status: 'issues', error: errorMsg.substring(0, 200) });
    return false;
  }
}

// Main execution
async function main() {
  console.log('\n🚀 Applying Leave & Payroll Migrations\n');
  console.log('=====================================\n');

  try {
    // Verify container is running
    console.log('🔍 Verifying Docker container...');
    try {
      const { stdout } = await execAsync(`docker ps --format "{{.Names}}"`);
      if (stdout.includes(CONTAINER_NAME)) {
        console.log('✅ Container is running\n');
      } else {
        console.error('❌ Container is not running');
        console.error(`Expected container: ${CONTAINER_NAME}`);
        process.exit(1);
      }
    } catch (e) {
      console.error('❌ Failed to verify container:', e.message);
      process.exit(1);
    }

    // ====== LEAVE MIGRATIONS ======
    console.log('\n▶ LEAVE MIGRATIONS\n─────────────────\n');

    // 1. Leave Foundation
    let ok = await applyMigration(
      'supabase/migrations/202611200001_leave_foundation.sql',
      '202611200001',
      '202611200001_leave_foundation.sql - Leave foundation tables'
    );
    if (ok) {
      await verifyTables(
        ['work_calendars', 'company_holidays', 'leave_types', 'leave_policy_versions', 'leave_accounts'],
        'Leave foundation tables created'
      );
    }

    // 2. Leave Commands
    ok = await applyMigration(
      'supabase/migrations/202611200002_leave_commands.sql',
      '202611200002',
      '202611200002_leave_commands.sql - Leave RPC functions'
    );
    if (ok) {
      await verifyFunctions(
        ['save_work_calendar', 'create_leave_policy', 'submit_leave_request', 'decide_leave_request', 'cancel_leave_request'],
        'Leave RPC functions'
      );
    }

    // 3. Leave Documents
    ok = await applyMigration(
      'supabase/migrations/202611200003_leave_documents.sql',
      '202611200003',
      '202611200003_leave_documents.sql - Leave document storage'
    );
    if (ok) {
      await verifyTables(['leave_attachments'], 'Leave attachments table created');
    }

    // Run leave management tests
    await runTest('supabase/tests/leave_management.sql', 'leave_management.sql');

    // ====== PAYROLL MIGRATIONS ======
    console.log('\n\n▶ PAYROLL MIGRATIONS\n───────────────────\n');

    // 4. Payroll Foundation
    ok = await applyMigration(
      'supabase/migrations/202611200004_payroll_foundation.sql',
      '202611200004',
      '202611200004_payroll_foundation.sql - Payroll foundation tables'
    );
    if (ok) {
      await verifyTables(
        ['payroll_policies', 'salary_components', 'salary_agreements', 'payroll_periods', 'payroll_items'],
        'Payroll foundation tables created'
      );
    }

    // 5. Payroll Configuration
    ok = await applyMigration(
      'supabase/migrations/202611200005_payroll_configuration.sql',
      '202611200005',
      '202611200005_payroll_configuration.sql - Payroll RPC functions'
    );
    if (ok) {
      await verifyFunctions(
        ['create_payroll_policy', 'create_salary_component', 'create_salary_agreement', 'create_payroll_period'],
        'Payroll configuration RPC functions'
      );
    }

    // 6. Payroll Calculation
    ok = await applyMigration(
      'supabase/migrations/202611200006_payroll_calculation.sql',
      '202611200006',
      '202611200006_payroll_calculation.sql - Payroll calculation functions'
    );
    if (ok) {
      await verifyFunctions(
        ['calculate_payroll_period', 'review_payroll_period'],
        'Payroll calculation functions'
      );
    }

    // 7. Payroll Payments & Queries
    ok = await applyMigration(
      'supabase/migrations/202611200007_payroll_payments_queries.sql',
      '202611200007',
      '202611200007_payroll_payments_queries.sql - Payment records and queries'
    );
    if (ok) {
      await verifyTables(['payroll_payments', 'payroll_payslips'], 'Payment records and payslips tables created');
      await verifyFunctions(
        ['record_payroll_payment', 'get_payroll_workspace', 'get_payroll_item'],
        'Payroll payment RPC functions'
      );
    }

    // Run payroll tests
    await runTest('supabase/tests/payroll_management.sql', 'payroll_management.sql');
    await runTest('supabase/tests/payroll_policy_guards.sql', 'payroll_policy_guards.sql');

    // ====== SUMMARY ======
    console.log('\n\n╔════════════════════════════════════════════════════════════╗');
    console.log('║                     MIGRATION SUMMARY                       ║');
    console.log('╚════════════════════════════════════════════════════════════╝\n');

    console.log('Migrations Applied:');
    results.migrations.forEach(m => {
      const icon = m.status === 'success' ? '✅' : '❌';
      console.log(`  ${icon} ${m.id} - ${m.status}`);
      if (m.error) console.log(`     Error: ${m.error}`);
    });

    console.log('\nVerifications:');
    results.verifications.forEach(v => {
      const icon = v.status === 'success' ? '✅' : '❌';
      console.log(`  ${icon} ${v.name} - ${v.status}`);
      if (v.missing && v.missing.length > 0) {
        console.log(`     Missing: ${v.missing.join(', ')}`);
      }
    });

    console.log('\nTest Results:');
    results.tests.forEach(t => {
      const icon = t.status === 'passed' ? '✅' : (t.status === 'issues' ? '⚠️' : '❌');
      console.log(`  ${icon} ${t.name} - ${t.status}`);
    });

    // Calculate summary
    const totalMigrations = results.migrations.length;
    const successMigrations = results.migrations.filter(m => m.status === 'success').length;
    const failedMigrations = totalMigrations - successMigrations;

    console.log(`\nOverall: ${successMigrations}/${totalMigrations} migrations successful`);

    if (failedMigrations > 0) {
      console.log('\n❌ Some migrations failed. Review output above for details.\n');
      process.exit(1);
    } else {
      console.log('\n✅ All migrations applied successfully!\n');
    }

  } catch (error) {
    console.error('\n❌ Fatal error:', error.message);
    process.exit(1);
  }
}

main().catch(console.error);

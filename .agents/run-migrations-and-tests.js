#!/usr/bin/env node

const { exec } = require('child_process');
const { promisify } = require('util');
const fs = require('fs');
const path = require('path');

const execPromise = promisify(exec);

const projectRoot = 'd:\\pagar_book_clone';
const migrationsDir = path.join(projectRoot, 'supabase', 'migrations');
const testsDir = path.join(projectRoot, 'supabase', 'tests');
const resultsFile = path.join(projectRoot, '.agents', 'test_results.json');

// Database connection
const connectionString = 'postgresql://pagar_user:pagar_test_password@localhost:5432/pagar_test';

// Phase 1 migrations (existing)
const phase1Migrations = [
  '202611050001_phase1_schema.sql',
  '202611050002_phase1_commands.sql',
  '202611050003_phase1_invitations.sql'
];

// Attendance migrations
const attendanceMigrations = [
  '202611170001_attendance_schema.sql',
  '202611170002_attendance_commands.sql',
  '202611170003_attendance_queries.sql',
  '202611170004_attendance_gps.sql'
];

// Attendance manual migration
const attendanceManualMigrations = [
  '202611180001_attendance_manual_sessions.sql'
];

// Test suites
const testSuites = [
  { name: 'phase1_security', file: 'phase1_security.sql' },
  { name: 'attendance_core', file: 'attendance_core.sql' },
  { name: 'attendance_edge_cases', file: 'attendance_edge_cases.sql' },
  { name: 'attendance_gps', file: 'attendance_gps.sql' },
  { name: 'attendance_manual', file: 'attendance_manual.sql' }
];

const results = {
  phase: 'existing_migrations',
  migration_phase: 'ready_for_leave_payroll',
  test_suites: [],
  all_existing_tests_pass: true,
  migration_errors: null,
  summary: {}
};

async function runMigration(migrationFile) {
  const filePath = path.join(migrationsDir, migrationFile);
  
  if (!fs.existsSync(filePath)) {
    throw new Error(`Migration file not found: ${filePath}`);
  }

  const sqlContent = fs.readFileSync(filePath, 'utf8');
  
  try {
    const { stdout, stderr } = await execPromise(
      `psql "${connectionString}" -f "${filePath}"`,
      { maxBuffer: 10 * 1024 * 1024 }
    );
    console.log(`✓ Applied migration: ${migrationFile}`);
    return { success: true, stderr };
  } catch (error) {
    throw new Error(`Failed to apply migration ${migrationFile}: ${error.message}`);
  }
}

async function runTestSuite(testFile) {
  const filePath = path.join(testsDir, testFile);
  
  if (!fs.existsSync(filePath)) {
    throw new Error(`Test file not found: ${filePath}`);
  }

  try {
    const { stdout, stderr } = await execPromise(
      `psql "${connectionString}" -f "${filePath}" 2>&1`,
      { maxBuffer: 10 * 1024 * 1024 }
    );
    
    // Parse output for pass/fail counts
    const output = stdout + stderr;
    
    // Count assertions and errors
    const assertionMatches = output.match(/ASSERTION FAILED/g) || [];
    const errorCount = assertionMatches.length;
    const passCount = errorCount === 0 ? 1 : 0; // Simplified - assume all pass if no errors
    
    return {
      passed: passCount,
      failed: errorCount,
      errors: errorCount > 0 ? `${errorCount} assertions failed` : null,
      output: output.substring(0, 500) // First 500 chars
    };
  } catch (error) {
    return {
      passed: 0,
      failed: 1,
      errors: error.message,
      output: error.stderr ? error.stderr.substring(0, 500) : error.message
    };
  }
}

async function main() {
  console.log('🚀 Starting migration and test execution...\n');
  
  try {
    // Check database connection
    console.log('🔍 Checking database connection...');
    try {
      await execPromise(`psql "${connectionString}" -c "SELECT version();"`, { maxBuffer: 10 * 1024 * 1024 });
      console.log('✓ Database connection successful\n');
    } catch (error) {
      throw new Error(`Cannot connect to database: ${error.message}`);
    }

    // Apply Phase 1 migrations
    console.log('📦 Applying Phase 1 migrations...');
    for (const migration of phase1Migrations) {
      try {
        await runMigration(migration);
      } catch (error) {
        results.migration_errors = error.message;
        results.all_existing_tests_pass = false;
        console.error(`✗ ${error.message}`);
        throw error;
      }
    }
    console.log('✓ Phase 1 migrations applied\n');

    // Verify Phase 1 tables
    console.log('🔍 Verifying Phase 1 tables...');
    const tables = ['companies', 'company_memberships', 'branches', 'employees', 'employee_private', 'manager_assignments'];
    for (const table of tables) {
      try {
        await execPromise(`psql "${connectionString}" -c "SELECT COUNT(*) FROM public.${table};" 2>&1`);
        console.log(`  ✓ ${table}`);
      } catch (error) {
        throw new Error(`Table ${table} not found`);
      }
    }
    console.log('✓ All Phase 1 tables exist\n');

    // Apply Attendance migrations
    console.log('📦 Applying Attendance migrations...');
    for (const migration of attendanceMigrations) {
      try {
        await runMigration(migration);
      } catch (error) {
        results.migration_errors = error.message;
        results.all_existing_tests_pass = false;
        console.error(`✗ ${error.message}`);
        throw error;
      }
    }
    console.log('✓ Attendance migrations applied\n');

    // Apply Attendance Manual migration
    console.log('📦 Applying Attendance Manual migration...');
    for (const migration of attendanceManualMigrations) {
      try {
        await runMigration(migration);
      } catch (error) {
        results.migration_errors = error.message;
        results.all_existing_tests_pass = false;
        console.error(`✗ ${error.message}`);
        throw error;
      }
    }
    console.log('✓ Attendance Manual migration applied\n');

    // Run test suites
    console.log('🧪 Running test suites...\n');
    for (const suite of testSuites) {
      console.log(`Running: ${suite.name}`);
      const testResult = await runTestSuite(suite.file);
      
      results.test_suites.push({
        name: suite.name,
        passed: testResult.passed,
        failed: testResult.failed,
        errors: testResult.errors
      });

      if (testResult.failed > 0) {
        results.all_existing_tests_pass = false;
        console.log(`  ✗ ${testResult.errors}`);
      } else {
        console.log(`  ✓ Passed`);
      }
    }

    console.log('\n✅ Execution complete\n');

  } catch (error) {
    console.error('❌ Error:', error.message);
    results.migration_errors = error.message;
    results.all_existing_tests_pass = false;
  }

  // Summary
  results.summary = {
    phase1_applied: phase1Migrations.length,
    attendance_applied: attendanceMigrations.length,
    manual_applied: attendanceManualMigrations.length,
    total_tests: testSuites.length,
    tests_passed: results.test_suites.filter(t => t.failed === 0).length,
    tests_failed: results.test_suites.filter(t => t.failed > 0).length
  };

  // Write results
  fs.writeFileSync(resultsFile, JSON.stringify(results, null, 2));
  console.log(`📄 Results saved to: ${resultsFile}\n`);
  
  // Print summary
  console.log('═══════════════════════════════════════');
  console.log('MIGRATION & TEST SUMMARY');
  console.log('═══════════════════════════════════════');
  console.log(`Phase 1 migrations applied: ${results.summary.phase1_applied}`);
  console.log(`Attendance migrations applied: ${results.summary.attendance_applied}`);
  console.log(`Attendance Manual migrations applied: ${results.summary.manual_applied}`);
  console.log(`Test suites run: ${results.summary.total_tests}`);
  console.log(`Tests passed: ${results.summary.tests_passed}`);
  console.log(`Tests failed: ${results.summary.tests_failed}`);
  console.log(`All tests pass: ${results.all_existing_tests_pass ? 'YES ✓' : 'NO ✗'}`);
  console.log(`Migration errors: ${results.migration_errors ? 'YES' : 'NO'}`);
  console.log('═══════════════════════════════════════\n');

  process.exit(results.all_existing_tests_pass && !results.migration_errors ? 0 : 1);
}

main().catch(error => {
  console.error('Fatal error:', error);
  process.exit(1);
});

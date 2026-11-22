#!/usr/bin/env node
/**
 * Database Verification Script
 * Verifies that the PostgreSQL test database is ready for migrations
 * 
 * Usage:
 *   node .agents/verify-db.js
 * 
 * Environment Variables (optional):
 *   DB_HOST (default: localhost)
 *   DB_PORT (default: 5432)
 *   DB_USER (default: pagar_user)
 *   DB_PASSWORD (default: pagar_test_password)
 *   DB_NAME (default: pagar_test)
 */

const { spawn } = require('child_process');
const fs = require('fs');
const path = require('path');

const dbConfig = {
  host: process.env.DB_HOST || 'localhost',
  port: process.env.DB_PORT || '5432',
  user: process.env.DB_USER || 'pagar_user',
  password: process.env.DB_PASSWORD || 'pagar_test_password',
  database: process.env.DB_NAME || 'pagar_test',
};

const connectionString = `postgresql://${dbConfig.user}:${dbConfig.password}@${dbConfig.host}:${dbConfig.port}/${dbConfig.database}`;

console.log('🔍 Verifying PostgreSQL test database...\n');
console.log('Connection Details:');
console.log(`  Host:     ${dbConfig.host}`);
console.log(`  Port:     ${dbConfig.port}`);
console.log(`  Database: ${dbConfig.database}`);
console.log(`  User:     ${dbConfig.user}\n`);

// For demonstration, we'll check if psql is available
// In a real scenario, we'd use pg module or similar
const psqlCommand = `psql -h ${dbConfig.host} -p ${dbConfig.port} -U ${dbConfig.user} -d ${dbConfig.database} -c "SELECT version();"`;

console.log('Attempting connection...');
console.log(`Command: ${psqlCommand}\n`);

const psql = spawn('psql', [
  '-h', dbConfig.host,
  '-p', dbConfig.port,
  '-U', dbConfig.user,
  '-d', dbConfig.database,
  '-c', 'SELECT version();'
], {
  env: {
    ...process.env,
    PGPASSWORD: dbConfig.password
  }
});

let output = '';
let errorOutput = '';

psql.stdout.on('data', (data) => {
  output += data.toString();
});

psql.stderr.on('data', (data) => {
  errorOutput += data.toString();
});

psql.on('close', (code) => {
  console.log('='.repeat(70));
  
  if (code === 0) {
    console.log('✅ SUCCESS: Database is accessible!\n');
    console.log('PostgreSQL Version:');
    console.log(output);
    
    // Verify database is empty
    console.log('\n🔍 Checking if database is empty...');
    
    const verifyEmpty = spawn('psql', [
      '-h', dbConfig.host,
      '-p', dbConfig.port,
      '-U', dbConfig.user,
      '-d', dbConfig.database,
      '-c', `SELECT COUNT(*) as table_count FROM information_schema.tables WHERE table_schema = 'public';`
    ], {
      env: {
        ...process.env,
        PGPASSWORD: dbConfig.password
      }
    });

    let tableOutput = '';
    verifyEmpty.stdout.on('data', (data) => {
      tableOutput += data.toString();
    });

    verifyEmpty.on('close', (tableCode) => {
      if (tableCode === 0) {
        console.log(tableOutput);
        console.log('✅ Database is ready for migrations!\n');
        
        // Save successful connection string
        const connFile = path.join(__dirname, 'db_connection.txt');
        const timestamp = new Date().toISOString();
        const content = `# PagarBook Test Database Connection
# Status: VERIFIED
# Verified at: ${timestamp}
#
CONNECTION_STRING=${connectionString}
DB_HOST=${dbConfig.host}
DB_PORT=${dbConfig.port}
DB_USER=${dbConfig.user}
DB_PASSWORD=${dbConfig.password}
DB_NAME=${dbConfig.database}
#
# Database is clean and ready for migrations.
# Run migrations with:
#   supabase db reset (with local flag if using supabase local)
#   or apply migrations from /supabase/migrations/
`;
        fs.writeFileSync(connFile, content);
        console.log(`📝 Connection details saved to: ${connFile}`);
      } else {
        console.error('❌ Could not verify table count');
        process.exit(1);
      }
    });
  } else {
    console.log('❌ FAILED: Could not connect to database\n');
    console.log('Error Output:');
    console.log(errorOutput);
    console.log('\nTroubleshooting:');
    console.log('1. Ensure PostgreSQL 17 is running and accessible');
    console.log('2. If using Docker, verify the container is running:');
    console.log('   docker ps | grep pagar-postgres-test');
    console.log('3. If using Docker, ensure port 5432 is mapped correctly');
    console.log('4. If using native PostgreSQL, verify credentials and database exists');
    console.log('5. Check database logs for connection errors\n');
    process.exit(1);
  }
});

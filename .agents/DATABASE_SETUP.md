# PagarBook Test Database Setup Guide

This directory contains tools for setting up and managing an isolated PostgreSQL 17 test database for the PagarBook project.

## Quick Start (Automated)

### Windows/PowerShell
```powershell
.\setup-docker-db.ps1
```

This script will:
- Verify Docker is installed and running
- Pull PostgreSQL 17 image
- Create a new isolated test container named `pagar-postgres-test`
- Verify the database is ready
- Save connection details to `db_connection.txt`

## Manual Setup Options

### Option 1: Docker (Recommended)

**Prerequisites:**
- Docker Desktop installed and running

**Commands:**
```bash
# Create container
docker run --name pagar-postgres-test \
  -e POSTGRES_USER=pagar_user \
  -e POSTGRES_PASSWORD=pagar_test_password \
  -e POSTGRES_DB=pagar_test \
  -p 5432:5432 \
  -d postgres:17

# Wait ~10 seconds for startup

# Verify connection
docker exec -it pagar-postgres-test psql -U pagar_user -d pagar_test -c "SELECT version();"
```

### Option 2: PostgreSQL Native Installation

#### Windows
1. Download PostgreSQL 17 from [postgresql.org](https://www.postgresql.org/download/windows/)
2. Run installer
   - Choose installation path
   - Port: 5432
   - Superuser password: (remember this)
   - Stack Builder: optional
3. After installation, create test database:
   ```cmd
   createdb -U postgres -w pagar_test
   ```

#### macOS
```bash
# Install using Homebrew
brew install postgresql@17

# Start service
brew services start postgresql@17

# Create test database
createdb pagar_test
```

#### Linux (Ubuntu/Debian)
```bash
# Install PostgreSQL 17
sudo apt update
sudo apt install postgresql-17

# Start service
sudo systemctl start postgresql

# Create test database (as postgres user)
sudo -u postgres createdb pagar_test
```

## Connection String

Once set up, your connection string will be:

```
postgresql://pagar_user:pagar_test_password@localhost:5432/pagar_test
```

## Verification

### Automated Verification
```bash
node verify-db.js
```

This script will:
- Test database connectivity
- Verify PostgreSQL version
- Check if database is empty
- Save confirmed connection details

### Manual Verification

```bash
# Test connection
psql -h localhost -p 5432 -U pagar_user -d pagar_test -c "SELECT version();"

# Count tables in database (should be 0)
psql -h localhost -p 5432 -U pagar_user -d pagar_test -c \
  "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='public';"

# List all databases
psql -h localhost -p 5432 -U pagar_user -d pagar_test -c "\l"
```

## Usage

### Applying Migrations

Once verified, apply PagarBook migrations:

```bash
# Using Supabase CLI (local)
export DATABASE_URL="postgresql://pagar_user:pagar_test_password@localhost:5432/pagar_test"
supabase db reset

# Or manually apply migrations
psql -h localhost -p 5432 -U pagar_user -d pagar_test \
  -f ../supabase/migrations/202611050001_phase1_schema.sql
```

### Interactive Connection

```bash
# Docker container
docker exec -it pagar-postgres-test psql -U pagar_user -d pagar_test

# Native installation
psql -h localhost -p 5432 -U pagar_user -d pagar_test
```

### Common Tasks

```bash
# Backup database
pg_dump -h localhost -p 5432 -U pagar_user -d pagar_test > pagar_test_backup.sql

# Restore database
psql -h localhost -p 5432 -U pagar_user -d pagar_test < pagar_test_backup.sql

# Reset database to clean state
dropdb -h localhost -p 5432 -U pagar_user -d pagar_test
createdb -h localhost -p 5432 -U pagar_user -d pagar_test

# Check database size
psql -h localhost -p 5432 -U pagar_user -d pagar_test \
  -c "SELECT pg_size_pretty(pg_database_size('pagar_test'));"
```

## Database Cleanup

### Docker
```bash
# Stop container (keeps data)
docker stop pagar-postgres-test

# Start container
docker start pagar-postgres-test

# Remove container completely (deletes data)
docker rm -f pagar-postgres-test
```

### Native Installation
```bash
# Drop database
dropdb -U postgres pagar_test

# Recreate empty database
createdb -U postgres pagar_test
```

## Testing Migrations

### Running SQL Test Suites

```bash
# After applying migrations, run tests
psql -h localhost -p 5432 -U pagar_user -d pagar_test -f test_file.sql

# Example: Test leave/payroll SQL suite
psql -h localhost -p 5432 -U pagar_user -d pagar_test \
  -f ../supabase/tests/leave_payroll_tests.sql
```

### Testing RLS Policies

```bash
# Connect as different roles and verify access control
psql -h localhost -p 5432 -U pagar_user -d pagar_test \
  -c "SET ROLE employee_role; SELECT * FROM attendance_records LIMIT 1;"
```

## Environment Variables

You can customize database parameters:

```bash
# PowerShell
$env:DB_HOST = "localhost"
$env:DB_PORT = "5432"
$env:DB_USER = "pagar_user"
$env:DB_PASSWORD = "pagar_test_password"
$env:DB_NAME = "pagar_test"

# Bash/Shell
export DB_HOST=localhost
export DB_PORT=5432
export DB_USER=pagar_user
export DB_PASSWORD=pagar_test_password
export DB_NAME=pagar_test
```

Then pass to scripts:
```bash
node verify-db.js
```

## Files in This Directory

- **db_connection.txt** - Connection string and status (auto-generated)
- **verify-db.js** - Node.js verification script
- **setup-docker-db.ps1** - Automated Docker setup for Windows
- **DATABASE_SETUP.md** - This file

## Troubleshooting

### "Docker daemon is not running"
- Ensure Docker Desktop is installed
- Start Docker Desktop application
- Wait for it to fully initialize (~1-2 minutes)

### "psql: command not found" (native installation)
- Ensure PostgreSQL is installed
- Add PostgreSQL bin directory to PATH:
  - Windows: `C:\Program Files\PostgreSQL\17\bin`
  - macOS: `/usr/local/opt/postgresql@17/bin`
  - Linux: `/usr/lib/postgresql/17/bin`

### "FATAL: password authentication failed"
- Verify credentials in connection string
- Check database user exists
- Reset password if needed

### "Does not exist" when connecting
- Verify database name is correct
- List available databases: `psql -l -U postgres`
- Create database if missing: `createdb -U postgres pagar_test`

### "Connection refused"
- Verify PostgreSQL is running
- Check port number (default: 5432)
- Ensure firewall allows connection
- For Docker: verify container is running `docker ps`

## Security Notes

⚠️ **Important:**
- This test database is for LOCAL DEVELOPMENT ONLY
- Default credentials are intentionally simple (not for production)
- Never use test database credentials in production
- Always use separate, secure credentials for hosted environments
- Do not commit `db_connection.txt` if it contains sensitive details

## Next Steps

1. ✅ Set up database using one of the options above
2. ✅ Verify connection with `node verify-db.js`
3. ✅ Review migrations in `supabase/migrations/`
4. ✅ Verify migration order and dependencies
5. ✅ Apply migrations to test database
6. ✅ Run complete leave and payroll SQL suites
7. ✅ Test RLS security policies
8. ✅ Test concurrency scenarios
9. ✅ Prepare deployment plan with rollback procedures
10. ✅ Request approval before applying to hosted Supabase

## Support

For issues or questions, refer to:
- PostgreSQL Documentation: https://www.postgresql.org/docs/17/
- Supabase Documentation: https://supabase.io/docs
- Docker Documentation: https://docs.docker.com/

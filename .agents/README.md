# PagarBook Test Database Setup Tools

This directory contains automated scripts and documentation for setting up an isolated PostgreSQL 17 test database for development and migration testing.

## 🚀 Quick Start

### Windows - PowerShell (Recommended)
```powershell
.\setup-docker-db.ps1
```

### Windows - Command Prompt
```cmd
setup-docker-db.bat
```

### macOS/Linux - Manual Docker
```bash
docker run --name pagar-postgres-test \
  -e POSTGRES_USER=pagar_user \
  -e POSTGRES_PASSWORD=pagar_test_password \
  -e POSTGRES_DB=pagar_test \
  -p 5432:5432 \
  -d postgres:17
```

## 📋 Files in This Directory

### Setup Scripts
- **setup-docker-db.ps1** - Automated Docker setup for Windows PowerShell
- **setup-docker-db.bat** - Automated Docker setup for Windows Command Prompt

### Verification & Configuration
- **verify-db.js** - Node.js script to verify database is ready for migrations
- **db_connection.txt** - Connection string and status (auto-populated after setup)

### Documentation
- **DATABASE_SETUP.md** - Comprehensive setup and usage guide
- **README.md** - This file

## ✅ Setup Options

### Option 1: Automated Docker Setup (Easiest)
```powershell
# Windows PowerShell
.\setup-docker-db.ps1

# Windows Command Prompt
setup-docker-db.bat
```

This will:
- ✓ Check Docker is installed and running
- ✓ Pull PostgreSQL 17 image
- ✓ Create isolated test container
- ✓ Verify connectivity
- ✓ Save connection details

### Option 2: Manual Docker Commands
```bash
docker run --name pagar-postgres-test \
  -e POSTGRES_USER=pagar_user \
  -e POSTGRES_PASSWORD=pagar_test_password \
  -e POSTGRES_DB=pagar_test \
  -p 5432:5432 \
  -d postgres:17

# Wait ~10 seconds
docker exec -it pagar-postgres-test psql -U pagar_user -d pagar_test -c "SELECT version();"
```

### Option 3: Native PostgreSQL Installation
See `DATABASE_SETUP.md` for platform-specific instructions.

## 🔍 Verify Setup

After running setup, verify the database:

```bash
# Automated verification
node verify-db.js

# Manual verification
psql -h localhost -p 5432 -U pagar_user -d pagar_test -c "SELECT version();"
```

## 📝 Connection Details

Once set up, connection details are saved to `db_connection.txt`:

```
CONNECTION_STRING=postgresql://pagar_user:pagar_test_password@localhost:5432/pagar_test
DB_HOST=localhost
DB_PORT=5432
DB_USER=pagar_user
DB_PASSWORD=pagar_test_password
DB_NAME=pagar_test
```

## 🗄️ Database Requirements

The test database must have:
- ✅ PostgreSQL 17
- ✅ Database name: `pagar_test`
- ✅ User: `pagar_user`
- ✅ Port: 5432
- ✅ CLEAN/EMPTY (no prior PagarBook data)
- ✅ Ready for migrations from `supabase/migrations/`

## 🧪 Running Tests

### Verify Connection
```bash
node verify-db.js
```

### Apply Migrations
```bash
export DATABASE_URL="postgresql://pagar_user:pagar_test_password@localhost:5432/pagar_test"
psql -h localhost -p 5432 -U pagar_user -d pagar_test -f ../supabase/migrations/202611050001_phase1_schema.sql
```

### Connect Interactively
```bash
psql -h localhost -p 5432 -U pagar_user -d pagar_test
```

## 🛠️ Common Commands

```bash
# Docker Container Management
docker ps                          # List running containers
docker ps -a                       # List all containers
docker stop pagar-postgres-test    # Stop container
docker start pagar-postgres-test   # Start container
docker logs pagar-postgres-test    # View logs
docker exec -it pagar-postgres-test bash  # Access container shell

# Interactive Connection
docker exec -it pagar-postgres-test psql -U pagar_user -d pagar_test

# Database Operations
pg_dump -h localhost -p 5432 -U pagar_user -d pagar_test > backup.sql
psql -h localhost -p 5432 -U pagar_user -d pagar_test < backup.sql

# Reset Database
dropdb -h localhost -p 5432 -U postgres pagar_test
createdb -h localhost -p 5432 -U postgres pagar_test
```

## 🔐 Security Notes

⚠️ **Important:**
- This is a LOCAL TEST DATABASE only
- Default credentials are intentionally simple
- Do NOT use these credentials in production
- Always use separate secure credentials for hosted environments
- Do not commit `db_connection.txt` if it contains sensitive values

## 📖 Detailed Documentation

For complete setup guide, troubleshooting, and advanced usage, see:
- **[DATABASE_SETUP.md](./DATABASE_SETUP.md)** - Comprehensive guide

## 🆘 Troubleshooting

### Docker not running
```powershell
# Windows - Start Docker Desktop from Start Menu
# Then verify:
docker --version
```

### Container won't start
```bash
docker logs pagar-postgres-test
```

### Connection refused
```bash
# Check if container is running
docker ps | grep pagar-postgres-test

# Check PostgreSQL is ready
docker exec pagar-postgres-test pg_isready -U pagar_user
```

For more troubleshooting steps, see **DATABASE_SETUP.md**.

## 🎯 Next Steps

1. ✅ Run setup script (PowerShell or Batch)
2. ✅ Wait for verification
3. ✅ Review `db_connection.txt`
4. ✅ Run `node verify-db.js`
5. ✅ Apply migrations from `../supabase/migrations/`
6. ✅ Run test suites
7. ✅ Verify RLS policies
8. ✅ Prepare deployment plan

## 📚 References

- PostgreSQL 17 Docs: https://www.postgresql.org/docs/17/
- Docker Docs: https://docs.docker.com/
- Supabase Docs: https://supabase.io/docs
- psql Commands: https://www.postgresql.org/docs/17/app-psql.html

---

**Last Updated:** 2026-11-20
**PostgreSQL Version:** 17
**Status:** Setup scripts ready for use

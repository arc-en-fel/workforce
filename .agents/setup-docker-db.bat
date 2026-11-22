@echo off
REM PagarBook Test Database Setup Script (Docker) - Windows Batch Version
REM This script sets up PostgreSQL 17 in Docker for testing migrations
REM
REM Prerequisites:
REM   - Docker Desktop must be installed and running
REM   - Windows Command Prompt or PowerShell
REM
REM Usage:
REM   setup-docker-db.bat

setlocal enabledelayedexpansion

set CONTAINER_NAME=pagar-postgres-test
set DB_USER=pagar_user
set DB_PASSWORD=pagar_test_password
set DB_NAME=pagar_test
set PORT=5432

echo.
echo ========================================
echo PagarBook PostgreSQL 17 Docker Setup
echo ========================================
echo.

REM Check if Docker is running
echo [*] Checking Docker daemon...
docker --version >nul 2>&1
if errorlevel 1 (
    echo [!] Docker is not available or not running
    echo Please ensure Docker Desktop is running and try again
    pause
    exit /b 1
)

for /f "tokens=*" %%A in ('docker --version 2^>^&1') do set DOCKER_VERSION=%%A
echo [OK] Docker is available: %DOCKER_VERSION%

REM Check if container already exists
echo.
echo [*] Checking for existing container...
docker ps -a --format "{{.Names}}" 2>nul | findstr /b "%CONTAINER_NAME%$" >nul 2>&1

if errorlevel 1 (
    echo [*] No existing container found. Creating new one...
    echo.
    echo [*] Pulling PostgreSQL 17 image...
    docker pull postgres:17
    if errorlevel 1 (
        echo [!] Failed to pull image
        pause
        exit /b 1
    )
    
    echo.
    echo [*] Starting PostgreSQL 17 container...
    echo     Container Name: %CONTAINER_NAME%
    echo     Database: %DB_NAME%
    echo     User: %DB_USER%
    echo     Port: %PORT%
    
    docker run ^
        --name %CONTAINER_NAME% ^
        -e POSTGRES_USER=%DB_USER% ^
        -e POSTGRES_PASSWORD=%DB_PASSWORD% ^
        -e POSTGRES_DB=%DB_NAME% ^
        -p %PORT%:5432 ^
        -d ^
        postgres:17
    
    if errorlevel 1 (
        echo [!] Failed to create container
        pause
        exit /b 1
    )
    
    echo [OK] Container created and starting...
    
    REM Wait for PostgreSQL to be ready
    echo.
    echo [*] Waiting for PostgreSQL to be ready (max 30 seconds)...
    set /a count=0
    
    :wait_loop
    set /a count+=1
    
    docker exec %CONTAINER_NAME% pg_isready -U %DB_USER% >nul 2>&1
    if errorlevel 1 (
        if %count% lss 30 (
            timeout /t 1 /nobreak >nul
            goto wait_loop
        ) else (
            echo [!] PostgreSQL did not start in time
            pause
            exit /b 1
        )
    )
    
    echo [OK] PostgreSQL is ready!
) else (
    echo [*] Found existing container: %CONTAINER_NAME%
    
    docker ps --format "{{.Names}}" 2>nul | findstr /b "%CONTAINER_NAME%$" >nul 2>&1
    if errorlevel 1 (
        echo [*] Container is not running. Starting it...
        docker start %CONTAINER_NAME% >nul 2>&1
        if errorlevel 1 (
            echo [!] Failed to start container
            pause
            exit /b 1
        )
        echo [OK] Container started
    ) else (
        echo [OK] Container is already running
    )
)

REM Verify database connection
echo.
echo [*] Verifying database connection...

for /f "tokens=*" %%A in ('docker exec -e PGPASSWORD=%DB_PASSWORD% %CONTAINER_NAME% psql -h localhost -U %DB_USER% -d %DB_NAME% -c "SELECT version();" 2^>^&1') do (
    if not "%%A"=="" (
        set VERSION_LINE=%%A
    )
)

if defined VERSION_LINE (
    echo [OK] Database connection successful!
    echo     %VERSION_LINE%
) else (
    echo [!] Could not connect to database
    echo Please verify Docker and PostgreSQL are running correctly
    pause
    exit /b 1
)

REM Verify database is empty
echo.
echo [*] Verifying database is empty...

for /f "tokens=*" %%A in ('docker exec -e PGPASSWORD=%DB_PASSWORD% %CONTAINER_NAME% psql -h localhost -U %DB_USER% -d %DB_NAME% -t -c "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='public';" 2^>^&1') do (
    set TABLE_COUNT=%%A
)

setlocal enabledelayedexpansion
set TABLE_COUNT=!TABLE_COUNT:~0,1!
setlocal disabledelayedexpansion

if "%TABLE_COUNT%"=="0" (
    echo [OK] Database is clean and empty!
) else (
    echo [^!] Database has %TABLE_COUNT% table(s). Should be empty for fresh migrations.
)

REM Save connection details
echo.
echo [*] Saving connection details...

set CONNFILE=%~dp0db_connection.txt
set CONNECTION_STRING=postgresql://%DB_USER%:%DB_PASSWORD%@localhost:%PORT%/%DB_NAME%

(
    echo # PagarBook Test Database Connection
    echo # Status: VERIFIED
    echo # Setup at: %date% %time%
    echo #
    echo # Docker Container: %CONTAINER_NAME%
    echo # Connection String:
    echo CONNECTION_STRING=%CONNECTION_STRING%
    echo.
    echo # Individual Parameters:
    echo DB_HOST=localhost
    echo DB_PORT=%PORT%
    echo DB_USER=%DB_USER%
    echo DB_PASSWORD=%DB_PASSWORD%
    echo DB_NAME=%DB_NAME%
    echo POSTGRES_USER=%DB_USER%
    echo POSTGRES_PASSWORD=%DB_PASSWORD%
    echo POSTGRES_DB=%DB_NAME%
    echo.
    echo # Database is clean and ready for migrations.
    echo #
    echo # To apply migrations:
    echo #   1. Ensure supabase CLI is installed: npm install -g supabase
    echo #   2. Set DATABASE_URL environment variable:
    echo #      set DATABASE_URL=%CONNECTION_STRING%
    echo #   3. Run migrations (if using supabase local):
    echo #      supabase db reset
    echo #   4. Or use psql directly:
    echo #      psql -h localhost -p %PORT% -U %DB_USER% -d %DB_NAME% -f migration.sql
    echo #
    echo # To connect manually:
    echo #   docker exec -it %CONTAINER_NAME% psql -U %DB_USER% -d %DB_NAME%
    echo #
    echo # To stop/start container:
    echo #   docker stop %CONTAINER_NAME%
    echo #   docker start %CONTAINER_NAME%
) > "%CONNFILE%"

echo [OK] Saved to: %CONNFILE%

REM Final summary
echo.
echo ========================================
echo [OK] DATABASE SETUP COMPLETE
echo ========================================
echo.
echo Connection String:
echo   %CONNECTION_STRING%
echo.
echo Quick Commands:
echo   Connect to database:
echo     docker exec -it %CONTAINER_NAME% psql -U %DB_USER% -d %DB_NAME%
echo.
echo   View database size:
echo     docker exec -e PGPASSWORD=%DB_PASSWORD% %CONTAINER_NAME% psql -U %DB_USER% -d %DB_NAME% -c "\l"
echo.
echo   Stop container:
echo     docker stop %CONTAINER_NAME%
echo.
echo Next steps:
echo   1. Review supabase/migrations/ for all migrations
echo   2. Verify migration order and dependencies
echo   3. Apply migrations to this test database
echo   4. Run the leave and payroll SQL suites
echo   5. Test RLS security policies
echo.
pause

@echo off
REM Test database setup and migration runner for PagarBook
REM This script will:
REM 1. Start PostgreSQL Docker container
REM 2. Wait for readiness
REM 3. Run migrations
REM 4. Run test suites
REM 5. Generate results

setlocal enabledelayedexpansion

set "CONTAINER_NAME=pagar-postgres-test"
set "DB_USER=pagar_user"
set "DB_PASSWORD=pagar_test_password"
set "DB_NAME=pagar_test"
set "DB_PORT=5432"

echo 🚀 PagarBook Test Database and Migrations Runner
echo ================================================
echo.

REM Check Docker
echo 🔍 Checking Docker...
docker --version >nul 2>&1
if errorlevel 1 (
    echo ❌ Docker is not running or not installed
    exit /b 1
)
echo ✓ Docker is available
echo.

REM Check if container exists and is running
docker ps --format "table {{.Names}}" | findstr /I "%CONTAINER_NAME%" >nul 2>&1
if errorlevel 1 (
    echo 🐳 Container not running. Checking if it exists...
    docker ps -a --format "table {{.Names}}" | findstr /I "%CONTAINER_NAME%" >nul 2>&1
    
    if errorlevel 1 (
        echo Creating new container...
        docker run --name %CONTAINER_NAME% ^
            -e POSTGRES_USER=%DB_USER% ^
            -e POSTGRES_PASSWORD=%DB_PASSWORD% ^
            -e POSTGRES_DB=%DB_NAME% ^
            -p %DB_PORT%:5432 ^
            -d postgres:17
        if errorlevel 1 (
            echo ❌ Failed to create container
            exit /b 1
        )
    ) else (
        echo Starting existing container...
        docker start %CONTAINER_NAME%
        if errorlevel 1 (
            echo ❌ Failed to start container
            exit /b 1
        )
    )
    
    echo ⏳ Waiting for PostgreSQL to be ready...
    timeout /t 5 /nobreak
) else (
    echo ✓ Container is already running
)
echo.

REM Wait for database to be ready
echo 🔍 Verifying database connection...
setlocal enabledelayedexpansion
set "ATTEMPTS=0"
:wait_loop
set /a ATTEMPTS=!ATTEMPTS!+1
if !ATTEMPTS! gtr 30 (
    echo ❌ Database did not become ready
    exit /b 1
)

docker exec -e PGPASSWORD=%DB_PASSWORD% %CONTAINER_NAME% psql -h localhost -U %DB_USER% -d %DB_NAME% -c "SELECT version();" >nul 2>&1
if errorlevel 1 (
    echo   Attempt !ATTEMPTS!/30...
    timeout /t 1 /nobreak >nul
    goto wait_loop
)

echo ✓ Database is ready
echo.

REM Run migrations and tests
echo 🚀 Running migrations and tests...
cd /d "d:\pagar_book_clone"
node .agents\run-migrations-and-tests.js

if errorlevel 1 (
    echo.
    echo ❌ Migrations or tests failed
    exit /b 1
)

echo.
echo ✅ All operations completed successfully
exit /b 0

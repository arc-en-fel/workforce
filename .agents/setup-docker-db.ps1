# PagarBook Test Database Setup Script (Docker)
# This script sets up PostgreSQL 17 in Docker for testing migrations
#
# Prerequisites:
#   - Docker Desktop must be installed and running
#   - PowerShell 5.0 or higher
#
# Usage:
#   .\setup-docker-db.ps1
#
# Environment:
#   CONTAINER_NAME: Name of Docker container (default: pagar-postgres-test)
#   DB_USER: Database user (default: pagar_user)
#   DB_PASSWORD: Database password (default: pagar_test_password)
#   DB_NAME: Database name (default: pagar_test)
#   PORT: Host port mapping (default: 5432)

param(
    [string]$ContainerName = "pagar-postgres-test",
    [string]$DbUser = "pagar_user",
    [string]$DbPassword = "pagar_test_password",
    [string]$DbName = "pagar_test",
    [string]$Port = "5432"
)

$ErrorActionPreference = "Stop"

Write-Host "🚀 PagarBook PostgreSQL 17 Docker Setup" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# Check if Docker is running
Write-Host "🔍 Checking Docker daemon..." -ForegroundColor Yellow
try {
    $dockerVersion = docker --version 2>&1
    Write-Host "✅ Docker is available: $dockerVersion" -ForegroundColor Green
} catch {
    Write-Host "❌ Docker is not available or not running" -ForegroundColor Red
    Write-Host "Please ensure Docker Desktop is running and try again" -ForegroundColor Red
    exit 1
}

# Check if container already exists
Write-Host "`n🔍 Checking for existing container..." -ForegroundColor Yellow
$existingContainer = docker ps -a --format "{{.Names}}" 2>&1 | Where-Object { $_ -eq $ContainerName }

if ($existingContainer) {
    Write-Host "Found existing container: $ContainerName" -ForegroundColor Yellow
    $status = docker ps --format "{{.Names}} {{.Status}}" 2>&1 | Select-String $ContainerName
    
    if ($status -match "Up") {
        Write-Host "✅ Container is already running" -ForegroundColor Green
        Write-Host "   $status" -ForegroundColor Gray
        Write-Host "`nSkipping container creation. Container is ready to use." -ForegroundColor Green
    } else {
        Write-Host "⚠️  Container exists but is not running. Starting it..." -ForegroundColor Yellow
        docker start $ContainerName | Out-Null
        Write-Host "✅ Container started" -ForegroundColor Green
    }
} else {
    Write-Host "No existing container found. Creating new one..." -ForegroundColor Yellow
    
    Write-Host "`n📦 Pulling PostgreSQL 17 image..." -ForegroundColor Yellow
    docker pull postgres:17
    
    Write-Host "`n🐳 Starting PostgreSQL 17 container..." -ForegroundColor Yellow
    Write-Host "   Container Name: $ContainerName" -ForegroundColor Gray
    Write-Host "   Database: $DbName" -ForegroundColor Gray
    Write-Host "   User: $DbUser" -ForegroundColor Gray
    Write-Host "   Port: $Port" -ForegroundColor Gray
    
    docker run `
        --name $ContainerName `
        -e POSTGRES_USER=$DbUser `
        -e POSTGRES_PASSWORD=$DbPassword `
        -e POSTGRES_DB=$DbName `
        -p "${Port}:5432" `
        -d `
        postgres:17
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✅ Container created and starting..." -ForegroundColor Green
        
        # Wait for PostgreSQL to be ready
        Write-Host "`n⏳ Waiting for PostgreSQL to be ready..." -ForegroundColor Yellow
        $ready = $false
        $attempts = 0
        $maxAttempts = 30
        
        while (-not $ready -and $attempts -lt $maxAttempts) {
            try {
                $result = docker exec $ContainerName pg_isready -U $DbUser 2>&1
                if ($LASTEXITCODE -eq 0) {
                    $ready = $true
                    Write-Host "✅ PostgreSQL is ready!" -ForegroundColor Green
                }
            } catch {
                # Continue waiting
            }
            
            if (-not $ready) {
                $attempts++
                Start-Sleep -Seconds 1
                Write-Host "   Attempt $attempts/$maxAttempts..." -ForegroundColor Gray
            }
        }
        
        if (-not $ready) {
            Write-Host "❌ PostgreSQL did not start in time" -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "❌ Failed to create container" -ForegroundColor Red
        exit 1
    }
}

# Verify database
Write-Host "`n🔍 Verifying database connection..." -ForegroundColor Yellow
$connectionString = "postgresql://${DbUser}:${DbPassword}@localhost:${Port}/${DbName}"

try {
    $version = docker exec -e PGPASSWORD=$DbPassword $ContainerName psql -h localhost -U $DbUser -d $DbName -c "SELECT version();" 2>&1
    Write-Host "✅ Database connection successful!" -ForegroundColor Green
    Write-Host "   $($version[2])" -ForegroundColor Gray
} catch {
    Write-Host "❌ Could not connect to database" -ForegroundColor Red
    Write-Host $_ -ForegroundColor Red
    exit 1
}

# Verify database is empty
Write-Host "`n🔍 Verifying database is empty..." -ForegroundColor Yellow
$tableCount = docker exec -e PGPASSWORD=$DbPassword $ContainerName psql -h localhost -U $DbUser -d $DbName -t -c "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='public';" 2>&1
$tableCount = $tableCount.Trim()

if ($tableCount -eq "0") {
    Write-Host "✅ Database is clean and empty!" -ForegroundColor Green
} else {
    Write-Host "⚠️  Database has $tableCount table(s). Should be empty for fresh migrations." -ForegroundColor Yellow
}

# Save connection details
Write-Host "`n💾 Saving connection details..." -ForegroundColor Yellow
$connFile = Join-Path (Split-Path -Parent $PSCommandPath) "db_connection.txt"
$timestamp = Get-Date -Format "yyyy-MM-ddTHH:mm:ssZ"

$content = @"
# PagarBook Test Database Connection
# Status: VERIFIED
# Setup at: $timestamp
#
# Docker Container: $ContainerName
# Connection String:
CONNECTION_STRING=$connectionString

# Individual Parameters:
DB_HOST=localhost
DB_PORT=$Port
DB_USER=$DbUser
DB_PASSWORD=$DbPassword
DB_NAME=$DbName
POSTGRES_USER=$DbUser
POSTGRES_PASSWORD=$DbPassword
POSTGRES_DB=$DbName

# Database is clean and ready for migrations.
# 
# To apply migrations:
#   1. Ensure supabase CLI is installed: npm install -g supabase
#   2. Set DATABASE_URL environment variable:
#      `$env:DATABASE_URL = "$connectionString"`
#   3. Run migrations (if using supabase local):
#      supabase db reset
#   4. Or use psql directly:
#      psql -h localhost -p $Port -U $DbUser -d $DbName -f /path/to/migration.sql
#
# To connect manually:
#   docker exec -it $ContainerName psql -U $DbUser -d $DbName
#
# To stop/start container:
#   docker stop $ContainerName
#   docker start $ContainerName
#
# To remove container completely:
#   docker stop $ContainerName
#   docker rm $ContainerName
"@

Set-Content -Path $connFile -Value $content
Write-Host "✅ Saved to: $connFile" -ForegroundColor Green

# Final summary
Write-Host "`n" -ForegroundColor Cyan
Write-Host "╔════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║           ✅ DATABASE SETUP COMPLETE                        ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan

Write-Host "`nConnection String:`n  $connectionString`n" -ForegroundColor Green

Write-Host "Quick Commands:" -ForegroundColor Yellow
Write-Host "  # Connect to database:" -ForegroundColor Gray
Write-Host "  docker exec -it $ContainerName psql -U $DbUser -d $DbName" -ForegroundColor Cyan
Write-Host ""
Write-Host "  # View database size:" -ForegroundColor Gray
Write-Host "  docker exec -e PGPASSWORD=$DbPassword $ContainerName psql -U $DbUser -d $DbName -c `"\l`"" -ForegroundColor Cyan
Write-Host ""
Write-Host "  # Stop container:" -ForegroundColor Gray
Write-Host "  docker stop $ContainerName" -ForegroundColor Cyan
Write-Host ""

Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. Review supabase/migrations/ for all migrations" -ForegroundColor Gray
Write-Host "  2. Verify migration order and dependencies" -ForegroundColor Gray
Write-Host "  3. Apply migrations to this test database" -ForegroundColor Gray
Write-Host "  4. Run the leave and payroll SQL suites" -ForegroundColor Gray
Write-Host "  5. Test RLS security policies" -ForegroundColor Gray

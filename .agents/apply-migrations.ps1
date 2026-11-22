# Apply Leave and Payroll Migrations to Test Database
# This script applies all leave and payroll migrations in order and runs their test suites

param(
    [string]$ContainerName = "pagar-postgres-test",
    [string]$DbUser = "pagar_user",
    [string]$DbPassword = "pagar_test_password",
    [string]$DbName = "pagar_test"
)

$ErrorActionPreference = "Stop"

Write-Host "🚀 Applying Leave & Payroll Migrations" -ForegroundColor Cyan
Write-Host "======================================`n" -ForegroundColor Cyan

# Verify container is running
Write-Host "🔍 Verifying Docker container..." -ForegroundColor Yellow
try {
    $status = docker ps --format "{{.Names}}" | Where-Object { $_ -eq $ContainerName }
    if (-not $status) {
        Write-Host "❌ Container $ContainerName is not running" -ForegroundColor Red
        exit 1
    }
    Write-Host "✅ Container is running`n" -ForegroundColor Green
} catch {
    Write-Host "❌ Failed to verify container: $_" -ForegroundColor Red
    exit 1
}

# Function to run a migration file
function Apply-Migration {
    param(
        [string]$MigrationFile,
        [string]$Description
    )
    
    Write-Host "📦 Applying: $Description" -ForegroundColor Yellow
    Write-Host "   File: $MigrationFile" -ForegroundColor Gray
    
    # Read migration file
    if (-not (Test-Path $MigrationFile)) {
        Write-Host "   ❌ File not found: $MigrationFile" -ForegroundColor Red
        return $false
    }
    
    # Execute migration
    try {
        $result = docker exec -e PGPASSWORD=$DbPassword $ContainerName psql `
            -h localhost `
            -U $DbUser `
            -d $DbName `
            -f "/dev/stdin" < $MigrationFile 2>&1
        
        if ($LASTEXITCODE -eq 0) {
            Write-Host "   ✅ Migration applied successfully" -ForegroundColor Green
            return $true
        } else {
            Write-Host "   ❌ Migration failed" -ForegroundColor Red
            Write-Host "   Output: $result" -ForegroundColor Red
            return $false
        }
    } catch {
        Write-Host "   ❌ Error executing migration: $_" -ForegroundColor Red
        return $false
    }
}

# Function to run a test file
function Run-Test {
    param(
        [string]$TestFile,
        [string]$Description
    )
    
    Write-Host "`n🧪 Testing: $Description" -ForegroundColor Yellow
    Write-Host "   File: $TestFile" -ForegroundColor Gray
    
    # Read test file
    if (-not (Test-Path $TestFile)) {
        Write-Host "   ⚠️  Test file not found, skipping: $TestFile" -ForegroundColor Yellow
        return $null
    }
    
    # Execute test
    try {
        $result = docker exec -e PGPASSWORD=$DbPassword $ContainerName psql `
            -h localhost `
            -U $DbUser `
            -d $DbName `
            -f "/dev/stdin" < $TestFile 2>&1
        
        if ($LASTEXITCODE -eq 0) {
            Write-Host "   ✅ Tests passed" -ForegroundColor Green
            return $true
        } else {
            Write-Host "   ⚠️  Tests failed or had errors" -ForegroundColor Yellow
            Write-Host "   Output (last 20 lines):" -ForegroundColor Gray
            $lines = $result -split "`n"
            $lines[-20..-1] | ForEach-Object { Write-Host "     $_" -ForegroundColor Gray }
            return $false
        }
    } catch {
        Write-Host "   ❌ Error running test: $_" -ForegroundColor Red
        return $false
    }
}

# Function to verify table existence
function Verify-Tables {
    param(
        [string[]]$TableNames,
        [string]$Description
    )
    
    Write-Host "`n✓ Verifying: $Description" -ForegroundColor Cyan
    
    $missingTables = @()
    foreach ($table in $TableNames) {
        $query = "SELECT EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='$table');"
        $result = docker exec -e PGPASSWORD=$DbPassword $ContainerName psql `
            -h localhost `
            -U $DbUser `
            -d $DbName `
            -t -c $query 2>&1 | Select-String "t"
        
        if ($result) {
            Write-Host "  ✅ Table '$table' exists" -ForegroundColor Green
        } else {
            Write-Host "  ❌ Table '$table' not found" -ForegroundColor Red
            $missingTables += $table
        }
    }
    
    if ($missingTables.Count -eq 0) {
        return $true
    } else {
        Write-Host "  ❌ Missing tables: $($missingTables -join ', ')" -ForegroundColor Red
        return $false
    }
}

# Function to verify RPC functions
function Verify-Functions {
    param(
        [string[]]$FunctionNames,
        [string]$Description
    )
    
    Write-Host "`n✓ Verifying: $Description" -ForegroundColor Cyan
    
    $missingFuncs = @()
    foreach ($func in $FunctionNames) {
        $query = "SELECT EXISTS(SELECT 1 FROM pg_proc WHERE proname='$func' AND pronamespace=(SELECT oid FROM pg_namespace WHERE nspname='public'));"
        $result = docker exec -e PGPASSWORD=$DbPassword $ContainerName psql `
            -h localhost `
            -U $DbUser `
            -d $DbName `
            -t -c $query 2>&1 | Select-String "t"
        
        if ($result) {
            Write-Host "  ✅ Function '$func' exists" -ForegroundColor Green
        } else {
            Write-Host "  ❌ Function '$func' not found" -ForegroundColor Red
            $missingFuncs += $func
        }
    }
    
    if ($missingFuncs.Count -eq 0) {
        return $true
    } else {
        Write-Host "  ❌ Missing functions: $($missingFuncs -join ', ')" -ForegroundColor Red
        return $false
    }
}

# Array to track results
$results = @{
    migrations = @()
    tests = @()
    verifications = @()
}

# ====== LEAVE MIGRATIONS ======
Write-Host "`n" -ForegroundColor Cyan
Write-Host "▶ LEAVE MIGRATIONS" -ForegroundColor Cyan
Write-Host "─────────────────" -ForegroundColor Cyan

# 1. Leave Foundation
$migFile = ".\supabase\migrations\202611200001_leave_foundation.sql"
$migOk = Apply-Migration $migFile "202611200001_leave_foundation.sql - Leave foundation tables"
$results.migrations += @{ id = "202611200001"; status = if ($migOk) { "success" } else { "failed" }; file = "leave_foundation" }

if ($migOk) {
    $tableOk = Verify-Tables @("work_calendars", "company_holidays", "leave_types", "leave_policy_versions", "leave_accounts") "Leave foundation tables created"
    $results.verifications += @{ name = "leave_foundation_tables"; status = if ($tableOk) { "success" } else { "failed" } }
}

# 2. Leave Commands
$migFile = ".\supabase\migrations\202611200002_leave_commands.sql"
$migOk = Apply-Migration $migFile "202611200002_leave_commands.sql - Leave RPC functions"
$results.migrations += @{ id = "202611200002"; status = if ($migOk) { "success" } else { "failed" }; file = "leave_commands" }

if ($migOk) {
    $funcOk = Verify-Functions @("save_work_calendar", "create_leave_policy", "submit_leave_request", "decide_leave_request", "cancel_leave_request") "Leave RPC functions"
    $results.verifications += @{ name = "leave_rpc_functions"; status = if ($funcOk) { "success" } else { "failed" } }
}

# 3. Leave Documents
$migFile = ".\supabase\migrations\202611200003_leave_documents.sql"
$migOk = Apply-Migration $migFile "202611200003_leave_documents.sql - Leave document storage"
$results.migrations += @{ id = "202611200003"; status = if ($migOk) { "success" } else { "failed" }; file = "leave_documents" }

if ($migOk) {
    $tableOk = Verify-Tables @("leave_attachments") "Leave attachments table created"
    $results.verifications += @{ name = "leave_documents_tables"; status = if ($tableOk) { "success" } else { "failed" } }
}

# Run leave management tests
$testFile = ".\supabase\tests\leave_management.sql"
$testResult = Run-Test $testFile "leave_management.sql"
if ($testResult -ne $null) {
    $results.tests += @{ name = "leave_management"; status = if ($testResult) { "passed" } else { "failed" } }
}

# ====== PAYROLL MIGRATIONS ======
Write-Host "`n" -ForegroundColor Cyan
Write-Host "▶ PAYROLL MIGRATIONS" -ForegroundColor Cyan
Write-Host "───────────────────" -ForegroundColor Cyan

# 4. Payroll Foundation
$migFile = ".\supabase\migrations\202611200004_payroll_foundation.sql"
$migOk = Apply-Migration $migFile "202611200004_payroll_foundation.sql - Payroll foundation tables"
$results.migrations += @{ id = "202611200004"; status = if ($migOk) { "success" } else { "failed" }; file = "payroll_foundation" }

if ($migOk) {
    $tableOk = Verify-Tables @("payroll_policies", "salary_components", "salary_agreements", "payroll_periods", "payroll_items") "Payroll foundation tables created"
    $results.verifications += @{ name = "payroll_foundation_tables"; status = if ($tableOk) { "success" } else { "failed" } }
}

# 5. Payroll Configuration
$migFile = ".\supabase\migrations\202611200005_payroll_configuration.sql"
$migOk = Apply-Migration $migFile "202611200005_payroll_configuration.sql - Payroll RPC functions"
$results.migrations += @{ id = "202611200005"; status = if ($migOk) { "success" } else { "failed" }; file = "payroll_configuration" }

if ($migOk) {
    $funcOk = Verify-Functions @("create_payroll_policy", "create_salary_component", "create_salary_agreement", "create_payroll_period") "Payroll configuration RPC functions"
    $results.verifications += @{ name = "payroll_config_functions"; status = if ($funcOk) { "success" } else { "failed" } }
}

# 6. Payroll Calculation
$migFile = ".\supabase\migrations\202611200006_payroll_calculation.sql"
$migOk = Apply-Migration $migFile "202611200006_payroll_calculation.sql - Payroll calculation functions"
$results.migrations += @{ id = "202611200006"; status = if ($migOk) { "success" } else { "failed" }; file = "payroll_calculation" }

if ($migOk) {
    $funcOk = Verify-Functions @("calculate_payroll_period", "review_payroll_period") "Payroll calculation functions"
    $results.verifications += @{ name = "payroll_calc_functions"; status = if ($funcOk) { "success" } else { "failed" } }
}

# 7. Payroll Payments & Queries
$migFile = ".\supabase\migrations\202611200007_payroll_payments_queries.sql"
$migOk = Apply-Migration $migFile "202611200007_payroll_payments_queries.sql - Payment records and queries"
$results.migrations += @{ id = "202611200007"; status = if ($migOk) { "success" } else { "failed" }; file = "payroll_payments" }

if ($migOk) {
    $tableOk = Verify-Tables @("payroll_payments", "payroll_payslips") "Payment records and payslips tables created"
    $results.verifications += @{ name = "payroll_payments_tables"; status = if ($tableOk) { "success" } else { "failed" } }
    
    $funcOk = Verify-Functions @("record_payroll_payment", "get_payroll_workspace", "get_payroll_item") "Payroll payment RPC functions"
    $results.verifications += @{ name = "payroll_payment_functions"; status = if ($funcOk) { "success" } else { "failed" } }
}

# Run payroll tests
$testFile = ".\supabase\tests\payroll_management.sql"
$testResult = Run-Test $testFile "payroll_management.sql"
if ($testResult -ne $null) {
    $results.tests += @{ name = "payroll_management"; status = if ($testResult) { "passed" } else { "failed" } }
}

$testFile = ".\supabase\tests\payroll_policy_guards.sql"
$testResult = Run-Test $testFile "payroll_policy_guards.sql"
if ($testResult -ne $null) {
    $results.tests += @{ name = "payroll_policy_guards"; status = if ($testResult) { "passed" } else { "failed" } }
}

# ====== SUMMARY ======
Write-Host "`n" -ForegroundColor Cyan
Write-Host "╔════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║                     MIGRATION SUMMARY                       ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan

Write-Host "`nMigrations Applied:" -ForegroundColor Yellow
$results.migrations | ForEach-Object {
    $icon = if ($_.status -eq "success") { "✅" } else { "❌" }
    Write-Host "  $icon $_id - $_status" -ForegroundColor $(if ($_.status -eq "success") { "Green" } else { "Red" })
}

Write-Host "`nVerifications:" -ForegroundColor Yellow
$results.verifications | ForEach-Object {
    $icon = if ($_.status -eq "success") { "✅" } else { "❌" }
    Write-Host "  $icon $_.name - $_.status" -ForegroundColor $(if ($_.status -eq "success") { "Green" } else { "Red" })
}

Write-Host "`nTest Results:" -ForegroundColor Yellow
$results.tests | ForEach-Object {
    $icon = if ($_.status -eq "passed") { "✅" } else { "❌" }
    Write-Host "  $icon $_.name - $_.status" -ForegroundColor $(if ($_.status -eq "passed") { "Green" } else { "Red" })
}

# Calculate summary
$totalMigrations = $results.migrations.Count
$successMigrations = ($results.migrations | Where-Object { $_.status -eq "success" }).Count
$failedMigrations = $totalMigrations - $successMigrations

Write-Host "`nOverall: $successMigrations/$totalMigrations migrations successful" -ForegroundColor $(if ($failedMigrations -eq 0) { "Green" } else { "Red" })

if ($failedMigrations -gt 0) {
    Write-Host "`n❌ Some migrations failed. Review output above for details." -ForegroundColor Red
    exit 1
} else {
    Write-Host "`n✅ All migrations applied successfully!" -ForegroundColor Green
}

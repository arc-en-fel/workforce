# Apply all migrations to isolated PostgreSQL 17 database
param(
    [string]$MigrationsDir = "d:\pagar_book_clone\supabase\migrations",
    [string]$OutputFile = "d:\pagar_book_clone\.deployment-verification\test-results\migrations-applied.json",
    [string]$ContainerName = "workforce_isolated_test",
    [string]$DbName = "workforce_isolated_test"
)

$ErrorActionPreference = "Stop"

# Get all migration files in order
$migrations = Get-ChildItem -Path $MigrationsDir -Filter "*.sql" | Sort-Object Name

Write-Host "Found $($migrations.Count) migration files"

$results = @{
    database = $DbName
    container = $ContainerName
    totalMigrations = $migrations.Count
    appliedSuccessfully = 0
    failed = 0
    migrations = @()
    startTime = (Get-Date).ToString("o")
    endTime = $null
}

foreach ($migration in $migrations) {
    Write-Host "`nApplying: $($migration.Name)" -ForegroundColor Cyan
    
    $migrationResult = @{
        filename = $migration.Name
        filepath = $migration.FullName
        filesize = $migration.Length
        checksum = $null
        executionTimeMs = 0
        status = "pending"
        output = ""
        error = $null
        warnings = @()
        notices = @()
    }
    
    # Calculate SHA256 checksum
    try {
        $hash = Get-FileHash -Path $migration.FullName -Algorithm SHA256
        $migrationResult.checksum = $hash.Hash
    } catch {
        $migrationResult.error = "Failed to calculate checksum: $_"
        $migrationResult.status = "error"
        $results.migrations += $migrationResult
        $results.failed++
        break
    }
    
    # Apply migration
    $startTime = Get-Date
    try {
        # Copy migration file to container
        $tempFile = "/tmp/$($migration.Name)"
        docker cp $migration.FullName "${ContainerName}:${tempFile}" 2>&1 | Out-Null
        
        # Execute migration and capture output
        $output = docker exec $ContainerName psql -U postgres -d $DbName -f $tempFile 2>&1 | Out-String
        
        $endTime = Get-Date
        $migrationResult.executionTimeMs = [math]::Round(($endTime - $startTime).TotalMilliseconds, 2)
        
        # Parse output for warnings and notices
        $outputLines = $output -split "`n"
        foreach ($line in $outputLines) {
            if ($line -match "WARNING:|WARN:") {
                $migrationResult.warnings += $line.Trim()
            }
            if ($line -match "NOTICE:") {
                $migrationResult.notices += $line.Trim()
            }
        }
        
        $migrationResult.output = $output
        $migrationResult.status = "success"
        $results.appliedSuccessfully++
        
        Write-Host "  [OK] Success ($($migrationResult.executionTimeMs)ms)" -ForegroundColor Green
        if ($migrationResult.warnings.Count -gt 0) {
            Write-Host "  [WARN] Warnings: $($migrationResult.warnings.Count)" -ForegroundColor Yellow
        }
        if ($migrationResult.notices.Count -gt 0) {
            Write-Host "  [INFO] Notices: $($migrationResult.notices.Count)" -ForegroundColor Gray
        }
        
    } catch {
        $endTime = Get-Date
        $migrationResult.executionTimeMs = [math]::Round(($endTime - $startTime).TotalMilliseconds, 2)
        $migrationResult.error = $_.ToString()
        $migrationResult.status = "failed"
        $results.failed++
        
        Write-Host "  [FAILED] $($migrationResult.error)" -ForegroundColor Red
        
        # Stop on first failure
        $results.migrations += $migrationResult
        break
    }
    
    $results.migrations += $migrationResult
}

$results.endTime = (Get-Date).ToString("o")

# Save results to JSON
$results | ConvertTo-Json -Depth 10 | Set-Content -Path $OutputFile -Encoding UTF8

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "Migration Application Complete" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Total migrations: $($results.totalMigrations)"
Write-Host "Applied successfully: $($results.appliedSuccessfully)" -ForegroundColor Green
Write-Host "Failed: $($results.failed)" -ForegroundColor $(if ($results.failed -gt 0) { "Red" } else { "Green" })
Write-Host "Results saved to: $OutputFile"

exit $results.failed

param(
    [ValidateSet('debug', 'release', 'both')]
    [string]$Mode = 'both',
    [string]$Configuration = 'config/local.json'
)

$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent $PSScriptRoot
$mobile = Join-Path $repository 'apps/mobile'
$destination = Join-Path $repository 'artifacts/android'
$previousGradleDebug = $env:DEBUG

Push-Location -LiteralPath $mobile
try {
    # Gradle's Windows wrapper echoes its full command when DEBUG is set,
    # including base64-encoded Dart defines. Never print embedded credentials.
    [Environment]::SetEnvironmentVariable('DEBUG', $null, 'Process')
    $configurationPath = (Resolve-Path -LiteralPath $Configuration).Path
    $configurationValues = Get-Content -LiteralPath $configurationPath -Raw | ConvertFrom-Json
    foreach ($name in @('SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY')) {
        if ([string]::IsNullOrWhiteSpace([string]$configurationValues.$name)) {
            throw "The selected configuration must provide $name. Configuration values are never printed."
        }
    }
    if ([string]$configurationValues.SUPABASE_PUBLISHABLE_KEY -like 'sb_secret_*') {
        throw 'A server secret must not be embedded in an Android application.'
    }
    $modes = if ($Mode -eq 'both') { @('debug', 'release') } else { @($Mode) }
    foreach ($buildMode in $modes) {
        & flutter build apk "--$buildMode" '--target-platform=android-arm,android-arm64,android-x64' "--dart-define-from-file=$configurationPath"
        if ($LASTEXITCODE -ne 0) {
            throw "Flutter $buildMode build failed (exit $LASTEXITCODE)."
        }
        $apk = Join-Path $mobile "build/app/outputs/flutter-apk/app-$buildMode.apk"
        & (Join-Path $PSScriptRoot 'verify-android-apk.ps1') -ApkPath $apk -BuildMode $buildMode
        New-Item -ItemType Directory -Path $destination -Force | Out-Null
        $name = "workforce-$buildMode.apk"
        if ($buildMode -eq 'release' -and -not (Test-Path -LiteralPath 'android/key.properties')) {
            $name = 'workforce-release-unsigned.apk'
            Write-Warning 'Release signing is not configured. The unsigned release APK must be signed with the existing production key before distribution.'
        }
        # flutter run writes app-debug.apk again for the selected device ABI.
        # Keep verified distribution copies outside that shared build location.
        $output = Join-Path $destination $name
        Copy-Item -LiteralPath $apk -Destination $output
        $hash = (Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()
        Set-Content -LiteralPath "$output.sha256" -Value "$hash  $name" -Encoding ascii
        Write-Output "Saved $output ($((Get-Item -LiteralPath $output).Length) bytes)."
    }
}
finally {
    [Environment]::SetEnvironmentVariable('DEBUG', $previousGradleDebug, 'Process')
    Pop-Location
}

param(
    [Parameter(Mandatory = $true)]
    [string]$ApkPath,
    [ValidateSet('debug', 'release')]
    [string]$BuildMode = 'debug'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$resolvedApk = (Resolve-Path -LiteralPath $ApkPath).Path
$archive = [System.IO.Compression.ZipFile]::OpenRead($resolvedApk)
try {
    # Plugin libraries can advertise ARM support even when Flutter itself was
    # built only for an x86_64 emulator. Inspect each required runtime library.
    $requiredLibraries = @('libflutter.so')
    if ($BuildMode -eq 'release') {
        $requiredLibraries += 'libapp.so'
    }
    $missing = @()
    foreach ($abi in @('armeabi-v7a', 'arm64-v8a', 'x86_64')) {
        foreach ($library in $requiredLibraries) {
            $entryName = "lib/$abi/$library"
            $entry = $archive.GetEntry($entryName)
            if ($null -eq $entry -or $entry.Length -eq 0) {
                $missing += $entryName
            }
        }
    }
    if ($BuildMode -eq 'debug' -and $null -eq $archive.GetEntry('assets/flutter_assets/kernel_blob.bin')) {
        $missing += 'assets/flutter_assets/kernel_blob.bin'
    }
    if ($missing.Count -gt 0) {
        throw "APK is not a complete universal $BuildMode build. Missing: $($missing -join ', '). Rebuild with --target-platform=android-arm,android-arm64,android-x64; do not distribute an APK overwritten by flutter run."
    }
    Write-Output "Verified $BuildMode APK: Flutter runtime present for armeabi-v7a, arm64-v8a and x86_64."
}
finally {
    $archive.Dispose()
}

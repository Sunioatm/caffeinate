$ErrorActionPreference = 'Stop'

Write-Host '[1/4] Checking source files...'
$sourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$installDir = Join-Path $env:LOCALAPPDATA 'Programs\caffeinate'
$requiredFiles = @('caffeinate.ps1', 'caffeinate.cmd')

foreach ($file in $requiredFiles) {
    $sourceFile = Join-Path $sourceDir $file
    if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf)) {
        throw "Required file not found: $sourceFile"
    }
}

Write-Host "[2/4] Copying command files to $installDir..."
New-Item -ItemType Directory -Path $installDir -Force | Out-Null
foreach ($file in $requiredFiles) {
    Copy-Item -LiteralPath (Join-Path $sourceDir $file) -Destination (Join-Path $installDir $file) -Force
}

Write-Host '[3/4] Checking and updating your user PATH...'
$currentUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$pathEntries = @($currentUserPath -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
$normalizedInstallDir = [System.IO.Path]::GetFullPath($installDir).TrimEnd('\')
$alreadyOnPath = $false
foreach ($entry in $pathEntries) {
    try {
        if ([System.IO.Path]::GetFullPath($entry).TrimEnd('\') -ieq $normalizedInstallDir) {
            $alreadyOnPath = $true
            break
        }
    }
    catch {
        # Preserve unrelated PATH entries even if one cannot be normalized.
    }
}

if (-not $alreadyOnPath) {
    $pathEntries += $installDir
    [Environment]::SetEnvironmentVariable('Path', ($pathEntries -join ';'), 'User')
}

Write-Host '[4/4] Notifying Windows about the PATH change...'
if (-not ('CaffeinatePathBroadcaster' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class CaffeinatePathBroadcaster
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool PostMessage(
        IntPtr hWnd, uint msg, IntPtr wParam, string lParam);
}
"@ -Language CSharp -ErrorAction Stop
}

$posted = [CaffeinatePathBroadcaster]::PostMessage(
    [IntPtr]65535, 0x001A, [IntPtr]::Zero, 'Environment'
)
if (-not $posted) {
    Write-Warning 'Windows did not accept the PATH notification. Restart your terminal to refresh PATH.'
}

Write-Host 'Installation completed.'

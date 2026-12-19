$ErrorActionPreference = 'Stop'

$sourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$installDir = Join-Path $env:LOCALAPPDATA 'Programs\caffeinate'
$requiredFiles = @('caffeinate.ps1', 'caffeinate.cmd')

foreach ($file in $requiredFiles) {
    $sourceFile = Join-Path $sourceDir $file
    if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf)) {
        throw "Required file not found: $sourceFile"
    }
}

New-Item -ItemType Directory -Path $installDir -Force | Out-Null
foreach ($file in $requiredFiles) {
    Copy-Item -LiteralPath (Join-Path $sourceDir $file) -Destination (Join-Path $installDir $file) -Force
}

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

if (-not ('CaffeinatePathNotify' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class CaffeinatePathNotify
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr SendMessageTimeout(
        IntPtr hWnd, uint msg, IntPtr wParam, string lParam,
        uint flags, uint timeout, out IntPtr result);
}
"@ -Language CSharp -ErrorAction Stop
}

$messageResult = [IntPtr]::Zero
[void][CaffeinatePathNotify]::SendMessageTimeout(
    [IntPtr]65535, 0x001A, [IntPtr]::Zero, 'Environment', 2, 5000, [ref]$messageResult
)

Write-Host "Installed caffeinate to $installDir"
Write-Host 'Open a new terminal, then run: caffeinate --help'

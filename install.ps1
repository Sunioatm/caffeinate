$ErrorActionPreference = 'Stop'

Write-Host '[1/5] Checking source files...'
$sourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$installDir = Join-Path $env:LOCALAPPDATA 'Programs\caffeinate'
$requiredFiles = @('caffeinate.ps1', 'caffeinate.cmd')

foreach ($file in $requiredFiles) {
    $sourceFile = Join-Path $sourceDir $file
    if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf)) {
        throw "Required file not found: $sourceFile"
    }
}

Write-Host "[2/5] Copying command files to $installDir..."
New-Item -ItemType Directory -Path $installDir -Force | Out-Null
foreach ($file in $requiredFiles) {
    Copy-Item -LiteralPath (Join-Path $sourceDir $file) -Destination (Join-Path $installDir $file) -Force
}

Write-Host '[3/5] Reading and checking your user PATH...'
$currentUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$pathEntries = @($currentUserPath -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
$normalizedInstallDir = [Environment]::ExpandEnvironmentVariables($installDir.TrimEnd('\'))
$alreadyOnPath = $false
foreach ($entry in $pathEntries) {
    $candidate = [Environment]::ExpandEnvironmentVariables($entry.Trim().Trim('"')).TrimEnd('\')
    if ([string]::Equals($candidate, $normalizedInstallDir, [StringComparison]::OrdinalIgnoreCase)) {
        $alreadyOnPath = $true
        break
    }
}

Write-Host '[4/5] Updating your user PATH...'
if (-not $alreadyOnPath) {
    $pathEntries += $installDir
    [Environment]::SetEnvironmentVariable('Path', ($pathEntries -join ';'), 'User')
}
else {
    Write-Host 'The install folder is already on your user PATH.'
}

Write-Host '[5/5] Refreshing the Windows environment...'
if (-not ('CaffeinatePathNotifier' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class CaffeinatePathNotifier
{
    [DllImport("user32.dll", EntryPoint = "SendMessageTimeoutW", SetLastError = true)]
    public static extern IntPtr SendMessageTimeout(
        IntPtr hWnd, uint msg, IntPtr wParam, string lParam,
        uint flags, uint timeout, out IntPtr result);
}
"@ -Language CSharp -ErrorAction Stop
}

$messageResult = [IntPtr]::Zero
$notificationResult = [CaffeinatePathNotifier]::SendMessageTimeout(
    [IntPtr]65535, 0x001A, [IntPtr]::Zero, 'Environment', 2, 250, [ref]$messageResult
)
if ($notificationResult -eq [IntPtr]::Zero) {
    Write-Warning 'The PATH was saved, but Windows did not confirm the environment refresh. Restart your terminal if the command is not found.'
}

Write-Host 'Installation completed.'

$ErrorActionPreference = 'Stop'

$installDir = Join-Path $env:LOCALAPPDATA 'Programs\caffeinate'
$normalizedInstallDir = [Environment]::ExpandEnvironmentVariables($installDir.TrimEnd('\'))

Write-Host '[1/5] Reading your user PATH...'
$currentUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$remainingEntries = @()

foreach ($entry in ($currentUserPath -split ';')) {
    if ([string]::IsNullOrWhiteSpace($entry)) {
        continue
    }

    $candidate = [Environment]::ExpandEnvironmentVariables($entry.Trim().Trim('"')).TrimEnd('\')
    if ([string]::Equals($candidate, $normalizedInstallDir, [StringComparison]::OrdinalIgnoreCase)) {
        continue
    }

    $remainingEntries += $entry
}

Write-Host "[2/5] Removing caffeinate files from $installDir..."
if (Test-Path -LiteralPath $installDir -PathType Container) {
    foreach ($file in @('caffeinate.ps1', 'caffeinate.cmd')) {
        $installedFile = Join-Path $installDir $file
        if (Test-Path -LiteralPath $installedFile -PathType Leaf) {
            Remove-Item -LiteralPath $installedFile -Force
        }
    }

    $remainingFiles = @(Get-ChildItem -LiteralPath $installDir -Force)
    if ($remainingFiles.Count -eq 0) {
        Remove-Item -LiteralPath $installDir -Force
    }
    else {
        Write-Host 'Leaving the install folder because it contains other files.'
    }
}
else {
    Write-Host 'No installed folder was found.'
}

Write-Host '[3/5] Updating your user PATH...'
[Environment]::SetEnvironmentVariable('Path', ($remainingEntries -join ';'), 'User')

Write-Host '[4/5] Preparing the Windows environment notification...'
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

Write-Host '[5/5] Notifying Windows about the PATH change...'
$messageResult = [IntPtr]::Zero
$notificationResult = [CaffeinatePathNotifier]::SendMessageTimeout(
    [IntPtr]65535, 0x001A, [IntPtr]::Zero, 'Environment', 2, 250, [ref]$messageResult
)
if ($notificationResult -eq [IntPtr]::Zero) {
    Write-Warning 'The PATH was updated, but Windows did not confirm the environment refresh. Restart your terminal if needed.'
}

Write-Host 'Uninstallation completed.'
